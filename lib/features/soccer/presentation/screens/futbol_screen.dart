import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';

const Color kPvLiveRed = Color(0xFFFF3B30);
const Color kPvLiveBg = Color(0x26FF3B30);

enum _StatusFilter {
  todos,
  paraMi,
  vivo,
  prox,
  fin,
  seg,
  tv,
}

class FutbolScreen extends StatefulWidget {
  const FutbolScreen({super.key});

  @override
  State<FutbolScreen> createState() => _FutbolScreenState();
}

class _FutbolScreenState extends State<FutbolScreen> {
  _StatusFilter _status = _StatusFilter.todos;
  String _leagueFilter = 'all';
  bool _showSearch = false;
  String _query = '';

  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _daysCtrl = ScrollController();
  final ScrollController _chipsCtrl = ScrollController();
  final ValueNotifier<double> _listScrollY = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    unawaited(FollowedMatchesService.ensureLoaded());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _daysCtrl.dispose();
    _chipsCtrl.dispose();
    _listScrollY.dispose();
    super.dispose();
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n');

  bool _matchesQuery(SoccerMatch m, SoccerLeague lg, String q) {
    if (q.isEmpty) return true;
    final hay = _norm(
      '${m.homeTeam} ${m.homeTeamData.name} ${m.homeTeamData.shortName} '
      '${m.awayTeam} ${m.awayTeamData.name} ${m.awayTeamData.shortName} '
      '${lg.name} ${lg.country} ${m.stageRound}',
    );
    return q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).every(hay.contains);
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
      child: _PvCalendarSheet(initialDate: initial),
    );
    if (picked != null && context.mounted) {
      final now = DateTime.now();
      final isToday = picked.year == now.year &&
          picked.month == now.month &&
          picked.day == now.day;
      setState(() {
        _status = _StatusFilter.todos;
        _leagueFilter = 'all';
      });
      unawaited(
        soccerProvider.selectDate(
          isToday ? 'today' : SoccerProvider.formatDateKey(picked),
        ),
      );
    }
  }

  Future<void> _toggleFollow(SoccerMatch m) async {
    unawaited(HapticFeedback.selectionClick());
    final nowFollowed = await FollowedMatchesService.toggle(m.id);
    if (!mounted) return;
    final h = m.homeTeamData.shortName.isNotEmpty
        ? m.homeTeamData.shortName
        : m.homeTeam;
    final a = m.awayTeamData.shortName.isNotEmpty
        ? m.awayTeamData.shortName
        : m.awayTeam;
    showPvToast(
      context,
      nowFollowed ? 'Siguiendo $h vs $a' : 'Dejaste de seguir el partido',
      bottomMargin: 96,
    );
  }

  void _toggleSearch() {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _searchCtrl.clear();
        _query = '';
        _searchFocus.unfocus();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocus.requestFocus();
        });
      }
    });
  }

  List<_LeagueGroupData> _buildGroups(
    SoccerData data,
    SoccerProvider soccerProvider,
    ChannelProvider channelProvider,
    Set<String> followedIds,
    SoccerPreferences soccerPrefs,
  ) {
    final raw = <_LeagueGroupData>[];
    if (data.leagueGroups.isNotEmpty) {
      for (final g in data.leagueGroups) {
        if (g.matches.isNotEmpty) {
          raw.add(_LeagueGroupData(league: g.league, matches: g.matches));
        }
      }
    } else {
      final byId = <String, List<SoccerMatch>>{};
      final leagues = <String, SoccerLeague>{};
      for (final m in data.matches) {
        final lid = m.leagueData.id.isNotEmpty ? m.leagueData.id : 'other';
        leagues[lid] = m.leagueData;
        byId.putIfAbsent(lid, () => []).add(m);
      }
      for (final e in byId.entries) {
        raw.add(_LeagueGroupData(league: leagues[e.key]!, matches: e.value));
      }
    }

    final q = _norm(_query.trim());
    final out = <_LeagueGroupData>[];

    for (final s in raw) {
      if (_leagueFilter != 'all' && s.league.id != _leagueFilter) continue;
      final list = s.matches.where((m) {
        if (!_matchesQuery(m, s.league, q)) return false;
        switch (_status) {
          case _StatusFilter.todos:
            return true;
          case _StatusFilter.paraMi:
            return soccerPrefs.involves(m) ||
                soccerPrefs.followsLeague(s.league.id);
          case _StatusFilter.vivo:
            return m.isLive;
          case _StatusFilter.prox:
            return m.isScheduled;
          case _StatusFilter.fin:
            return m.isFinished;
          case _StatusFilter.seg:
            return followedIds.contains(m.id);
          case _StatusFilter.tv:
            return m.isWatchable &&
                soccerProvider
                    .resolveChannelsForMatch(m, channelProvider)
                    .isNotEmpty;
        }
      }).toList();

      if (list.isEmpty) continue;
      list.sort((a, b) {
        final da = a.startDateTime ?? DateTime(2099);
        final db = b.startDateTime ?? DateTime(2099);
        return da.compareTo(db);
      });
      out.add(_LeagueGroupData(league: s.league, matches: list));
    }

    // Orden HTML: ligas con partidos en vivo primero, luego horario del primer partido
    out.sort((a, b) {
      final aLive = a.matches.any((m) => m.isLive) ? 1 : 0;
      final bLive = b.matches.any((m) => m.isLive) ? 1 : 0;
      if (bLive != aLive) return bLive.compareTo(aLive);
      if (!soccerPrefs.isEmpty) {
        int tier(_LeagueGroupData s) {
          if (s.matches.any((m) => soccerPrefs.relationFor(m)?.isMain == true)) {
            return 3;
          }
          if (s.matches.any(soccerPrefs.involves)) return 2;
          if (soccerPrefs.followsLeague(s.league.id)) return 1;
          return 0;
        }
        final tDiff = tier(b).compareTo(tier(a));
        if (tDiff != 0) return tDiff;
      }
      final da = a.matches.first.startDateTime ?? DateTime(2099);
      final db = b.matches.first.startDateTime ?? DateTime(2099);
      return da.compareTo(db);
    });

    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final soccerProvider = context.watch<SoccerProvider>();
    final channelProvider = context.watch<ChannelProvider>();
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;

    final data = soccerProvider.selectedDateData;
    final error = soccerProvider.selectedDateError;

    final isInitialLoading = data == null &&
        error == null &&
        (soccerProvider.isLoadingSelectedDate ||
            (soccerProvider.isViewingToday &&
                soccerProvider.lastFetchedAt == null));
    final isRefreshing = soccerProvider.isLoadingSelectedDate && data != null;
    final isOfflineBanner = error != null && data != null;

    final allMatches = data?.matches ?? const <SoccerMatch>[];
    final liveCount = allMatches.where((m) => m.isLive).length;
    final proxCount = allMatches.where((m) => m.isScheduled).length;
    final finCount = allMatches.where((m) => m.isFinished).length;
    final forMeCount = soccerPrefs.isEmpty
        ? 0
        : allMatches
            .where((m) =>
                soccerPrefs.involves(m) ||
                soccerPrefs.followsLeague(m.leagueData.id))
            .length;
    final tvCount = allMatches
        .where((m) =>
            m.isWatchable &&
            soccerProvider.resolveChannelsForMatch(m, channelProvider).isNotEmpty)
        .length;

    // Ligas únicas del día para los chips
    final leagueCounts = <String, _LeagueChipInfo>{};
    for (final m in allMatches) {
      final lg = m.leagueData;
      if (lg.id.isEmpty) continue;
      final prev = leagueCounts[lg.id];
      if (prev == null) {
        leagueCounts[lg.id] = _LeagueChipInfo(league: lg, count: 1);
      } else {
        leagueCounts[lg.id] = _LeagueChipInfo(league: lg, count: prev.count + 1);
      }
    }
    if (_leagueFilter != 'all' && !leagueCounts.containsKey(_leagueFilter)) {
      _leagueFilter = 'all';
    }

    return ValueListenableBuilder<Set<String>>(
      valueListenable: FollowedMatchesService.followedIds,
      builder: (context, followedIds, _) {
        final segCount =
            allMatches.where((m) => followedIds.contains(m.id)).length;
        final groups = data != null
            ? _buildGroups(
                data,
                soccerProvider,
                channelProvider,
                followedIds,
                soccerPrefs,
              )
            : const <_LeagueGroupData>[];

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                p.isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness:
                p.isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: p.bg1,
          ),
          child: Scaffold(
            backgroundColor: p.bg,
            body: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isCard = width >= 600;
                final mqPad = MediaQuery.paddingOf(context);
                final topInset = isCard ? 0.0 : mqPad.top;
                final bottomInset = isCard ? 0.0 : mqPad.bottom;
                final sheetRadius =
                    isCard ? 54.0 : (width <= 420 ? 46.0 : 54.0);
                final heroHeight = topInset + 150.0;
                const overlap = 56.0;
                final sheetTop = heroHeight - overlap;
                final outerPad = isCard ? (width >= 760 ? 24.0 : 16.0) : 0.0;

                Widget screen = ColoredBox(
                  color: p.bg1,
                  child: Stack(
                    children: [
                      // Hero
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _FutbolHero(
                          height: heroHeight,
                          topInset: topInset,
                          liveCount: liveCount,
                          isViewingToday: soccerProvider.isViewingToday,
                          isLoading: isInitialLoading,
                          isRefreshing: isRefreshing,
                          searchOpen: _showSearch || _query.isNotEmpty,
                          prefsActive: !soccerPrefs.isEmpty,
                          onToggleSearch: _toggleSearch,
                          onOpenPrefs: () {
                            HapticFeedback.selectionClick();
                            Navigator.push(
                              context,
                              pvRoute(const SoccerPreferencesScreen(),
                                  context: context),
                            );
                          },
                          onRefresh: () {
                            HapticFeedback.lightImpact();
                            unawaited(soccerProvider.refresh());
                          },
                        ),
                      ),
                      // Sheet con scroll interno
                      Positioned.fill(
                        top: sheetTop,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: p.bg1,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(sheetRadius),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(sheetRadius),
                            ),
                            child: Column(
                              children: [
                                // .fixed del HTML
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(0, 22, 0, 6),
                                  child: Column(
                                    children: [
                                      _DaysStrip(
                                        controller: _daysCtrl,
                                        selectedDateKey:
                                            soccerProvider.selectedDateKey,
                                        onSelectDateKey: (key) {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            _status = _StatusFilter.todos;
                                            _leagueFilter = 'all';
                                          });
                                          unawaited(
                                              soccerProvider.selectDate(key));
                                        },
                                        onOpenCalendar: () =>
                                            _openCustomDatePicker(
                                                context, soccerProvider),
                                      ),
                                      if (allMatches.isNotEmpty) ...[
                                        const SizedBox(height: 14),
                                        _FilterChipsStrip(
                                          controller: _chipsCtrl,
                                          status: _status,
                                          leagueFilter: _leagueFilter,
                                          totalCount: allMatches.length,
                                          forMeCount: forMeCount,
                                          liveCount: liveCount,
                                          proxCount: proxCount,
                                          finCount: finCount,
                                          segCount: segCount,
                                          tvCount: tvCount,
                                          leagues: leagueCounts.values.toList(),
                                          onStatusChanged: (st) {
                                            HapticFeedback.selectionClick();
                                            setState(() => _status = st);
                                          },
                                          onLeagueChanged: (lid) {
                                            HapticFeedback.selectionClick();
                                            setState(() => _leagueFilter = lid);
                                          },
                                        ),
                                      ],
                                      if (_showSearch)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              24, 12, 24, 2),
                                          child: _SearchPill(
                                            controller: _searchCtrl,
                                            focusNode: _searchFocus,
                                            onChanged: (v) =>
                                                setState(() => _query = v),
                                            onClear: () {
                                              _searchCtrl.clear();
                                              setState(() => _query = '');
                                            },
                                          ),
                                        ),
                                      if (isOfflineBanner)
                                        Container(
                                          margin: const EdgeInsets.fromLTRB(
                                              24, 12, 24, 2),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 11),
                                          decoration: BoxDecoration(
                                            color: p.bg3,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(Icons.wifi_off_rounded,
                                                  size: 18, color: p.ink2),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'Sin conexión con el servidor. Mostrando los últimos datos guardados.',
                                                  style: pvFont(
                                                    fontSize: 13,
                                                    height: 1.4,
                                                    color: p.ink2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                // #list del HTML con difuminación suave superior al hacer scroll
                                Expanded(
                                  child: Stack(
                                    children: [
                                      NotificationListener<ScrollNotification>(
                                        onNotification: (n) {
                                          if (n.metrics.axis == Axis.vertical) {
                                            final y = n.metrics.pixels
                                                .clamp(0.0, 48.0);
                                            if ((y - _listScrollY.value).abs() >
                                                0.5) {
                                              _listScrollY.value = y;
                                            }
                                          }
                                          return false;
                                        },
                                        child: _buildListBody(
                                          context,
                                          p: p,
                                          isInitialLoading: isInitialLoading,
                                          error: error,
                                          hasData: data != null,
                                          groups: groups,
                                          followedIds: followedIds,
                                          soccerProvider: soccerProvider,
                                          channelProvider: channelProvider,
                                          bottomInset: bottomInset,
                                        ),
                                      ),
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        child: IgnorePointer(
                                          child: ValueListenableBuilder<double>(
                                            valueListenable: _listScrollY,
                                            builder: (context, y, _) {
                                              final t =
                                                  (y / 24.0).clamp(0.0, 1.0);
                                              if (t <= 0.01) {
                                                return const SizedBox.shrink();
                                              }
                                              return ClipRect(
                                                child: BackdropFilter(
                                                  filter: ui.ImageFilter.blur(
                                                    sigmaX: 10.0 * t,
                                                    sigmaY: 10.0 * t,
                                                  ),
                                                  child: Container(
                                                    height: 18,
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        begin:
                                                            Alignment.topCenter,
                                                        end: Alignment
                                                            .bottomCenter,
                                                        colors: [
                                                          p.bg1.withValues(
                                                              alpha: 0.92 * t),
                                                          p.bg1.withValues(
                                                              alpha: 0.0),
                                                        ],
                                                      ),
                                                      border: Border(
                                                        top: BorderSide(
                                                          color: p.line
                                                              .withValues(
                                                                  alpha: t),
                                                          width: 1,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                if (isCard) {
                  screen = Center(
                    child: Padding(
                      padding: EdgeInsets.all(outerPad),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 680,
                          maxHeight: 920,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(54),
                            border: Border.all(color: p.line, width: 1),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black
                                    .withValues(alpha: p.isDark ? 0.55 : 0.08),
                                blurRadius: 40,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: screen,
                        ),
                      ),
                    ),
                  );
                }

                return screen;
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildListBody(
    BuildContext context, {
    required PvPalette p,
    required bool isInitialLoading,
    required String? error,
    required bool hasData,
    required List<_LeagueGroupData> groups,
    required Set<String> followedIds,
    required SoccerProvider soccerProvider,
    required ChannelProvider channelProvider,
    required double bottomInset,
  }) {
    final bottomPad = bottomInset + 104.0;

    if (isInitialLoading) {
      return ListView.builder(
        primary: true,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 8, 24, bottomPad),
        itemCount: 6,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _ShimmerCard(radius: pvRadiusFor(i, 6)),
        ),
      );
    }

    if (error != null && !hasData) {
      return SingleChildScrollView(
        primary: true,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 40, 24, bottomPad),
        child: _EmptyBox(
          icon: Icons.wifi_off_rounded,
          title: 'No pudimos cargar los partidos',
          subtitle: 'Revisa tu conexión e intenta de nuevo.',
          buttonLabel: 'Reintentar',
          onTap: () => unawaited(soccerProvider.retry()),
        ),
      );
    }

    if (groups.isEmpty) {
      final isSegEmpty = _status == _StatusFilter.seg && followedIds.isEmpty;
      return SingleChildScrollView(
        primary: true,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 40, 24, bottomPad),
        child: _EmptyBox(
          icon: Icons.sports_soccer_rounded,
          title: isSegEmpty ? 'Aún no sigues partidos' : 'No hay partidos',
          subtitle:
              'Toca la estrella de un partido para seguirlo, o prueba con otro filtro.',
          buttonLabel: 'Ver todos',
          onTap: () => setState(() {
            _status = _StatusFilter.todos;
            _leagueFilter = 'all';
            _query = '';
            _searchCtrl.clear();
          }),
        ),
      );
    }

    return ListView.builder(
      primary: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(24, 8, 24, bottomPad),
      itemCount: groups.length,
      itemBuilder: (context, gIdx) {
        final grp = groups[gIdx];
        final liveInGroup = grp.matches.where((m) => m.isLive).length;
        return PvRise(
          index: math.min(gIdx, 5),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // .lh
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: p.bg3,
                          shape: BoxShape.circle,
                        ),
                        child: (grp.league.logoUrl ?? '').isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: grp.league.logoUrl!,
                                cacheManager: ImageCacheHelper.logoCacheManager,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) => Icon(
                                  Icons.emoji_events_outlined,
                                  size: 15,
                                  color: p.ink3,
                                ),
                              )
                            : Icon(
                                Icons.emoji_events_outlined,
                                size: 15,
                                color: p.ink3,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              grp.league.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pvFont(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: p.ink,
                              ),
                            ),
                            if (grp.league.country.isNotEmpty) ...[
                              const SizedBox(height: 1),
                              Row(
                                children: [
                                  if ((grp.league.countryFlag ?? '')
                                      .startsWith('http')) ...[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: CachedNetworkImage(
                                        imageUrl: grp.league.countryFlag!,
                                        cacheManager:
                                            ImageCacheHelper.logoCacheManager,
                                        width: 14,
                                        height: 10,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) =>
                                            const SizedBox.shrink(),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      grp.league.country,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: pvFont(
                                        fontSize: 12.5,
                                        color: p.ink3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (liveInGroup > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const PvPulseDot(size: 8, color: kPvLiveRed),
                            const SizedBox(width: 6),
                            Text(
                              '$liveInGroup en vivo',
                              style: pvFont(
                                fontSize: 12.5,
                                color: p.ink3,
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          '${grp.matches.length} ${grp.matches.length == 1 ? 'partido' : 'partidos'}',
                          style: pvFont(
                            fontSize: 12.5,
                            color: p.ink3,
                          ),
                        ),
                    ],
                  ),
                ),
                // .rows
                for (var i = 0; i < grp.matches.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: _MatchRow(
                      match: grp.matches[i],
                      followed: followedIds.contains(grp.matches[i].id),
                      hasWatchableTv: grp.matches[i].isWatchable &&
                          soccerProvider
                              .resolveChannelsForMatch(
                                  grp.matches[i], channelProvider)
                              .isNotEmpty,
                      borderRadius: pvRadiusFor(i, grp.matches.length),
                      onOpen: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          pvRoute(MatchDetailScreen(match: grp.matches[i]),
                              context: context),
                        );
                      },
                      onToggleFollow: () => _toggleFollow(grp.matches[i]),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LeagueGroupData {
  const _LeagueGroupData({required this.league, required this.matches});
  final SoccerLeague league;
  final List<SoccerMatch> matches;
}

class _LeagueChipInfo {
  const _LeagueChipInfo({required this.league, required this.count});
  final SoccerLeague league;
  final int count;
}

class _FutbolHero extends StatelessWidget {
  const _FutbolHero({
    required this.height,
    required this.topInset,
    required this.liveCount,
    required this.isViewingToday,
    required this.isLoading,
    required this.isRefreshing,
    required this.searchOpen,
    required this.prefsActive,
    required this.onToggleSearch,
    required this.onOpenPrefs,
    required this.onRefresh,
  });

  final double height;
  final double topInset;
  final int liveCount;
  final bool isViewingToday;
  final bool isLoading;
  final bool isRefreshing;
  final bool searchOpen;
  final bool prefsActive;
  final VoidCallback onToggleSearch;
  final VoidCallback onOpenPrefs;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final subtitleText = isLoading
        ? 'Cargando partidos…'
        : (liveCount > 0
            ? '$liveCount ${liveCount == 1 ? 'partido en vivo ahora' : 'partidos en vivo ahora'}'
            : (isViewingToday ? 'Partidos de hoy' : 'Partidos del día'));

    return SizedBox(
      height: height,
      child: ClipRect(
        child: ColoredBox(
          color: p.bg4,
          child: Stack(
            children: [
              Positioned(
                left: -84,
                top: topInset + 70,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
                ),
              ),
              Positioned(
                right: -70,
                top: topInset + 100,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(color: p.line, shape: BoxShape.circle),
                ),
              ),
              Positioned(
                left: 28,
                right: 170,
                top: topInset + 20,
                child: Text(
                  'Fútbol',
                  style: pvFont(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.32,
                    height: 1.1,
                    color: p.ink,
                  ),
                ),
              ),
              Positioned(
                left: 28,
                right: 28,
                top: topInset + 66,
                child: Row(
                  children: [
                    if (liveCount > 0 || isLoading) ...[
                      const PvPulseDot(size: 8, color: kPvLiveRed),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        subtitleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                          color: p.ink2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 20,
                top: topInset + 20,
                child: Row(
                  children: [
                    _HeroCircleBtn(
                      icon: searchOpen ? Icons.close_rounded : Icons.search_rounded,
                      active: searchOpen,
                      tooltip: 'Buscar equipo o liga',
                      onTap: onToggleSearch,
                    ),
                    const SizedBox(width: 8),
                    _HeroCircleBtn(
                      icon: Icons.tune_rounded,
                      active: prefsActive,
                      tooltip: 'Preferencias de fútbol',
                      onTap: onOpenPrefs,
                    ),
                    const SizedBox(width: 8),
                    _HeroRefreshBtn(
                      spinning: isRefreshing,
                      onTap: onRefresh,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCircleBtn extends StatelessWidget {
  const _HeroCircleBtn({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: PvPress(
        scale: 0.9,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.acc : p.bg1,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 19, color: active ? p.on : p.ink),
        ),
      ),
    );
  }
}

class _HeroRefreshBtn extends StatefulWidget {
  const _HeroRefreshBtn({required this.spinning, required this.onTap});

  final bool spinning;
  final VoidCallback onTap;

  @override
  State<_HeroRefreshBtn> createState() => _HeroRefreshBtnState();
}

class _HeroRefreshBtnState extends State<_HeroRefreshBtn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    if (widget.spinning) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _HeroRefreshBtn old) {
    super.didUpdateWidget(old);
    if (widget.spinning && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.spinning && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.reset();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Tooltip(
      message: 'Actualizar jornada',
      child: PvPress(
        scale: 0.9,
        onTap: widget.onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.bg1, shape: BoxShape.circle),
          child: RotationTransition(
            turns: _ctrl,
            child: Icon(Icons.refresh_rounded, size: 19, color: p.ink),
          ),
        ),
      ),
    );
  }
}

class _DaysStrip extends StatelessWidget {
  const _DaysStrip({
    required this.controller,
    required this.selectedDateKey,
    required this.onSelectDateKey,
    required this.onOpenCalendar,
  });

  final ScrollController controller;
  final String selectedDateKey;
  final ValueChanged<String> onSelectDateKey;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final now = DateTime.now();
    final todayKey = SoccerProvider.formatDateKey(now);
    final items = List.generate(7, (i) {
      final d = DateTime(now.year, now.month, now.day + (i - 2));
      final k = SoccerProvider.formatDateKey(d);
      final normalized = k == todayKey ? 'today' : k;
      String weekday;
      if (i == 2) {
        weekday = 'Hoy';
      } else {
        try {
          weekday = DateFormat('E', 'es_AR').format(d).replaceAll('.', '');
          if (weekday.isNotEmpty) {
            weekday = weekday[0].toUpperCase() + weekday.substring(1);
          }
        } catch (_) {
          weekday = '${d.day}';
        }
      }
      return (date: d, key: normalized, label: weekday);
    });

    final isCustomDate = selectedDateKey != 'today' &&
        !items.any((e) => e.key == selectedDateKey);

    return SizedBox(
      height: 64,
      child: ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        itemCount: items.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          if (idx == items.length) {
            final customDate = isCustomDate
                ? DateTime.tryParse(selectedDateKey)
                : null;
            return PvPress(
              scale: 0.95,
              onTap: onOpenCalendar,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 58,
                height: 64,
                decoration: BoxDecoration(
                  color: isCustomDate ? p.acc : p.bg3,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: isCustomDate ? p.on : p.ink3,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      customDate != null ? '${customDate.day}/${customDate.month}' : 'Fecha',
                      style: pvFont(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isCustomDate ? p.on : p.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final item = items[idx];
          final selected = selectedDateKey == item.key;

          return PvPress(
            scale: 0.95,
            onTap: () => onSelectDateKey(item.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 58,
              height: 64,
              decoration: BoxDecoration(
                color: selected ? p.acc : p.bg3,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.label,
                    style: pvFont(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: selected
                          ? p.on.withValues(alpha: 0.7)
                          : p.ink3,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${item.date.day}',
                    style: pvFont(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      color: selected ? p.on : p.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FilterChipsStrip extends StatelessWidget {
  const _FilterChipsStrip({
    required this.controller,
    required this.status,
    required this.leagueFilter,
    required this.totalCount,
    required this.forMeCount,
    required this.liveCount,
    required this.proxCount,
    required this.finCount,
    required this.segCount,
    required this.tvCount,
    required this.leagues,
    required this.onStatusChanged,
    required this.onLeagueChanged,
  });

  final ScrollController controller;
  final _StatusFilter status;
  final String leagueFilter;
  final int totalCount;
  final int forMeCount;
  final int liveCount;
  final int proxCount;
  final int finCount;
  final int segCount;
  final int tvCount;
  final List<_LeagueChipInfo> leagues;
  final ValueChanged<_StatusFilter> onStatusChanged;
  final ValueChanged<String> onLeagueChanged;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final statusItems = <(_StatusFilter, String, int, bool)>[
      (_StatusFilter.todos, 'Todos', totalCount, false),
      if (forMeCount > 0) (_StatusFilter.paraMi, 'Para mí', forMeCount, false),
      (_StatusFilter.vivo, 'En vivo', liveCount, liveCount > 0),
      (_StatusFilter.prox, 'Próximos', proxCount, false),
      (_StatusFilter.fin, 'Finalizados', finCount, false),
      (_StatusFilter.seg, 'Siguiendo', segCount, false),
      if (tvCount > 0) (_StatusFilter.tv, 'En Pivote TV', tvCount, false),
    ];

    return SizedBox(
      height: 40,
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [
            Colors.transparent,
            Colors.black,
            Colors.black,
            Colors.transparent,
          ],
          stops: [0.0, 0.05, 0.95, 1.0],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: ListView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          children: [
            for (var i = 0; i < statusItems.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _ChipPill(
                label: statusItems[i].$2,
                count: statusItems[i].$3,
                liveDot: statusItems[i].$4,
                selected: status == statusItems[i].$1,
                onTap: () => onStatusChanged(statusItems[i].$1),
              ),
            ],
            if (leagues.length > 1) ...[
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                color: p.line,
              ),
              _ChipPill(
                label: 'Todas las ligas',
                selected: leagueFilter == 'all',
                onTap: () => onLeagueChanged('all'),
              ),
              for (final lg in leagues) ...[
                const SizedBox(width: 8),
                _ChipPill(
                  label: lg.league.name.replaceFirst('UEFA ', ''),
                  count: lg.count,
                  logoUrl: lg.league.logoUrl,
                  selected: leagueFilter == lg.league.id,
                  onTap: () => onLeagueChanged(lg.league.id),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ChipPill extends StatelessWidget {
  const _ChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.liveDot = false,
    this.logoUrl,
  });

  final String label;
  final int? count;
  final bool liveDot;
  final String? logoUrl;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPress(
      scale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        decoration: BoxDecoration(
          color: selected ? p.acc : p.bg3,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (liveDot) ...[
              const PvPulseDot(size: 8, color: kPvLiveRed),
              const SizedBox(width: 7),
            ],
            if (logoUrl != null && logoUrl!.isNotEmpty) ...[
              ClipOval(
                child: CachedNetworkImage(
                  imageUrl: logoUrl!,
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  width: 18,
                  height: 18,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 7),
            ],
            Text(
              label,
              style: pvFont(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: selected ? p.on : p.ink,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 7),
              Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? (p.isDark
                          ? const Color(0x24000000)
                          : const Color(0x26FFFFFF))
                      : p.bg1,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '$count',
                  style: pvFont(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: selected ? p.on : p.ink2,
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

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 19, color: p.ink3),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              cursorColor: p.ink,
              style: pvFont(fontSize: 15, color: p.ink),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Filtrar equipo, liga o país…',
                hintStyle: pvFont(fontSize: 14.5, color: p.ink3),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            PvPress(
              scale: 0.9,
              onTap: onClear,
              child: Icon(Icons.close_rounded, size: 18, color: p.ink3),
            ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.match,
    required this.followed,
    required this.hasWatchableTv,
    required this.borderRadius,
    required this.onOpen,
    required this.onToggleFollow,
  });

  final SoccerMatch match;
  final bool followed;
  final bool hasWatchableTv;
  final BorderRadius borderRadius;
  final VoidCallback onOpen;
  final VoidCallback onToggleFollow;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final isLive = match.isLive;
    final isFin = match.isFinished;
    final showScore = isLive || isFin;

    final hScore = match.homeTeamData.score;
    final aScore = match.awayTeamData.score;
    final homeLost = isFin && (match.awayTeamData.winner || aScore > hScore);
    final awayLost = isFin && (match.homeTeamData.winner || hScore > aScore);

    final width = MediaQuery.sizeOf(context).width;
    final timeColWidth = width <= 360 ? 66.0 : (width >= 520 ? 94.0 : 78.0);

    final String mainTime;
    final String badgeText;
    if (isLive) {
      mainTime = match.time.isNotEmpty ? match.time : '●';
      badgeText = 'En vivo';
    } else if (isFin) {
      mainTime = 'FIN';
      badgeText = match.formattedTime.isNotEmpty ? match.formattedTime : 'Final';
    } else {
      mainTime = match.formattedTime.isNotEmpty ? match.formattedTime : '--:--';
      badgeText = match.stageRound.isNotEmpty ? match.stageRound : 'Próximo';
    }

    return Container(
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: borderRadius,
        border: followed
            ? Border.all(color: p.acc, width: 2)
            : (isLive
                ? const Border(left: BorderSide(color: kPvLiveRed, width: 3))
                : null),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          hoverColor: p.bg4,
          highlightColor: p.bg4,
          splashFactory: NoSplash.splashFactory,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 15, 12, 15),
            child: Row(
              children: [
                // .tm
                SizedBox(
                  width: timeColWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        mainTime,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          color: isLive
                              ? kPvLiveRed
                              : (isFin ? p.ink2 : p.ink),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(
                          color: isLive ? kPvLiveBg : p.bg1,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isLive) ...[
                              const PvPulseDot(size: 6, color: kPvLiveRed),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                badgeText.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: pvFont(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.45,
                                  color: isLive
                                      ? kPvLiveRed
                                      : (isFin ? p.ink3 : p.ink2),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // .tt
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TeamLine(
                        team: match.homeTeamData,
                        fallbackName: match.homeTeam,
                        showScore: showScore,
                        dimmed: homeLost,
                        isFinished: isFin,
                      ),
                      const SizedBox(height: 10),
                      _TeamLine(
                        team: match.awayTeamData,
                        fallbackName: match.awayTeam,
                        showScore: showScore,
                        dimmed: awayLost,
                        isFinished: isFin,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PvPress(
                      scale: 0.88,
                      onTap: onToggleFollow,
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.bg1,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          followed
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 19,
                          color: p.ink,
                        ),
                      ),
                    ),
                    if (hasWatchableTv) ...[
                      const SizedBox(height: 6),
                      Icon(Icons.live_tv_rounded, size: 13, color: p.ink3),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TeamLine extends StatelessWidget {
  const _TeamLine({
    required this.team,
    required this.fallbackName,
    required this.showScore,
    required this.dimmed,
    required this.isFinished,
  });

  final SoccerTeam team;
  final String fallbackName;
  final bool showScore;
  final bool dimmed;
  final bool isFinished;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final name = team.shortName.isNotEmpty
        ? team.shortName
        : (team.name.isNotEmpty ? team.name : fallbackName);
    final textOpacity = dimmed ? 0.55 : 1.0;

    return Row(
      children: [
        PvTeamCrest(team: team, fallbackName: name, size: 30),
        const SizedBox(width: 11),
        Expanded(
          child: Opacity(
            opacity: textOpacity,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pvFont(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
        ),
        if (team.redCards > 0) ...[
          const SizedBox(width: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 13,
                decoration: BoxDecoration(
                  color: kPvLiveRed,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '${team.redCards}',
                style: pvFont(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kPvLiveRed,
                ),
              ),
            ],
          ),
        ],
        if (showScore) ...[
          const SizedBox(width: 10),
          Opacity(
            opacity: textOpacity,
            child: SizedBox(
              width: 22,
              child: Text(
                '${team.score}',
                textAlign: TextAlign.right,
                style: pvFont(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isFinished ? (dimmed ? p.ink2 : p.ink) : p.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Escudo circular `.cr` del HTML con iniciales de respaldo sobre color del equipo.
class PvTeamCrest extends StatelessWidget {
  const PvTeamCrest({
    super.key,
    required this.team,
    required this.fallbackName,
    this.size = 30,
  });

  final SoccerTeam team;
  final String fallbackName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final url = team.logoUrl ?? '';
    final pad = size >= 60 ? 8.0 : 3.0;
    final words = fallbackName
        .replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÑ ]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final initials = words.map((w) => w[0]).join().toUpperCase();
    final shortInit =
        initials.length > 3 ? initials.substring(0, 3) : (initials.isEmpty ? 'PV' : initials);

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(pad),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.bg1,
        shape: BoxShape.circle,
      ),
      child: url.isNotEmpty
          ? CachedNetworkImage(
              imageUrl: url,
              cacheManager: ImageCacheHelper.logoCacheManager,
              fit: BoxFit.contain,
              placeholder: (_, __) => Text(
                shortInit,
                style: pvFont(
                  fontSize: size * 0.32,
                  fontWeight: FontWeight.w700,
                  color: p.ink3,
                ),
              ),
              errorWidget: (_, __, ___) => Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: team.primaryColor ?? p.bg4,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  shortInit,
                  style: pvFont(
                    fontSize: size * 0.30,
                    fontWeight: FontWeight.w700,
                    color: team.textColor ?? p.ink,
                  ),
                ),
              ),
            )
          : Text(
              shortInit,
              style: pvFont(
                fontSize: size * 0.32,
                fontWeight: FontWeight.w700,
                color: p.ink3,
              ),
            ),
    );
  }
}

class _ShimmerCard extends StatefulWidget {
  const _ShimmerCard({required this.radius});
  final BorderRadius radius;

  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Container(
          height: 96,
          decoration: BoxDecoration(
            borderRadius: widget.radius,
            gradient: LinearGradient(
              begin: Alignment(-1.5 + _ctrl.value * 3, 0),
              end: Alignment(-0.5 + _ctrl.value * 3, 0),
              colors: [p.bg3, p.bg4, p.bg3],
            ),
          ),
        );
      },
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.buttonLabel,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? buttonLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 76,
          height: 76,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
          child: Icon(icon, size: 32, color: p.ink),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: pvFont(fontSize: 20, fontWeight: FontWeight.w700, color: p.ink),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: pvFont(
              fontSize: 15,
              height: 1.5,
              color: p.ink2,
            ),
          ),
        ),
        if (buttonLabel != null && onTap != null) ...[
          const SizedBox(height: 18),
          PvPress(
            scale: 0.98,
            onTap: onTap,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.acc,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Text(
                buttonLabel!,
                style: pvFont(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.on,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PvCalendarSheet extends StatefulWidget {
  const _PvCalendarSheet({required this.initialDate});
  final DateTime initialDate;

  @override
  State<_PvCalendarSheet> createState() => _PvCalendarSheetState();
}

class _PvCalendarSheetState extends State<_PvCalendarSheet> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialDate;
    _month = DateTime(_selected.year, _selected.month);
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final firstDay = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leadingEmpty = firstDay.weekday - 1;
    final title = DateFormat('MMMM yyyy', 'es_AR').format(_month);
    final capTitle =
        title.isEmpty ? '' : title[0].toUpperCase() + title.substring(1);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                PvPress(
                  scale: 0.9,
                  onTap: () => setState(() {
                    _month = DateTime(_month.year, _month.month - 1);
                  }),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
                    child: Icon(Icons.chevron_left_rounded, color: p.ink),
                  ),
                ),
                Expanded(
                  child: Text(
                    capTitle,
                    textAlign: TextAlign.center,
                    style: pvFont(
                        fontSize: 17, fontWeight: FontWeight.w700, color: p.ink),
                  ),
                ),
                PvPress(
                  scale: 0.9,
                  onTap: () => setState(() {
                    _month = DateTime(_month.year, _month.month + 1);
                  }),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
                    child: Icon(Icons.chevron_right_rounded, color: p.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: ['L', 'M', 'X', 'J', 'V', 'S', 'D']
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: pvFont(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.ink3,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: leadingEmpty + daysInMonth,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemBuilder: (context, idx) {
                if (idx < leadingEmpty) return const SizedBox.shrink();
                final day = idx - leadingEmpty + 1;
                final date = DateTime(_month.year, _month.month, day);
                final isSel = date.year == _selected.year &&
                    date.month == _selected.month &&
                    date.day == _selected.day;
                return PvPress(
                  scale: 0.92,
                  onTap: () => Navigator.pop(context, date),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSel ? p.acc : p.bg3,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '$day',
                      style: pvFont(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: isSel ? p.on : p.ink,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
