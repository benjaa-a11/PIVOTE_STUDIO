import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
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
  following,
  watchable,
  upcoming,
  finished,
}

class FutbolScreen extends StatefulWidget {
  const FutbolScreen({super.key});

  @override
  State<FutbolScreen> createState() => _FutbolScreenState();
}

class _FutbolScreenState extends State<FutbolScreen> {
  _MatchStatusFilter _statusFilter = _MatchStatusFilter.all;
  final Set<String> _collapsedLeagueIds = <String>{};
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _showSearch = false;
  String _searchQuery = '';
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    unawaited(FollowedMatchesService.ensureLoaded());
    _countdownTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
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

  List<_LeagueSectionData> _buildSections(
    SoccerData data,
    SoccerProvider soccerProvider,
    ChannelProvider channelProvider,
    Set<String> followedIds,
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
      return rel.isMain ? 2 : 1;
    }

    final normalizedQ = _normalize(_searchQuery.trim());
    final filtered = <_LeagueSectionData>[];
    for (final s in rawSections) {
      final matching = s.matches.where((m) {
        if (!_matchesQuery(m, s.league, normalizedQ)) return false;
        switch (_statusFilter) {
          case _MatchStatusFilter.all:
            return true;
          case _MatchStatusFilter.forMe:
            return soccerPrefs.involves(m) ||
                soccerPrefs.followsLeague(s.league.id);
          case _MatchStatusFilter.live:
            return m.isLive;
          case _MatchStatusFilter.following:
            return followedIds.contains(m.id);
          case _MatchStatusFilter.watchable:
            return m.isWatchable &&
                soccerProvider
                    .resolveChannelsForMatch(m, channelProvider)
                    .isNotEmpty;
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

    // Orden personalizado: ligas con partidos de mis equipos/país primero, luego mis ligas
    if (!soccerPrefs.isEmpty && filtered.length > 1) {
      int leagueTier(_LeagueSectionData s) {
        if (s.matches.any((m) => soccerPrefs.relationFor(m)?.isMain == true)) {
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
      setState(() => _statusFilter = _MatchStatusFilter.all);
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

  Future<void> _toggleFollowMatch(SoccerMatch match) async {
    final nowFollowed = await FollowedMatchesService.toggle(match.id);
    if (!mounted) return;
    if (nowFollowed) {
      AppNotifications.showSuccess(
        context,
        'Siguiendo ${match.homeTeam} vs ${match.awayTeam}',
        title: 'SIGUIENDO',
      );
    } else {
      AppNotifications.showInfo(
        context,
        'Dejaste de seguir este partido',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final soccerProvider = context.watch<SoccerProvider>();
    final channelProvider = context.watch<ChannelProvider>();
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final accent = AppTheme.accent(context);

    final data = soccerProvider.selectedDateData;
    final error = soccerProvider.selectedDateError;

    final isInitialLoading = data == null &&
        error == null &&
        (soccerProvider.isLoadingSelectedDate ||
            (soccerProvider.isViewingToday &&
                soccerProvider.lastFetchedAt == null));
    final isRefreshingWithData =
        soccerProvider.isLoadingSelectedDate && data != null;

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
    final watchableCount = allMatches
        .where((m) =>
            m.isWatchable &&
            soccerProvider
                .resolveChannelsForMatch(m, channelProvider)
                .isNotEmpty)
        .length;

    return ValueListenableBuilder<Set<String>>(
      valueListenable: FollowedMatchesService.followedIds,
      builder: (context, followedIds, _) {
        final followingCount =
            allMatches.where((m) => followedIds.contains(m.id)).length;
        final sections = data != null
            ? _buildSections(
                data,
                soccerProvider,
                channelProvider,
                followedIds,
                soccerPrefs,
              )
            : const <_LeagueSectionData>[];

        final allKeys = sections
            .map((s) => s.league.id.isNotEmpty ? s.league.id : s.league.name)
            .toSet();
        final allCollapsed =
            allKeys.isNotEmpty && allKeys.every(_collapsedLeagueIds.contains);

        return Scaffold(
          backgroundColor: AppTheme.bg(context),
          body: PivoteAmbientBackdrop(
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: RefreshIndicator(
                    color: accent,
                    backgroundColor: AppTheme.surface1(context),
                    onRefresh: () async {
                      unawaited(HapticFeedback.lightImpact());
                      await soccerProvider.refresh();
                    },
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                      slivers: [
                        // Header principal unificado
                        SliverToBoxAdapter(
                          child: Padding(
                            padding:
                                hPad.add(const EdgeInsets.only(top: 14, bottom: 12)),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Fútbol',
                                        style: AppFont.primary(
                                          color: AppTheme.textPrimary(context),
                                          fontSize: 28,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.7,
                                          height: 1.05,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          if (liveCount > 0) ...[
                                            Container(
                                              width: 6.5,
                                              height: 6.5,
                                              margin: const EdgeInsets.only(
                                                right: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppTheme.danger(context),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ],
                                          Flexible(
                                            child: Text(
                                              liveCount > 0
                                                  ? '$liveCount ${liveCount == 1 ? 'partido en vivo ahora' : 'partidos en vivo ahora'}'
                                                  : (allMatches.isNotEmpty
                                                      ? '${allMatches.length} ${allMatches.length == 1 ? 'partido programado' : 'partidos en agenda'}'
                                                      : 'Agenda deportiva diaria'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFont.primary(
                                                color: liveCount > 0
                                                    ? AppTheme.danger(context)
                                                    : AppTheme.textTertiary(
                                                        context,
                                                      ),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                PivoteIconButton(
                                  icon: Icons.tune_rounded,
                                  size: 40,
                                  iconSize: 19,
                                  active: !soccerPrefs.isEmpty,
                                  tooltip: 'Mis preferencias de fútbol',
                                  onTap: () {
                                    unawaited(HapticFeedback.selectionClick());
                                    Navigator.of(context).push(
                                      AppAnimations.createRoute(
                                        const SoccerPreferencesScreen(),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),
                                if (allMatches.isNotEmpty) ...[
                                  PivoteIconButton(
                                    icon: _showSearch
                                        ? Icons.close_rounded
                                        : Icons.search_rounded,
                                    size: 40,
                                    iconSize: 19,
                                    active: _showSearch ||
                                        _searchQuery.trim().isNotEmpty,
                                    tooltip: 'Buscar equipo o liga',
                                    onTap: _toggleSearch,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (sections.length > 1) ...[
                                  PivoteIconButton(
                                    icon: allCollapsed
                                        ? Icons.unfold_more_rounded
                                        : Icons.unfold_less_rounded,
                                    size: 40,
                                    iconSize: 19,
                                    tooltip: allCollapsed
                                        ? 'Expandir ligas'
                                        : 'Contraer ligas',
                                    onTap: () => _toggleAllLeagues(sections),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                PivoteIconButton(
                                  icon: Icons.refresh_rounded,
                                  size: 40,
                                  iconSize: 19,
                                  active: isRefreshingWithData,
                                  tooltip: 'Actualizar jornada',
                                  onTap: () {
                                    unawaited(HapticFeedback.lightImpact());
                                    unawaited(soccerProvider.refresh());
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Buscador rápido desplegable por equipo o liga
                        SliverToBoxAdapter(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: _showSearch
                                ? Padding(
                                    padding:
                                        hPad.add(const EdgeInsets.only(bottom: 12)),
                                    child: Container(
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: AppTheme.surface1(context),
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.md),
                                        border: Border.all(
                                          color: _searchFocusNode.hasFocus
                                              ? accent.withValues(alpha: 0.55)
                                              : AppTheme.border(context),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const SizedBox(width: 12),
                                          Icon(
                                            Icons.search_rounded,
                                            size: 18,
                                            color: AppTheme.textTertiary(context),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller: _searchController,
                                              focusNode: _searchFocusNode,
                                              contextMenuBuilder:
                                                  PivoteContextMenu
                                                      .editableTextBuilder,
                                              onChanged: (v) => setState(
                                                () => _searchQuery = v,
                                              ),
                                              style: AppFont.primary(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.textPrimary(
                                                  context,
                                                ),
                                              ),
                                              decoration: InputDecoration(
                                                isDense: true,
                                                border: InputBorder.none,
                                                hintText:
                                                    'Filtrar equipo, liga o país...',
                                                hintStyle: AppFont.primary(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: AppTheme.textTertiary(
                                                    context,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (_searchQuery.isNotEmpty)
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(
                                                  () => _searchQuery = '',
                                                );
                                              },
                                              icon: Icon(
                                                Icons.close_rounded,
                                                size: 17,
                                                color: AppTheme.textTertiary(
                                                  context,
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

                        // Selector de fecha moderno (Ayer · Hoy · Mañana · Fecha)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding:
                                hPad.add(const EdgeInsets.only(bottom: 12)),
                            child: _DateSelectorBar(
                              selectedDateKey: soccerProvider.selectedDateKey,
                              onSelectDateKey: (k) {
                                setState(
                                  () => _statusFilter = _MatchStatusFilter.all,
                                );
                                unawaited(soccerProvider.selectDate(k));
                              },
                              onPickCustomDate: () =>
                                  _openCustomDatePicker(context, soccerProvider),
                            ),
                          ),
                        ),

                        // Barra sutil de actualización en segundo plano
                        SliverToBoxAdapter(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            child: isRefreshingWithData
                                ? Padding(
                                    padding: hPad
                                        .add(const EdgeInsets.only(bottom: 10)),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                      child: LinearProgressIndicator(
                                        minHeight: 2.5,
                                        backgroundColor:
                                            AppTheme.surface2(context),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          accent,
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),

                        // Banner de personalización si el usuario aún no eligió equipo/país
                        if (soccerPrefsProvider.isLoaded &&
                            soccerPrefs.isEmpty &&
                            !soccerPrefs.nudgeDismissed)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding:
                                  hPad.add(const EdgeInsets.only(bottom: 12)),
                              child: _SoccerPreferencesNudge(
                                onConfigure: () {
                                  unawaited(HapticFeedback.selectionClick());
                                  Navigator.of(context).push(
                                    AppAnimations.createRoute(
                                      const SoccerPreferencesScreen(),
                                    ),
                                  );
                                },
                                onDismiss: () => unawaited(
                                  soccerPrefsProvider.dismissNudge(),
                                ),
                              ),
                            ),
                          ),

                        // Filtros rápidos de estado
                        if (allMatches.isNotEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: SizedBox(
                                height: 36,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  physics: const ClampingScrollPhysics(),
                                  padding: hPad,
                                  children: [
                                    PivoteFilterPill(
                                      label: 'Todos',
                                      count: allMatches.length,
                                      selected: _statusFilter ==
                                          _MatchStatusFilter.all,
                                      onTap: () => setState(() =>
                                          _statusFilter =
                                              _MatchStatusFilter.all),
                                    ),
                                    if (forMeCount > 0) ...[
                                      const SizedBox(width: 8),
                                      PivoteFilterPill(
                                        label: 'Para mí',
                                        icon: Icons.favorite_rounded,
                                        count: forMeCount,
                                        selected: _statusFilter ==
                                            _MatchStatusFilter.forMe,
                                        onTap: () => setState(() =>
                                            _statusFilter =
                                                _MatchStatusFilter.forMe),
                                      ),
                                    ],
                                    if (liveCount > 0) ...[
                                      const SizedBox(width: 8),
                                      PivoteFilterPill(
                                        label: 'En vivo',
                                        icon: Icons.fiber_manual_record_rounded,
                                        liveIcon: true,
                                        count: liveCount,
                                        selected: _statusFilter ==
                                            _MatchStatusFilter.live,
                                        onTap: () => setState(() =>
                                            _statusFilter =
                                                _MatchStatusFilter.live),
                                      ),
                                    ],
                                    if (followingCount > 0) ...[
                                      const SizedBox(width: 8),
                                      PivoteFilterPill(
                                        label: 'Siguiendo',
                                        icon: Icons.star_rounded,
                                        count: followingCount,
                                        selected: _statusFilter ==
                                            _MatchStatusFilter.following,
                                        onTap: () => setState(() =>
                                            _statusFilter =
                                                _MatchStatusFilter.following),
                                      ),
                                    ],
                                    if (watchableCount > 0) ...[
                                      const SizedBox(width: 8),
                                      PivoteFilterPill(
                                        label: 'En Pivote TV',
                                        icon: Icons.live_tv_rounded,
                                        count: watchableCount,
                                        selected: _statusFilter ==
                                            _MatchStatusFilter.watchable,
                                        onTap: () => setState(() =>
                                            _statusFilter =
                                                _MatchStatusFilter.watchable),
                                      ),
                                    ],
                                    if (upcomingCount > 0) ...[
                                      const SizedBox(width: 8),
                                      PivoteFilterPill(
                                        label: 'Próximos',
                                        count: upcomingCount,
                                        selected: _statusFilter ==
                                            _MatchStatusFilter.upcoming,
                                        onTap: () => setState(() =>
                                            _statusFilter =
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
                                        onTap: () => setState(() =>
                                            _statusFilter =
                                                _MatchStatusFilter.finished),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // Contenido principal
                        if (isInitialLoading)
                          const PivoteFutbolSkeleton(leagueCount: 3)
                        else if (error != null && data == null)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: AppStateView.error(
                              icon: Icons.wifi_off_rounded,
                              title: 'Error de conexión',
                              subtitle:
                                  'No se pudo cargar la jornada futbolística.',
                              actionLabel: 'Reintentar',
                              onAction: () =>
                                  unawaited(soccerProvider.refresh()),
                            ),
                          )
                        else if (sections.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: AppStateView.empty(
                              icon: Icons.sports_soccer_rounded,
                              title: _searchQuery.trim().isNotEmpty
                                  ? 'Sin resultados para "$_searchQuery"'
                                  : _statusFilter == _MatchStatusFilter.all
                                      ? 'Sin partidos para esta fecha'
                                      : 'Sin partidos en este filtro',
                              subtitle: _searchQuery.trim().isNotEmpty
                                  ? 'Probá buscando otro equipo o liga.'
                                  : _statusFilter == _MatchStatusFilter.all
                                      ? 'Probá seleccionando otro día en el calendario superior.'
                                      : 'Cambiá el filtro superior para ver toda la jornada.',
                              actionLabel: _searchQuery.trim().isNotEmpty ||
                                      _statusFilter != _MatchStatusFilter.all
                                  ? 'Restablecer filtros'
                                  : null,
                              onAction: _searchQuery.trim().isNotEmpty ||
                                      _statusFilter != _MatchStatusFilter.all
                                  ? () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _statusFilter = _MatchStatusFilter.all;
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
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 14),
                              itemBuilder: (context, idx) {
                                final section = sections[idx];
                                final leagueKey = section.league.id.isNotEmpty
                                    ? section.league.id
                                    : section.league.name;
                                return AppAnimations.staggeredSlideIn(
                                  index: idx,
                                  delay: const Duration(milliseconds: 35),
                                  child: _LeagueGroupCard(
                                    league: section.league,
                                    matches: section.matches,
                                    channelProvider: channelProvider,
                                    soccerProvider: soccerProvider,
                                    soccerPrefs: soccerPrefs,
                                    followedIds: followedIds,
                                    collapsed:
                                        _collapsedLeagueIds.contains(leagueKey),
                                    onToggleCollapse: () =>
                                        _toggleLeagueCollapse(leagueKey),
                                    onToggleFollow: _toggleFollowMatch,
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
          ),
        );
      },
    );
  }
}

class _LeagueSectionData {
  final SoccerLeague league;
  final List<SoccerMatch> matches;

  const _LeagueSectionData({required this.league, required this.matches});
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
    final accent = AppTheme.accent(context);
    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowColor: accent,
      glowAlignment: const Alignment(-0.85, -0.8),
      glowOpacity: 1.05,
      highlighted: true,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.accentDim(context),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: accent.withValues(alpha: 0.34)),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.notifications_active_rounded,
                size: 19, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personalizá tu fútbol',
                  style: AppFont.primary(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Elegí tu equipo y país para verlos primero y recibir avisos antes del partido.',
                  style: AppFont.primary(
                    fontSize: 11.6,
                    height: 1.32,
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
            borderRadius: BorderRadius.circular(AppRadius.sm),
            onTap: onConfigure,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'Elegir',
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.onAccent(context),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.close_rounded,
                size: 16,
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
  final ChannelProvider channelProvider;
  final SoccerProvider soccerProvider;
  final SoccerPreferences soccerPrefs;
  final Set<String> followedIds;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final ValueChanged<SoccerMatch> onToggleFollow;

  const _LeagueGroupCard({
    required this.league,
    required this.matches,
    required this.channelProvider,
    required this.soccerProvider,
    required this.soccerPrefs,
    required this.followedIds,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onToggleFollow,
  });

  @override
  Widget build(BuildContext context) {
    final hasLive = matches.any((m) => m.isLive);
    final isFavLeague = soccerPrefs.followsLeague(league.id);
    final hasMyTeam = matches.any(soccerPrefs.involves);
    final accent = AppTheme.accent(context);

    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowColor: hasLive ? AppTheme.danger(context) : accent,
      glowAlignment: const Alignment(-0.85, -0.9),
      glowOpacity: hasLive
          ? 1.10
          : (hasMyTeam || isFavLeague)
              ? 0.95
              : 0.60,
      highlighted: hasLive || hasMyTeam,
      child: Column(
        children: [
          // Cabecera de liga colapsable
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
                          bottom: BorderSide(color: AppTheme.border(context)),
                        ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      padding: const EdgeInsets.all(4.5),
                      decoration: BoxDecoration(
                        color: AppTheme.surface2(context),
                        borderRadius: BorderRadius.circular(AppRadius.xs + 1),
                        border: Border.all(
                          color: (isFavLeague || hasMyTeam)
                              ? accent.withValues(alpha: 0.36)
                              : AppTheme.border(context),
                        ),
                      ),
                      child: (league.logoUrl ?? '').isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: league.logoUrl!,
                              cacheManager: ImageCacheHelper.logoCacheManager,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) => Icon(
                                Icons.emoji_events_outlined,
                                color: AppTheme.textTertiary(context),
                                size: 16,
                              ),
                            )
                          : Icon(
                              Icons.emoji_events_outlined,
                              color: AppTheme.textTertiary(context),
                              size: 16,
                            ),
                    ),
                    const SizedBox(width: 10),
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
                                      : 'Torneo',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.primary(
                                    color: AppTheme.textPrimary(context),
                                    fontSize: 14.2,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              if (isFavLeague) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentDim(context),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                  child: Text(
                                    'TU LIGA',
                                    style: AppFont.mono(
                                      fontSize: 8.8,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (league.country.isNotEmpty)
                            Text(
                              league.country,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                color: AppTheme.textTertiary(context),
                                fontSize: 11.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: hasLive
                            ? AppTheme.dangerDim(context)
                            : AppTheme.surface2(context),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: hasLive
                              ? AppTheme.danger(context).withValues(alpha: 0.34)
                              : AppTheme.border(context),
                        ),
                      ),
                      child: Text(
                        '${matches.length}',
                        style: AppFont.mono(
                          color: hasLive
                              ? AppTheme.danger(context)
                              : AppTheme.textTertiary(context),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: collapsed ? -0.25 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Filas de partidos con colapso suave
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
                      color: AppTheme.border(context),
                    ),
                  _MatchRow(
                    match: matches[i],
                    relation: soccerPrefs.relationFor(matches[i]),
                    isFollowed: followedIds.contains(matches[i].id),
                    onToggleFollow: () => onToggleFollow(matches[i]),
                    resolvedChannels: matches[i].isWatchable
                        ? soccerProvider.resolveChannelsForMatch(
                            matches[i],
                            channelProvider,
                          )
                        : const <Channel>[],
                  ),
                ],
              ],
            ),
            secondChild: const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final SoccerMatch match;
  final MatchRelation? relation;
  final bool isFollowed;
  final VoidCallback onToggleFollow;
  final List<Channel> resolvedChannels;

  const _MatchRow({
    required this.match,
    required this.relation,
    required this.isFollowed,
    required this.onToggleFollow,
    required this.resolvedChannels,
  });

  String? _kickoffCountdownLabel(SoccerMatch m) {
    if (!m.isScheduled) return null;
    final start = m.startDateTime;
    if (start == null) return null;
    final diff = start.difference(DateTime.now());
    if (diff.isNegative || diff.inMinutes > 180) return null;
    if (diff.inMinutes < 1) return 'Ya comienza';
    if (diff.inMinutes < 60) return 'En ${diff.inMinutes} min';
    final h = diff.inHours;
    final remM = diff.inMinutes % 60;
    return remM > 0 ? 'En ${h}h ${remM}m' : 'En ${h}h';
  }

  void _openWatchChannel(BuildContext context) {
    if (resolvedChannels.isEmpty) return;
    unawaited(HapticFeedback.lightImpact());

    if (resolvedChannels.length == 1) {
      Navigator.of(context).push(
        AppAnimations.createRoute(
          PlayerScreen(channel: resolvedChannels.first),
        ),
      );
      return;
    }

    AppDialogs.showModal<void>(
      context: context,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PivoteSheetHeader(
                title: 'Elegí señal en vivo',
                subtitle: '${match.homeTeam} vs ${match.awayTeam}',
                icon: Icons.live_tv_rounded,
              ),
              const SizedBox(height: 14),
              for (final ch in resolvedChannels)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PivoteDiffusedCard(
                    borderRadius: AppRadius.md,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        AppAnimations.createRoute(PlayerScreen(channel: ch)),
                      );
                    },
                    child: Row(
                      children: [
                        Icon(
                          Icons.play_circle_fill_rounded,
                          color: AppTheme.accent(context),
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ch.name,
                                style: AppFont.primary(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                              if (ch.category.isNotEmpty)
                                Text(
                                  ch.category,
                                  style: AppFont.primary(
                                    fontSize: 11.5,
                                    color: AppTheme.textTertiary(context),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppTheme.textTertiary(context),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isLive = match.isLive;
    final isFinished = match.isFinished;
    final hasScore = !match.isScheduled;
    final canWatch = match.isWatchable && resolvedChannels.isNotEmpty;
    final accent = AppTheme.accent(context);

    final homeColor = match.homeTeamData.primaryColor;
    final statusLabel = isFinished
        ? (match.matchStatus.shortLabel.isNotEmpty
            ? match.matchStatus.shortLabel.toUpperCase()
            : 'FIN')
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
        ? AppTheme.danger(context)
        : isFinished
            ? AppTheme.textTertiary(context)
            : accent;

    final countdown = _kickoffCountdownLabel(match);
    final tvLabel = match.tvChannels.isNotEmpty
        ? match.tvChannels.take(2).map((c) => c.name).join(' · ')
        : '';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          unawaited(HapticFeedback.lightImpact());
          Navigator.of(context).push(
            AppAnimations.createRoute(MatchDetailScreen(match: match)),
          );
        },
        onLongPress: onToggleFollow,
        child: Column(
          children: [
            Container(
              decoration: homeColor != null
                  ? BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          homeColor.withValues(alpha: isDark ? 0.075 : 0.045),
                          Colors.transparent,
                        ],
                      ),
                    )
                  : null,
              padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Columna de estado / horario / cuenta regresiva
                      SizedBox(
                        width: 60,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isLive
                                    ? AppTheme.dangerDim(context)
                                    : (match.isScheduled
                                        ? AppTheme.accentDim(context)
                                        : AppTheme.surface2(context)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isLive)
                                    Container(
                                      width: 5.5,
                                      height: 5.5,
                                      margin: const EdgeInsets.only(right: 4),
                                      decoration: BoxDecoration(
                                        color: AppTheme.danger(context),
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
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (countdown != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  countdown,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.mono(
                                    color: accent,
                                    fontSize: 9.6,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else if (match.stageRound.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  match.stageRound,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.primary(
                                    color: AppTheme.textTertiary(context),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),

                      // Equipos + marcador (limpio, sin goleadores en la agenda)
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
                              isWinner: isFinished &&
                                  hasScore &&
                                  match.homeTeamData.score >
                                      match.awayTeamData.score,
                            ),
                            const SizedBox(height: 8),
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
                              isWinner: isFinished &&
                                  hasScore &&
                                  match.awayTeamData.score >
                                      match.homeTeamData.score,
                            ),
                          ],
                        ),
                      ),

                      // Acción rápida de seguimiento (estrella sutil)
                      const SizedBox(width: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onToggleFollow,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            isFollowed
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: 19,
                            color: isFollowed
                                ? accent
                                : AppTheme.textTertiary(context)
                                    .withValues(alpha: 0.65),
                          ),
                        ),
                      ),

                      // Botón "Ver" cuando hay señal en Pivote
                      if (canWatch) ...[
                        const SizedBox(width: 4),
                        ApplePressable(
                          scaleDownFactor: 0.94,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          onTap: () => _openWatchChannel(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10.5,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  isLive ? AppTheme.danger(context) : accent,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: isLive
                                      ? Colors.white
                                      : AppTheme.onAccent(context),
                                  size: 16,
                                ),
                                const SizedBox(width: 2.5),
                                Text(
                                  'Ver',
                                  style: AppFont.primary(
                                    color: isLive
                                        ? Colors.white
                                        : AppTheme.onAccent(context),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Etiqueta personalizada (Mi equipo / Mi país / Seguido) + canal de TV
                  if (relation != null ||
                      (tvLabel.isNotEmpty && !isFinished)) ...[
                    const SizedBox(height: 7),
                    Padding(
                      padding: const EdgeInsets.only(left: 68),
                      child: Row(
                        children: [
                          if (relation != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.accentDim(context),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.34),
                                ),
                              ),
                              child: Text(
                                relation!.isMain
                                    ? 'MI EQUIPO'
                                    : relation!.viaCountry
                                        ? 'MI PAÍS'
                                        : 'SEGUIDO',
                                style: AppFont.mono(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                            if (tvLabel.isNotEmpty && !isFinished)
                              const SizedBox(width: 8),
                          ],
                          if (tvLabel.isNotEmpty && !isFinished) ...[
                            Icon(
                              Icons.tv_rounded,
                              size: 11.5,
                              color: AppTheme.textTertiary(context),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                tvLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFont.primary(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textTertiary(context),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Barra sutil de progreso en vivo (0' a 90')
            if (isLive)
              LinearProgressIndicator(
                value: match.elapsedPercent.clamp(0.05, 1.0),
                minHeight: 2.0,
                backgroundColor: AppTheme.surface2(context),
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppTheme.danger(context).withValues(alpha: 0.78),
                ),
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

  const _TeamScoreLine({
    required this.name,
    required this.logoUrl,
    this.score,
    this.redCards = 0,
    this.isWinner = false,
    this.isLive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 21,
          height: 21,
          child: logoUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: logoUrl,
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => Icon(
                    Icons.shield_outlined,
                    size: 16,
                    color: AppTheme.textTertiary(context),
                  ),
                )
              : Icon(
                  Icons.shield_outlined,
                  size: 16,
                  color: AppTheme.textTertiary(context),
                ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    color: isWinner || isLive
                        ? AppTheme.textPrimary(context)
                        : AppTheme.textSecondary(context),
                    fontSize: 13.5,
                    fontWeight:
                        isWinner || isLive ? FontWeight.w700 : FontWeight.w600,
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
                      color: AppTheme.danger(context),
                      borderRadius: BorderRadius.circular(1.8),
                    ),
                  ),
            ],
          ),
        ),
        if (score != null) ...[
          const SizedBox(width: 8),
          Text(
            score!,
            style: AppFont.mono(
              color: isWinner || isLive
                  ? AppTheme.accent(context)
                  : AppTheme.textPrimary(context),
              fontSize: 15,
              fontWeight: FontWeight.w800,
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
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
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
              subtitle: 'Elegí un día para ver la jornada',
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
                                ? accent
                                : isToday
                                    ? AppTheme.accentDim(context)
                                    : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: isToday && !isSelected
                                ? Border.all(
                                    color: accent.withValues(alpha: 0.45),
                                  )
                                : null,
                          ),
                          child: Text(
                            '$dayNum',
                            style: AppFont.mono(
                              color: isSelected
                                  ? onAccent
                                  : isToday
                                      ? accent
                                      : AppTheme.textPrimary(context),
                              fontSize: 13,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.w800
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
