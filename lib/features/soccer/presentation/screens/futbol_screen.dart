import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

enum _MatchStatusFilter {
  all,
  forMe,
  live,
  upcoming,
  finished,
}

class FutbolScreen extends StatefulWidget {
  const FutbolScreen({super.key});

  @override
  State<FutbolScreen> createState() => _FutbolScreenState();
}

class _FutbolScreenState extends State<FutbolScreen>
    with WidgetsBindingObserver {
  _MatchStatusFilter _statusFilter = _MatchStatusFilter.all;
  final Set<String> _collapsedLeagueIds = <String>{};
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _showSearch = false;
  String _searchQuery = '';
  String? _focusedEntityId; // Filtro rápido al tocar un club/liga/país en Tu Radar
  Timer? _autoSyncTicker;
  int _tickCounter = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchFocusNode.addListener(_onSearchFocusChange);
    // Actualización automática e invisible (reloj de cuenta regresiva + refresco silencioso)
    _autoSyncTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _tickCounter++;
      setState(() {});
      if (_tickCounter % 2 == 0) {
        final provider = context.read<SoccerProvider>();
        if (provider.isViewingToday && !provider.isLoadingSelectedDate) {
          unawaited(provider.refresh());
        }
      }
    });
  }

  void _onSearchFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final provider = context.read<SoccerProvider>();
      if (!provider.isLoadingSelectedDate) {
        unawaited(provider.refresh());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSyncTicker?.cancel();
    _searchFocusNode.removeListener(_onSearchFocusChange);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
  }

  bool _matchesQuery(SoccerMatch m, SoccerLeague league, String normalizedQ) {
    if (normalizedQ.isEmpty) return true;
    final haystack = _normalize(
      '${m.homeTeam} ${m.homeTeamData.name} ${m.awayTeam} ${m.awayTeamData.name} '
      '${league.name} ${league.country} ${m.stageRound}',
    );
    final tokens = normalizedQ.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    return tokens.every(haystack.contains);
  }

  bool _matchesFocusedEntity(
    SoccerMatch m,
    SoccerLeague league,
    SoccerPreferences prefs,
  ) {
    final target = _focusedEntityId;
    if (target == null) return true;
    if (target.startsWith('team:')) {
      final tid = target.substring(5);
      return m.homeTeamData.id == tid || m.awayTeamData.id == tid;
    }
    if (target.startsWith('league:')) {
      final lid = target.substring(7);
      return league.id == lid || m.leagueData.id == lid;
    }
    if (target.startsWith('country:') && prefs.country != null) {
      final names = prefs.country!.normalizedNames;
      final h = normalizeSoccerText(
        m.homeTeamData.name.isNotEmpty ? m.homeTeamData.name : m.homeTeam,
      );
      final a = normalizeSoccerText(
        m.awayTeamData.name.isNotEmpty ? m.awayTeamData.name : m.awayTeam,
      );
      final c = normalizeSoccerText(league.country);
      return names.contains(h) || names.contains(a) || names.contains(c);
    }
    return true;
  }

  List<_LeagueSectionData> _buildSections(
    SoccerData data,
    SoccerPreferences soccerPrefs,
  ) {
    List<_LeagueSectionData> rawSections;
    if (data.leagueGroups.isNotEmpty) {
      rawSections = data.leagueGroups
          .where((g) => g.matches.isNotEmpty)
          .map((g) => _LeagueSectionData(league: g.league, matches: g.matches))
          .toList();
    } else {
      final grouped = <String, List<SoccerMatch>>{};
      final leagueById = <String, SoccerLeague>{};
      for (final m in data.matches) {
        final lid = m.leagueData.id.isNotEmpty ? m.leagueData.id : 'other';
        leagueById[lid] = m.leagueData;
        grouped.putIfAbsent(lid, () => []).add(m);
      }
      rawSections = grouped.entries
          .map((e) => _LeagueSectionData(
                league: leagueById[e.key]!,
                matches: e.value,
              ))
          .toList();
    }

    int matchPriority(SoccerMatch m) {
      final rel = soccerPrefs.relationFor(m);
      if (rel == null) return 0;
      if (rel.isMain) return 3;
      if (rel.viaCountry) return 2;
      return 1;
    }

    final normalizedQ = _normalize(_searchQuery.trim());
    final filtered = <_LeagueSectionData>[];
    for (final s in rawSections) {
      final matching = s.matches.where((m) {
        if (!_matchesQuery(m, s.league, normalizedQ)) return false;
        if (!_matchesFocusedEntity(m, s.league, soccerPrefs)) return false;
        switch (_statusFilter) {
          case _MatchStatusFilter.all:
            return true;
          case _MatchStatusFilter.forMe:
            return soccerPrefs.involves(m) ||
                soccerPrefs.followsLeague(s.league.id);
          case _MatchStatusFilter.live:
            return m.isLive;
          case _MatchStatusFilter.upcoming:
            return m.isScheduled;
          case _MatchStatusFilter.finished:
            return m.isFinished;
        }
      }).toList();

      if (matching.isNotEmpty) {
        if (!soccerPrefs.isEmpty) {
          matching.sort(
            (a, b) => matchPriority(b).compareTo(matchPriority(a)),
          );
        }
        filtered.add(_LeagueSectionData(league: s.league, matches: matching));
      }
    }

    // Jerarquía personalizada: primero club principal, luego clubes/país seguidos, luego ligas favoritas
    if (!soccerPrefs.isEmpty && filtered.length > 1) {
      int leagueTier(_LeagueSectionData s) {
        if (s.matches.any((m) => soccerPrefs.relationFor(m)?.isMain == true)) {
          return 4;
        }
        if (s.matches
            .any((m) => soccerPrefs.relationFor(m)?.viaCountry == true)) {
          return 3;
        }
        if (s.matches.any(soccerPrefs.involves)) return 2;
        if (soccerPrefs.followsLeague(s.league.id)) return 1;
        return 0;
      }

      filtered.sort((a, b) => leagueTier(b).compareTo(leagueTier(a)));
    }

    return filtered;
  }

  DateTime _currentSelectedDate(String key) {
    if (key == 'today') return DateTime.now();
    return DateTime.tryParse(key) ?? DateTime.now();
  }

  Future<void> _openCustomDatePicker(
    BuildContext context,
    SoccerProvider soccerProvider,
  ) async {
    unawaited(HapticFeedback.lightImpact());
    final initial = _currentSelectedDate(soccerProvider.selectedDateKey);
    final picked = await AppDialogs.showModal<DateTime>(
      context: context,
      child: _CustomCalendarSheet(initialDate: initial),
    );
    if (picked != null && context.mounted) {
      final now = DateTime.now();
      final isToday = picked.year == now.year &&
          picked.month == now.month &&
          picked.day == now.day;
      setState(() {
        _statusFilter = _MatchStatusFilter.all;
        _focusedEntityId = null;
      });
      unawaited(
        soccerProvider.selectDate(
          isToday ? 'today' : SoccerProvider.formatDateKey(picked),
        ),
      );
    }
  }

  void _toggleLeagueCollapse(String leagueKey) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      if (!_collapsedLeagueIds.remove(leagueKey)) {
        _collapsedLeagueIds.add(leagueKey);
      }
    });
  }

  void _toggleAllLeagues(List<_LeagueSectionData> sections) {
    unawaited(HapticFeedback.selectionClick());
    final keys = sections
        .map((s) => s.league.id.isNotEmpty ? s.league.id : s.league.name)
        .toSet();
    final allCollapsed =
        keys.isNotEmpty && keys.every(_collapsedLeagueIds.contains);
    setState(() {
      if (allCollapsed) {
        _collapsedLeagueIds.removeAll(keys);
      } else {
        _collapsedLeagueIds.addAll(keys);
      }
    });
  }

  void _toggleSearch() {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _searchController.clear();
        _searchQuery = '';
        _searchFocusNode.unfocus();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
      }
    });
  }

  void _openPreferences() {
    unawaited(HapticFeedback.selectionClick());
    Navigator.of(context).push(
      AppAnimations.createRoute(const SoccerPreferencesScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final soccerProvider = context.watch<SoccerProvider>();
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.screenHorizontalPadding(context);

    final data = soccerProvider.selectedDateData;
    final error = soccerProvider.selectedDateError;

    final isInitialLoading = data == null &&
        error == null &&
        (soccerProvider.isLoadingSelectedDate ||
            (soccerProvider.isViewingToday &&
                soccerProvider.lastFetchedAt == null));

    final allMatches = data?.matches ?? const <SoccerMatch>[];
    final liveCount = allMatches.where((m) => m.isLive).length;
    final upcomingCount = allMatches.where((m) => m.isScheduled).length;
    final finishedCount = allMatches.where((m) => m.isFinished).length;
    final forMeCount = soccerPrefs.isEmpty
        ? 0
        : allMatches
            .where((m) =>
                soccerPrefs.involves(m) ||
                soccerPrefs.followsLeague(m.leagueData.id))
            .length;

    final sections = data != null
        ? _buildSections(data, soccerPrefs)
        : const <_LeagueSectionData>[];

    final allKeys = sections
        .map((s) => s.league.id.isNotEmpty ? s.league.id : s.league.name)
        .toSet();
    final allCollapsed =
        allKeys.isNotEmpty && allKeys.every(_collapsedLeagueIds.contains);

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  // ── Cabecera Ejecutiva v5.0 (Sin botón reload: cargas automáticas e invisibles) ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding:
                          hPad.add(const EdgeInsets.only(top: 14, bottom: 14)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Fútbol',
                                  style: AppFont.primary(
                                    color: AppTheme.textPrimary(context),
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.8,
                                    height: 1.05,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    if (liveCount > 0)
                                      Container(
                                        width: 6.5,
                                        height: 6.5,
                                        margin: const EdgeInsets.only(right: 6),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFEF4444),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    Flexible(
                                      child: Text(
                                        liveCount > 0
                                            ? '$liveCount ${liveCount == 1 ? 'partido en directo' : 'partidos en directo'}'
                                            : (allMatches.isNotEmpty
                                                ? '${allMatches.length} ${allMatches.length == 1 ? 'encuentro programado' : 'encuentros en agenda'}'
                                                : 'Agenda deportiva oficial'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFont.primary(
                                          color: liveCount > 0
                                              ? const Color(0xFFF87171)
                                              : AppTheme.textTertiary(context),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (allMatches.isNotEmpty) ...[
                            _V5HeaderActionButton(
                              icon: _showSearch
                                  ? V5IconKind.close
                                  : V5IconKind.search,
                              active: _showSearch ||
                                  _searchQuery.trim().isNotEmpty,
                              tooltip: 'Buscar club o competición',
                              onTap: _toggleSearch,
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (sections.length > 1) ...[
                            _V5HeaderIconMaterial(
                              icon: allCollapsed
                                  ? Icons.unfold_more_rounded
                                  : Icons.unfold_less_rounded,
                              tooltip: allCollapsed
                                  ? 'Expandir competiciones'
                                  : 'Contraer competiciones',
                              onTap: () => _toggleAllLeagues(sections),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _V5PreferencesPillButton(
                            hasPreferences: !soccerPrefs.isEmpty,
                            onTap: _openPreferences,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Buscador desplegable con anillo violeta v5.0 ──
                  SliverToBoxAdapter(
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 230),
                      curve: V5Motion.springOut,
                      child: _showSearch
                          ? Padding(
                              padding:
                                  hPad.add(const EdgeInsets.only(bottom: 12)),
                              child: AnimatedContainer(
                                duration: V5Motion.hover,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF111117)
                                      : AppTheme.surface1(context),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _searchFocusNode.hasFocus
                                        ? V5Colors.focusBorder
                                        : (isDark
                                            ? V5Colors.fieldBorder
                                            : AppTheme.border(context)),
                                  ),
                                  boxShadow: _searchFocusNode.hasFocus
                                      ? const [
                                          BoxShadow(
                                            color: V5Colors.focusRing,
                                            spreadRadius: 2.5,
                                            blurRadius: 0,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 13),
                                    V5VectorIcon(
                                      kind: V5IconKind.search,
                                      size: 17,
                                      color: _searchFocusNode.hasFocus
                                          ? V5Colors.violet300
                                          : AppTheme.textTertiary(context),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextField(
                                        controller: _searchController,
                                        focusNode: _searchFocusNode,
                                        contextMenuBuilder: PivoteContextMenu
                                            .editableTextBuilder,
                                        onChanged: (v) =>
                                            setState(() => _searchQuery = v),
                                        style: AppFont.primary(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: AppTheme.textPrimary(context),
                                        ),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          hintText:
                                              'Filtrar club, liga o selección…',
                                          hintStyle: AppFont.primary(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w400,
                                            color:
                                                AppTheme.textTertiary(context),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_searchQuery.isNotEmpty)
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                          child: V5VectorIcon(
                                            kind: V5IconKind.close,
                                            size: 15,
                                            color:
                                                AppTheme.textTertiary(context),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),

                  // ── Selector de Jornada (Ayer · Hoy · Mañana · Calendario) ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: hPad.add(const EdgeInsets.only(bottom: 12)),
                      child: _DateSelectorBar(
                        selectedDateKey: soccerProvider.selectedDateKey,
                        onSelectDateKey: (k) {
                          setState(() {
                            _statusFilter = _MatchStatusFilter.all;
                            _focusedEntityId = null;
                          });
                          unawaited(soccerProvider.selectDate(k));
                        },
                        onPickCustomDate: () =>
                            _openCustomDatePicker(context, soccerProvider),
                      ),
                    ),
                  ),

                  // ── Barra Interactiva de Mis Clubes, Ligas y Selección ("Tu Radar") ──
                  if (soccerPrefsProvider.isLoaded && !soccerPrefs.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _V5MySoccerStrip(
                          prefs: soccerPrefs,
                          focusedEntityId: _focusedEntityId,
                          onSelectEntity: (entityKey) {
                            unawaited(HapticFeedback.selectionClick());
                            setState(() {
                              _focusedEntityId = _focusedEntityId == entityKey
                                  ? null
                                  : entityKey;
                            });
                          },
                          onEditPreferences: _openPreferences,
                        ),
                      ),
                    )
                  else if (soccerPrefsProvider.isLoaded &&
                      soccerPrefs.isEmpty &&
                      !soccerPrefs.nudgeDismissed)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 12)),
                        child: _SoccerPreferencesNudge(
                          onConfigure: _openPreferences,
                          onDismiss: () =>
                              unawaited(soccerPrefsProvider.dismissNudge()),
                        ),
                      ),
                    ),

                  // ── Filtros de Estado Limpios (Todos · Para mí · En vivo · Próximos · Finalizados) ──
                  if (allMatches.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: SizedBox(
                          height: 38,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            padding: hPad,
                            children: [
                              PivoteFilterPill(
                                label: 'Todos',
                                count: allMatches.length,
                                selected:
                                    _statusFilter == _MatchStatusFilter.all &&
                                        _focusedEntityId == null,
                                onTap: () => setState(() {
                                  _statusFilter = _MatchStatusFilter.all;
                                  _focusedEntityId = null;
                                }),
                              ),
                              if (forMeCount > 0) ...[
                                const SizedBox(width: 8),
                                PivoteFilterPill(
                                  label: 'Para mí',
                                  count: forMeCount,
                                  selected:
                                      _statusFilter == _MatchStatusFilter.forMe,
                                  onTap: () => setState(() =>
                                      _statusFilter = _MatchStatusFilter.forMe),
                                ),
                              ],
                              if (liveCount > 0) ...[
                                const SizedBox(width: 8),
                                PivoteFilterPill(
                                  label: 'En vivo',
                                  icon: Icons.fiber_manual_record_rounded,
                                  liveIcon: true,
                                  count: liveCount,
                                  selected:
                                      _statusFilter == _MatchStatusFilter.live,
                                  onTap: () => setState(() =>
                                      _statusFilter = _MatchStatusFilter.live),
                                ),
                              ],
                              if (upcomingCount > 0) ...[
                                const SizedBox(width: 8),
                                PivoteFilterPill(
                                  label: 'Próximos',
                                  count: upcomingCount,
                                  selected: _statusFilter ==
                                      _MatchStatusFilter.upcoming,
                                  onTap: () => setState(() => _statusFilter =
                                      _MatchStatusFilter.upcoming),
                                ),
                              ],
                              if (finishedCount > 0) ...[
                                const SizedBox(width: 8),
                                PivoteFilterPill(
                                  label: 'Finalizados',
                                  count: finishedCount,
                                  selected: _statusFilter ==
                                      _MatchStatusFilter.finished,
                                  onTap: () => setState(() => _statusFilter =
                                      _MatchStatusFilter.finished),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ── Contenido Principal o Skeletons Renovados ──
                  if (isInitialLoading)
                    const PivoteFutbolSkeleton(leagueCount: 3)
                  else if (error != null && data == null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: AppStateView.error(
                        icon: Icons.wifi_off_rounded,
                        title: 'Sin conexión a la agenda',
                        subtitle:
                            'Reintentaremos automáticamente en cuanto vuelva la red.',
                        actionLabel: 'Reintentar ahora',
                        onAction: () => unawaited(soccerProvider.refresh()),
                      ),
                    )
                  else if (sections.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: AppStateView.empty(
                        icon: Icons.sports_soccer_rounded,
                        title: _searchQuery.trim().isNotEmpty
                            ? 'Sin resultados para "$_searchQuery"'
                            : _focusedEntityId != null
                                ? 'Sin partidos hoy para esta selección'
                                : _statusFilter == _MatchStatusFilter.all
                                    ? 'Sin partidos para esta jornada'
                                    : 'Sin partidos en este filtro',
                        subtitle: _searchQuery.trim().isNotEmpty
                            ? 'Probá buscando otro club o competición.'
                            : _focusedEntityId != null
                                ? 'Tocá nuevamente tu club o liga arriba para ver toda la jornada.'
                                : _statusFilter == _MatchStatusFilter.all
                                    ? 'Elegí otra fecha en el selector superior.'
                                    : 'Volvé a Todos para explorar toda la agenda.',
                        actionLabel: _searchQuery.trim().isNotEmpty ||
                                _statusFilter != _MatchStatusFilter.all ||
                                _focusedEntityId != null
                            ? 'Ver toda la jornada'
                            : null,
                        onAction: _searchQuery.trim().isNotEmpty ||
                                _statusFilter != _MatchStatusFilter.all ||
                                _focusedEntityId != null
                            ? () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _statusFilter = _MatchStatusFilter.all;
                                  _focusedEntityId = null;
                                });
                              }
                            : null,
                      ),
                    )
                  else
                    SliverPadding(
                      padding: hPad.add(const EdgeInsets.only(bottom: 120)),
                      sliver: SliverList.separated(
                        itemCount: sections.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, idx) {
                          final section = sections[idx];
                          final leagueKey = section.league.id.isNotEmpty
                              ? section.league.id
                              : section.league.name;
                          return AppAnimations.staggeredSlideIn(
                            index: idx,
                            delay: const Duration(milliseconds: 30),
                            child: _LeagueGroupCard(
                              league: section.league,
                              matches: section.matches,
                              soccerPrefs: soccerPrefs,
                              collapsed:
                                  _collapsedLeagueIds.contains(leagueKey),
                              onToggleCollapse: () =>
                                  _toggleLeagueCollapse(leagueKey),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LeagueSectionData {
  final SoccerLeague league;
  final List<SoccerMatch> matches;

  const _LeagueSectionData({required this.league, required this.matches});
}

// ── Botones de cabecera v5.0 ──────────────────────────────────────────────────

class _V5HeaderActionButton extends StatelessWidget {
  final V5IconKind icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _V5HeaderActionButton({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.tooltip = '',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return Tooltip(
      message: tooltip,
      child: ApplePressable(
        scaleDownFactor: 0.94,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: V5Motion.hover,
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? V5Colors.violet500.withValues(alpha: 0.18)
                : (isDark
                    ? const Color(0xFF12121A)
                    : AppTheme.surface1(context)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? V5Colors.violet400.withValues(alpha: 0.55)
                  : (isDark
                      ? V5Colors.white.withValues(alpha: 0.10)
                      : AppTheme.border(context)),
            ),
          ),
          child: V5VectorIcon(
            kind: icon,
            size: 17,
            color: active
                ? V5Colors.violet200
                : AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

class _V5HeaderIconMaterial extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _V5HeaderIconMaterial({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return Tooltip(
      message: tooltip,
      child: ApplePressable(
        scaleDownFactor: 0.94,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF12121A)
                : AppTheme.surface1(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? V5Colors.white.withValues(alpha: 0.10)
                  : AppTheme.border(context),
            ),
          ),
          child: Icon(
            icon,
            size: 19,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

class _V5PreferencesPillButton extends StatelessWidget {
  final bool hasPreferences;
  final VoidCallback onTap;

  const _V5PreferencesPillButton({
    required this.hasPreferences,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return ApplePressable(
      scaleDownFactor: 0.95,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: hasPreferences
              ? V5Colors.violet500.withValues(alpha: 0.16)
              : (isDark
                  ? const Color(0xFF12121A)
                  : AppTheme.surface1(context)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasPreferences
                ? V5Colors.violet400.withValues(alpha: 0.45)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.10)
                    : AppTheme.border(context)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V5VectorIcon(
              kind: V5IconKind.sliders,
              size: 15.5,
              color: hasPreferences
                  ? V5Colors.violet200
                  : AppTheme.textPrimary(context),
            ),
            const SizedBox(width: 7),
            Text(
              'Mis clubes',
              style: AppFont.primary(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: hasPreferences
                    ? V5Colors.violet200
                    : AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Barra Horizontal "Tu Radar" (Clubes seguidos, Selección y Ligas) ──────────

class _V5MySoccerStrip extends StatelessWidget {
  final SoccerPreferences prefs;
  final String? focusedEntityId;
  final ValueChanged<String> onSelectEntity;
  final VoidCallback onEditPreferences;

  const _V5MySoccerStrip({
    required this.prefs,
    required this.focusedEntityId,
    required this.onSelectEntity,
    required this.onEditPreferences,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final isDark = AppTheme.isDark(context);

    final pills = <Widget>[];

    if (prefs.mainTeam != null) {
      final t = prefs.mainTeam!;
      final key = 'team:${t.id}';
      pills.add(
        _V5EntityChip(
          label: t.displayName,
          badgeText: 'PRINCIPAL',
          logoUrl: t.logoUrl,
          selected: focusedEntityId == key,
          isMainClub: true,
          onTap: () => onSelectEntity(key),
        ),
      );
    }

    if (prefs.country != null) {
      final c = prefs.country!;
      final key = 'country:${c.code}';
      pills.add(
        _V5EntityChip(
          label: c.name,
          countryCode: c.code,
          selected: focusedEntityId == key,
          onTap: () => onSelectEntity(key),
        ),
      );
    }

    for (final t in prefs.teams) {
      if (prefs.mainTeam?.id == t.id) continue;
      final key = 'team:${t.id}';
      pills.add(
        _V5EntityChip(
          label: t.displayName,
          logoUrl: t.logoUrl,
          selected: focusedEntityId == key,
          onTap: () => onSelectEntity(key),
        ),
      );
    }

    for (final l in prefs.leagues) {
      final key = 'league:${l.id}';
      pills.add(
        _V5EntityChip(
          label: l.name,
          logoUrl: l.logoUrl,
          isLeague: true,
          selected: focusedEntityId == key,
          onTap: () => onSelectEntity(key),
        ),
      );
    }

    pills.add(
      ApplePressable(
        scaleDownFactor: 0.95,
        borderRadius: BorderRadius.circular(12),
        onTap: onEditPreferences,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF101017)
                : AppTheme.surface1(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? V5Colors.white.withValues(alpha: 0.10)
                  : AppTheme.border(context),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const V5VectorIcon(
                kind: V5IconKind.plus,
                size: 14,
                color: V5Colors.violet300,
              ),
              const SizedBox(width: 5),
              Text(
                'Gestionar',
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: hPad,
        itemCount: pills.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => pills[i],
      ),
    );
  }
}

class _V5EntityChip extends StatelessWidget {
  final String label;
  final String? badgeText;
  final String? logoUrl;
  final String? countryCode;
  final bool selected;
  final bool isMainClub;
  final bool isLeague;
  final VoidCallback onTap;

  const _V5EntityChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeText,
    this.logoUrl,
    this.countryCode,
    this.isMainClub = false,
    this.isLeague = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    Widget leading;
    if (countryCode != null) {
      leading = V5CountryBadge(
        code: countryCode,
        size: 22,
        highlighted: selected,
      );
    } else if ((logoUrl ?? '').isNotEmpty) {
      leading = SizedBox(
        width: 20,
        height: 20,
        child: CachedNetworkImage(
          imageUrl: logoUrl!,
          cacheManager: ImageCacheHelper.logoCacheManager,
          fit: BoxFit.contain,
          memCacheWidth: 80,
          errorWidget: (_, __, ___) => V5VectorIcon(
            kind: isLeague ? V5IconKind.trophy : V5IconKind.shield,
            size: 14,
            color: selected ? V5Colors.ctaText : V5Colors.violet300,
          ),
        ),
      );
    } else {
      leading = V5VectorIcon(
        kind: isLeague ? V5IconKind.trophy : V5IconKind.shield,
        size: 14,
        color: selected ? V5Colors.ctaText : V5Colors.violet300,
      );
    }

    return ApplePressable(
      scaleDownFactor: 0.96,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: V5Motion.hover,
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: selected
              ? V5Colors.white
              : isMainClub
                  ? V5Colors.violet500.withValues(alpha: 0.14)
                  : (isDark
                      ? const Color(0xFF12121A)
                      : AppTheme.surface1(context)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? V5Colors.white
                : isMainClub
                    ? V5Colors.violet400.withValues(alpha: 0.42)
                    : (isDark
                        ? V5Colors.white.withValues(alpha: 0.09)
                        : AppTheme.border(context)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 136),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? V5Colors.ctaText
                      : AppTheme.textPrimary(context),
                ),
              ),
            ),
            if (badgeText != null && !selected) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: V5Colors.violet500.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badgeText!,
                  style: AppFont.mono(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: V5Colors.violet200,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DateSelectorBar extends StatelessWidget {
  final String selectedDateKey;
  final ValueChanged<String> onSelectDateKey;
  final VoidCallback onPickCustomDate;

  const _DateSelectorBar({
    required this.selectedDateKey,
    required this.onSelectDateKey,
    required this.onPickCustomDate,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final yesterdayKey =
        SoccerProvider.formatDateKey(now.subtract(const Duration(days: 1)));
    final todayKey = SoccerProvider.formatDateKey(now);
    final tomorrowKey =
        SoccerProvider.formatDateKey(now.add(const Duration(days: 1)));

    final isToday = selectedDateKey == 'today' || selectedDateKey == todayKey;
    final isYesterday = selectedDateKey == yesterdayKey;
    final isTomorrow = selectedDateKey == tomorrowKey;
    final isCustom = !isToday && !isYesterday && !isTomorrow;

    String customLabel = 'Fecha';
    if (isCustom) {
      final parsed = DateTime.tryParse(selectedDateKey);
      if (parsed != null) {
        final d = parsed.day.toString().padLeft(2, '0');
        final m = parsed.month.toString().padLeft(2, '0');
        customLabel = '$d/$m';
      }
    }

    final selectedIndex = isYesterday
        ? 0
        : isToday
            ? 1
            : isTomorrow
                ? 2
                : 3;

    return PivoteSegmentedBar(
      selectedIndex: selectedIndex,
      items: [
        const PivoteSegmentItem(label: 'Ayer'),
        const PivoteSegmentItem(label: 'Hoy'),
        const PivoteSegmentItem(label: 'Mañana'),
        PivoteSegmentItem(
          label: customLabel,
          icon: Icons.calendar_today_rounded,
        ),
      ],
      onChanged: (idx) {
        if (idx == 0) {
          onSelectDateKey(yesterdayKey);
        } else if (idx == 1) {
          onSelectDateKey('today');
        } else if (idx == 2) {
          onSelectDateKey(tomorrowKey);
        } else {
          onPickCustomDate();
        }
      },
    );
  }
}

class _SoccerPreferencesNudge extends StatelessWidget {
  final VoidCallback onConfigure;
  final VoidCallback onDismiss;

  const _SoccerPreferencesNudge({
    required this.onConfigure,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 12, 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E0E16) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: V5Colors.violet500.withValues(alpha: 0.34),
        ),
        gradient: isDark
            ? RadialGradient(
                center: const Alignment(-0.85, -0.85),
                radius: 1.5,
                colors: [
                  V5Colors.violet600.withValues(alpha: 0.20),
                  const Color(0xFF0E0E16),
                ],
              )
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: V5Colors.violet500.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: V5Colors.violet400.withValues(alpha: 0.35),
              ),
            ),
            alignment: Alignment.center,
            child: const V5VectorIcon(
              kind: V5IconKind.shield,
              size: 19,
              color: V5Colors.violet300,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personalizá tu agenda de fútbol',
                  style: AppFont.primary(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Destacá tus clubes, selección y ligas con alertas previas.',
                  style: AppFont.primary(
                    fontSize: 11.8,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ApplePressable(
            scaleDownFactor: 0.95,
            borderRadius: BorderRadius.circular(10),
            onTap: onConfigure,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? V5Colors.white : AppTheme.accent(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Configurar',
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isDark ? V5Colors.ctaText : Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: V5VectorIcon(
                kind: V5IconKind.close,
                size: 14,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LeagueGroupCard extends StatelessWidget {
  final SoccerLeague league;
  final List<SoccerMatch> matches;
  final SoccerPreferences soccerPrefs;
  final bool collapsed;
  final VoidCallback onToggleCollapse;

  const _LeagueGroupCard({
    required this.league,
    required this.matches,
    required this.soccerPrefs,
    required this.collapsed,
    required this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hasLive = matches.any((m) => m.isLive);
    final isFavLeague = soccerPrefs.followsLeague(league.id);
    final hasMyTeam = matches.any(soccerPrefs.involves);
    final highlighted = hasLive || hasMyTeam || isFavLeague;

    final glowColor = hasLive
        ? const Color(0xFFEF4444)
        : V5Colors.violet500;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B0B11) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasLive
              ? const Color(0xFFEF4444).withValues(alpha: 0.30)
              : (hasMyTeam || isFavLeague)
                  ? V5Colors.violet400.withValues(alpha: 0.32)
                  : (isDark
                      ? V5Colors.white.withValues(alpha: 0.085)
                      : AppTheme.border(context)),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (isDark && highlighted)
            Positioned(
              top: -55,
              left: -45,
              width: 240,
              height: 150,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        glowColor.withValues(alpha: hasLive ? 0.16 : 0.14),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Column(
            children: [
              // Cabecera de competición colapsable
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onToggleCollapse,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 13, 14, 12),
                    decoration: BoxDecoration(
                      border: collapsed
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: isDark
                                    ? V5Colors.white.withValues(alpha: 0.07)
                                    : AppTheme.border(context),
                              ),
                            ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF151520)
                                : AppTheme.surface2(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (isFavLeague || hasMyTeam)
                                  ? V5Colors.violet400.withValues(alpha: 0.36)
                                  : (isDark
                                      ? V5Colors.white.withValues(alpha: 0.09)
                                      : AppTheme.border(context)),
                            ),
                          ),
                          child: (league.logoUrl ?? '').isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: league.logoUrl!,
                                  cacheManager:
                                      ImageCacheHelper.logoCacheManager,
                                  fit: BoxFit.contain,
                                  memCacheWidth: 96,
                                  errorWidget: (_, __, ___) => V5VectorIcon(
                                    kind: V5IconKind.trophy,
                                    size: 16,
                                    color: AppTheme.textTertiary(context),
                                  ),
                                )
                              : V5VectorIcon(
                                  kind: V5IconKind.trophy,
                                  size: 16,
                                  color: AppTheme.textTertiary(context),
                                ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      league.name.isNotEmpty
                                          ? league.name
                                          : 'Competición',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.primary(
                                        color: AppTheme.textPrimary(context),
                                        fontSize: 14.2,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.25,
                                      ),
                                    ),
                                  ),
                                  if (isFavLeague) ...[
                                    const SizedBox(width: 7),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6.5,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: V5Colors.violet500
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                        border: Border.all(
                                          color: V5Colors.violet400
                                              .withValues(alpha: 0.34),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const V5VectorIcon(
                                            kind: V5IconKind.star,
                                            size: 9.5,
                                            color: V5Colors.violet300,
                                          ),
                                          const SizedBox(width: 3.5),
                                          Text(
                                            'FAVORITA',
                                            style: AppFont.mono(
                                              fontSize: 8.8,
                                              fontWeight: FontWeight.w700,
                                              color: V5Colors.violet200,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (league.country.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 1.5),
                                  child: Text(
                                    league.country,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFont.primary(
                                      color: AppTheme.textTertiary(context),
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.5,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: hasLive
                                ? const Color(0xFFEF4444)
                                    .withValues(alpha: 0.15)
                                : (isDark
                                    ? const Color(0xFF151520)
                                    : AppTheme.surface2(context)),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: hasLive
                                  ? const Color(0xFFEF4444)
                                      .withValues(alpha: 0.34)
                                  : (isDark
                                      ? V5Colors.white.withValues(alpha: 0.08)
                                      : AppTheme.border(context)),
                            ),
                          ),
                          child: Text(
                            '${matches.length}',
                            style: AppFont.mono(
                              color: hasLive
                                  ? const Color(0xFFF87171)
                                  : AppTheme.textTertiary(context),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          turns: collapsed ? -0.25 : 0.0,
                          duration: const Duration(milliseconds: 210),
                          curve: Curves.easeOutCubic,
                          child: V5VectorIcon(
                            kind: V5IconKind.chevronDown,
                            size: 16,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Filas limpias de partidos (sin canales TV, sin botón ver, sin estrella)
              AnimatedCrossFade(
                firstCurve: Curves.easeOutCubic,
                secondCurve: Curves.easeOutCubic,
                sizeCurve: Curves.easeOutCubic,
                duration: const Duration(milliseconds: 220),
                crossFadeState: collapsed
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: Column(
                  children: [
                    for (var i = 0; i < matches.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: isDark
                              ? V5Colors.white.withValues(alpha: 0.065)
                              : AppTheme.border(context),
                        ),
                      _MatchRow(
                        match: matches[i],
                        relation: soccerPrefs.relationFor(matches[i]),
                        soccerPrefs: soccerPrefs,
                      ),
                    ],
                  ],
                ),
                secondChild: const SizedBox(width: double.infinity, height: 0),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final SoccerMatch match;
  final MatchRelation? relation;
  final SoccerPreferences soccerPrefs;

  const _MatchRow({
    required this.match,
    required this.relation,
    required this.soccerPrefs,
  });

  String? _kickoffCountdownLabel(SoccerMatch m) {
    if (!m.isScheduled) return null;
    final start = m.startDateTime;
    if (start == null) return null;
    final diff = start.difference(DateTime.now());
    if (diff.isNegative || diff.inMinutes > 180) return null;
    if (diff.inMinutes < 1) return 'Por iniciar';
    if (diff.inMinutes < 60) return 'En ${diff.inMinutes}m';
    final h = diff.inHours;
    final remM = diff.inMinutes % 60;
    return remM > 0 ? 'En ${h}h ${remM}m' : 'En ${h}h';
  }

  bool _isFollowedTeam(SoccerTeam team, String fallbackName) {
    if (team.id.isNotEmpty) {
      if (soccerPrefs.mainTeam?.id == team.id) return true;
      if (soccerPrefs.teamIds.contains(team.id)) return true;
    }
    final cleanName = team.name.isNotEmpty ? team.name : fallbackName;
    if (soccerPrefs.hasNationalTarget && cleanName.isNotEmpty) {
      return soccerPrefs.country!.normalizedNames
          .contains(normalizeSoccerText(cleanName));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isLive = match.isLive;
    final isFinished = match.isFinished;
    final hasScore = !match.isScheduled;
    final accent = AppTheme.accent(context);

    final statusLabel = isFinished
        ? (match.matchStatus.shortLabel.isNotEmpty
            ? match.matchStatus.shortLabel.toUpperCase()
            : 'FINAL')
        : isLive
            ? (match.time.isNotEmpty
                ? match.time
                : (match.matchStatus.shortLabel.isNotEmpty
                    ? match.matchStatus.shortLabel
                    : 'VIVO'))
            : (match.timeLocalAr.isNotEmpty
                ? match.timeLocalAr
                : match.formattedTime);

    final statusColor = isLive
        ? const Color(0xFFF87171)
        : isFinished
            ? AppTheme.textTertiary(context)
            : (isDark ? V5Colors.white : accent);

    final countdown = _kickoffCountdownLabel(match);
    final homeFollowed = _isFollowedTeam(match.homeTeamData, match.homeTeam);
    final awayFollowed = _isFollowedTeam(match.awayTeamData, match.awayTeam);

    final Color? relAccent = relation == null
        ? null
        : (relation!.isMain
            ? V5Colors.violet400
            : relation!.viaCountry
                ? const Color(0xFF38BDF8)
                : V5Colors.violet300);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          Navigator.of(context).push(
            AppAnimations.createRoute(MatchDetailScreen(match: match)),
          );
        },
        highlightColor: V5Colors.white.withValues(alpha: 0.03),
        splashColor: V5Colors.violet500.withValues(alpha: 0.08),
        child: Stack(
          children: [
            if (relAccent != null)
              Positioned(
                left: 0,
                top: 8,
                bottom: 8,
                width: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: relAccent,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(3),
                    ),
                  ),
                ),
              ),
            Column(
              children: [
                Container(
                  decoration: relAccent != null && isDark
                      ? BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              relAccent.withValues(alpha: 0.08),
                              Colors.transparent,
                            ],
                          ),
                        )
                      : null,
                  padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (relation != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: relAccent!.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: relAccent.withValues(alpha: 0.34),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    V5VectorIcon(
                                      kind: relation!.isMain
                                          ? V5IconKind.star
                                          : relation!.viaCountry
                                              ? V5IconKind.globe
                                              : V5IconKind.shield,
                                      size: 10,
                                      color: relAccent,
                                    ),
                                    const SizedBox(width: 4.5),
                                    Text(
                                      relation!.isMain
                                          ? 'CLUB PRINCIPAL'
                                          : relation!.viaCountry
                                              ? 'MI SELECCIÓN'
                                              : 'CLUB SEGUIDO',
                                      style: AppFont.mono(
                                        fontSize: 8.8,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.3,
                                        color: relAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (match.stageRound.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    match.stageRound,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFont.primary(
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.textTertiary(context),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      Row(
                        children: [
                          // Columna de estado / horario / cuenta regresiva
                          SizedBox(
                            width: 62,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLive
                                        ? const Color(0xFFEF4444)
                                            .withValues(alpha: 0.16)
                                        : (isDark
                                            ? const Color(0xFF151520)
                                            : AppTheme.surface2(context)),
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: isLive
                                          ? const Color(0xFFEF4444)
                                              .withValues(alpha: 0.36)
                                          : (isDark
                                              ? V5Colors.white
                                                  .withValues(alpha: 0.07)
                                              : AppTheme.border(context)),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isLive)
                                        Container(
                                          width: 5.5,
                                          height: 5.5,
                                          margin:
                                              const EdgeInsets.only(right: 4.5),
                                          decoration: const BoxDecoration(
                                            color: Color(0xFFF87171),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      Flexible(
                                        child: Text(
                                          statusLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFont.mono(
                                            color: statusColor,
                                            fontSize: 10.8,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (countdown != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4.5),
                                    child: Text(
                                      countdown,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.mono(
                                        color: V5Colors.violet300,
                                        fontSize: 9.6,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  )
                                else if (relation == null &&
                                    match.stageRound.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4.5),
                                    child: Text(
                                      match.stageRound,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.primary(
                                        color: AppTheme.textTertiary(context),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Equipos y marcador
                          Expanded(
                            child: Column(
                              children: [
                                _TeamScoreLine(
                                  name: match.homeTeamData.name.isNotEmpty
                                      ? match.homeTeamData.name
                                      : match.homeTeam,
                                  logoUrl: match.homeTeamData.logoUrl ?? '',
                                  score: hasScore
                                      ? '${match.homeTeamData.score}'
                                      : null,
                                  redCards: match.homeTeamData.redCards,
                                  isLive: isLive,
                                  isFollowedClub: homeFollowed,
                                  isWinner: isFinished &&
                                      hasScore &&
                                      match.homeTeamData.score >
                                          match.awayTeamData.score,
                                ),
                                const SizedBox(height: 8.5),
                                _TeamScoreLine(
                                  name: match.awayTeamData.name.isNotEmpty
                                      ? match.awayTeamData.name
                                      : match.awayTeam,
                                  logoUrl: match.awayTeamData.logoUrl ?? '',
                                  score: hasScore
                                      ? '${match.awayTeamData.score}'
                                      : null,
                                  redCards: match.awayTeamData.redCards,
                                  isLive: isLive,
                                  isFollowedClub: awayFollowed,
                                  isWinner: isFinished &&
                                      hasScore &&
                                      match.awayTeamData.score >
                                          match.homeTeamData.score,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 10),
                          V5VectorIcon(
                            kind: V5IconKind.chevronRight,
                            size: 14,
                            color: AppTheme.textTertiary(context)
                                .withValues(alpha: 0.65),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (isLive)
                  LinearProgressIndicator(
                    value: match.elapsedPercent.clamp(0.05, 1.0),
                    minHeight: 1.6,
                    backgroundColor: Colors.transparent,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      const Color(0xFFEF4444).withValues(alpha: 0.72),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamScoreLine extends StatelessWidget {
  final String name;
  final String logoUrl;
  final String? score;
  final int redCards;
  final bool isWinner;
  final bool isLive;
  final bool isFollowedClub;

  const _TeamScoreLine({
    required this.name,
    required this.logoUrl,
    this.score,
    this.redCards = 0,
    this.isWinner = false,
    this.isLive = false,
    this.isFollowedClub = false,
  });

  @override
  Widget build(BuildContext context) {
    final emphasize = isWinner || isLive || isFollowedClub;

    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: isFollowedClub
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  color: V5Colors.violet500.withValues(alpha: 0.14),
                  border: Border.all(
                    color: V5Colors.violet400.withValues(alpha: 0.45),
                  ),
                )
              : null,
          child: logoUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: logoUrl,
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  fit: BoxFit.contain,
                  memCacheWidth: 84,
                  errorWidget: (_, __, ___) => V5VectorIcon(
                    kind: V5IconKind.shield,
                    size: 15,
                    color: AppTheme.textTertiary(context),
                  ),
                )
              : V5VectorIcon(
                  kind: V5IconKind.shield,
                  size: 15,
                  color: AppTheme.textTertiary(context),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    color: emphasize
                        ? AppTheme.textPrimary(context)
                        : AppTheme.textSecondary(context),
                    fontSize: 13.8,
                    fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              if (redCards > 0)
                for (var r = 0; r < redCards.clamp(1, 3); r++)
                  Container(
                    width: 6.5,
                    height: 9.5,
                    margin: const EdgeInsets.only(left: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(1.8),
                    ),
                  ),
            ],
          ),
        ),
        if (score != null) ...[
          const SizedBox(width: 10),
          Text(
            score!,
            style: AppFont.mono(
              color: isLive
                  ? const Color(0xFFF87171)
                  : isWinner
                      ? AppTheme.textPrimary(context)
                      : AppTheme.textSecondary(context),
              fontSize: 15.5,
              fontWeight:
                  isLive || isWinner ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _CustomCalendarSheet extends StatefulWidget {
  final DateTime initialDate;

  const _CustomCalendarSheet({required this.initialDate});

  @override
  State<_CustomCalendarSheet> createState() => _CustomCalendarSheetState();
}

class _CustomCalendarSheetState extends State<_CustomCalendarSheet> {
  late DateTime _displayedMonth;
  late DateTime _selectedDate;

  static const _months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  static const _weekdays = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
    _displayedMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
  }

  void _prevMonth() {
    setState(() {
      _displayedMonth =
          DateTime(_displayedMonth.year, _displayedMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _displayedMonth =
          DateTime(_displayedMonth.year, _displayedMonth.month + 1, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final daysInMonth =
        DateUtils.getDaysInMonth(_displayedMonth.year, _displayedMonth.month);
    final firstWeekdayOffset = _displayedMonth.weekday - 1;
    final totalCells = firstWeekdayOffset + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final now = DateTime.now();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PivoteSheetHeader(
              title:
                  '${_months[_displayedMonth.month - 1]} ${_displayedMonth.year}',
              subtitle: 'Elegí una fecha para consultar la agenda',
              icon: Icons.calendar_month_rounded,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PivoteIconButton(
                    size: 36,
                    iconSize: 18,
                    icon: Icons.chevron_left_rounded,
                    onTap: _prevMonth,
                  ),
                  const SizedBox(width: 8),
                  PivoteIconButton(
                    size: 36,
                    iconSize: 18,
                    icon: Icons.chevron_right_rounded,
                    onTap: _nextMonth,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: _weekdays
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: AppFont.mono(
                            color: AppTheme.textTertiary(context),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            for (var r = 0; r < rows; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: List.generate(7, (c) {
                    final cellIndex = r * 7 + c;
                    final dayNum = cellIndex - firstWeekdayOffset + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const Expanded(child: SizedBox(height: 40));
                    }

                    final cellDate = DateTime(
                      _displayedMonth.year,
                      _displayedMonth.month,
                      dayNum,
                    );
                    final isSelected = cellDate.year == _selectedDate.year &&
                        cellDate.month == _selectedDate.month &&
                        cellDate.day == _selectedDate.day;
                    final isToday = cellDate.year == now.year &&
                        cellDate.month == now.month &&
                        cellDate.day == now.day;

                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          unawaited(HapticFeedback.selectionClick());
                          Navigator.of(context).pop(cellDate);
                        },
                        child: Container(
                          height: 40,
                          margin: const EdgeInsets.all(2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? (isDark ? V5Colors.white : accent)
                                : isToday
                                    ? V5Colors.violet500.withValues(alpha: 0.16)
                                    : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: isToday && !isSelected
                                ? Border.all(
                                    color: V5Colors.violet400
                                        .withValues(alpha: 0.48),
                                  )
                                : null,
                          ),
                          child: Text(
                            '$dayNum',
                            style: AppFont.mono(
                              color: isSelected
                                  ? (isDark ? V5Colors.ctaText : Colors.white)
                                  : isToday
                                      ? V5Colors.violet200
                                      : AppTheme.textPrimary(context),
                              fontSize: 13,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
