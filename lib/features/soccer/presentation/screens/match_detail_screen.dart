import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class MatchDetailScreen extends StatefulWidget {
  final SoccerMatch match;

  const MatchDetailScreen({super.key, required this.match});

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  final SoccerService _service = SoccerService();
  SoccerMatchDetail? _detail;
  bool _loading = true;
  String? _error;
  int _tab = 0; // 0: Resumen, 1: Alineaciones, 2: Estadísticas
  bool _lineupAway = false;
  Timer? _refreshTimer;
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);

  SoccerMatch get _match => _detail?.match ?? widget.match;

  @override
  void initState() {
    super.initState();
    unawaited(FollowedMatchesService.ensureLoaded());
    _loadDetail();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _scrollY.dispose();
    super.dispose();
  }

  Future<void> _loadDetail({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final detail = await _service.fetchMatchDetail(widget.match.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
      _syncRefreshTimer(detail.match);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_detail == null) {
          _error = 'No se pudo cargar el detalle completo del partido.';
        }
      });
      _syncRefreshTimer(_match);
    }
  }

  void _syncRefreshTimer(SoccerMatch match) {
    if (match.isLive) {
      _refreshTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) unawaited(_loadDetail(silent: true));
      });
    } else {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    }
  }

  Future<void> _toggleFollow() async {
    unawaited(HapticFeedback.selectionClick());
    final nowFollowed = await FollowedMatchesService.toggle(_match.id);
    if (!mounted) return;
    final h = _match.homeTeamData.shortName.isNotEmpty
        ? _match.homeTeamData.shortName
        : _match.homeTeam;
    final a = _match.awayTeamData.shortName.isNotEmpty
        ? _match.awayTeamData.shortName
        : _match.awayTeam;
    showPvToast(
      context,
      nowFollowed ? 'Siguiendo $h vs $a' : 'Dejaste de seguir el partido',
    );
  }

  Future<void> _showTeamPreferenceSheet(
    BuildContext context,
    SoccerTeam team,
    String leagueName,
  ) async {
    if (team.id.isEmpty && team.name.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    final prefsProvider = context.read<SoccerPreferencesProvider>();
    final prefs = prefsProvider.prefs;
    final prefTeam = PrefTeam.fromSoccerTeam(team, leagueName: leagueName);
    final isMain = prefs.mainTeam?.id == prefTeam.id && prefTeam.id.isNotEmpty;
    final isFollowed =
        prefs.teams.any((t) => t.id == prefTeam.id) && prefTeam.id.isNotEmpty;

    await AppDialogs.showModal<void>(
      context: context,
      child: Builder(
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PivoteSheetHeader(
                  title: team.name,
                  subtitle: leagueName.isNotEmpty
                      ? leagueName
                      : 'Preferencias y alertas de partido',
                  icon: Icons.shield_rounded,
                ),
                const SizedBox(height: 16),
                PvGroup(
                  bottom: 0,
                  items: [
                    if (prefTeam.id.isNotEmpty)
                      PvItem(
                        icon: isMain
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        title: isMain
                            ? 'Quitar como mi equipo favorito'
                            : 'Marcar como mi equipo favorito',
                        subtitle:
                            'Prioridad en la agenda y alertas antes de jugar',
                        onTap: () async {
                          Navigator.pop(ctx);
                          await prefsProvider.setMainTeam(
                            isMain ? null : prefTeam,
                          );
                          if (!context.mounted) return;
                          showPvToast(
                            context,
                            isMain
                                ? 'Quitado como equipo favorito'
                                : '${team.name} es ahora tu equipo favorito',
                          );
                        },
                      ),
                    if (prefTeam.id.isNotEmpty && !isMain)
                      PvItem(
                        icon: isFollowed
                            ? Icons.notifications_off_outlined
                            : Icons.notifications_active_outlined,
                        title: isFollowed
                            ? 'Dejar de seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}'
                            : 'Seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}',
                        subtitle: isFollowed
                            ? 'Ya no recibirás avisos de sus partidos'
                            : 'Recibir avisos cuando esté por jugar',
                        onTap: () async {
                          Navigator.pop(ctx);
                          if (isFollowed) {
                            await prefsProvider.removeTeam(prefTeam.id);
                          } else {
                            await prefsProvider
                                .setTeams([...prefs.teams, prefTeam]);
                          }
                          if (!context.mounted) return;
                          showPvToast(
                            context,
                            isFollowed
                                ? 'Dejaste de seguir a ${team.name}'
                                : 'Ahora seguís a ${team.name}',
                          );
                        },
                      ),
                    PvItem(
                      icon: Icons.tune_rounded,
                      title: 'Administrar todas mis preferencias',
                      subtitle: 'Equipos, país, ligas y alertas',
                      chevron: true,
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          pvRoute(const SoccerPreferencesScreen(),
                              context: context),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final match = _match;
    final channelProvider = context.watch<ChannelProvider>();
    final soccerProvider = context.watch<SoccerProvider>();

    final resolvedChannels = match.isWatchable
        ? soccerProvider.resolveChannelsForMatch(match, channelProvider)
        : const <Channel>[];

    return ValueListenableBuilder<Set<String>>(
      valueListenable: FollowedMatchesService.followedIds,
      builder: (context, followedIds, _) {
        final isFollowed = followedIds.contains(match.id);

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
                      NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n.metrics.axis == Axis.vertical) {
                            final y = n.metrics.pixels.clamp(0.0, 280.0);
                            if ((y - _scrollY.value).abs() > 0.5) {
                              _scrollY.value = y;
                            }
                          }
                          return false;
                        },
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Stack(
                                children: [
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    child: ValueListenableBuilder<double>(
                                      valueListenable: _scrollY,
                                      builder: (context, y, _) {
                                        final fade =
                                            ((y - 10) / 58).clamp(0.0, 1.0);
                                        return _DetailHero(
                                          height: heroHeight,
                                          topInset: topInset,
                                          titleOpacity: 1.0 - fade,
                                        );
                                      },
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.only(top: sheetTop),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: p.bg1,
                                        borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(sheetRadius),
                                        ),
                                      ),
                                      child: Padding(
                                        padding: EdgeInsets.fromLTRB(
                                          24,
                                          24,
                                          24,
                                          32 + bottomInset,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            PvRise(
                                              index: 0,
                                              child: _MatchHeaderCard(
                                                match: match,
                                                stageScores:
                                                    _detail?.stageScores ??
                                                        const [],
                                                onTapHome: () =>
                                                    _showTeamPreferenceSheet(
                                                  context,
                                                  match.homeTeamData,
                                                  match.leagueData.name,
                                                ),
                                                onTapAway: () =>
                                                    _showTeamPreferenceSheet(
                                                  context,
                                                  match.awayTeamData,
                                                  match.leagueData.name,
                                                ),
                                              ),
                                            ),
                                            if (resolvedChannels.isNotEmpty)
                                              PvRise(
                                                index: 1,
                                                child: _WatchInPivoteBlock(
                                                  channels: resolvedChannels,
                                                ),
                                              ),
                                            PvRise(
                                              index: 2,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 22, bottom: 4),
                                                child: _SegmentedTabs(
                                                  labels: const [
                                                    'Resumen',
                                                    'Alineaciones',
                                                    'Estadísticas',
                                                  ],
                                                  selected: _tab,
                                                  onChanged: (i) {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    setState(() => _tab = i);
                                                  },
                                                ),
                                              ),
                                            ),
                                            AnimatedSwitcher(
                                              duration: pvReduceMotion(context)
                                                  ? Duration.zero
                                                  : const Duration(
                                                      milliseconds: 220),
                                              child: KeyedSubtree(
                                                key: ValueKey<int>(_tab),
                                                child: _buildTabContent(
                                                  context,
                                                  match,
                                                  channelProvider,
                                                  soccerProvider,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Cabecera fija con difuminación suave, botón atrás y marcador compacto
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: ValueListenableBuilder<double>(
                          valueListenable: _scrollY,
                          builder: (context, y, _) {
                            final t = ((y - 16) / 76).clamp(0.0, 1.0);
                            final showCompactScore = y > 155;
                            final homeName =
                                match.homeTeamData.shortName.isNotEmpty
                                    ? match.homeTeamData.shortName
                                    : match.homeTeam;
                            final awayName =
                                match.awayTeamData.shortName.isNotEmpty
                                    ? match.awayTeamData.shortName
                                    : match.awayTeam;
                            final scoreLabel = match.isScheduled
                                ? '$homeName vs $awayName'
                                : '$homeName ${match.homeTeamData.score}-${match.awayTeamData.score} $awayName';
                            final subLabel = showCompactScore
                                ? (match.isLive
                                    ? 'En vivo${match.time.isNotEmpty ? ' · ${match.time}' : ''}'
                                    : (match.isFinished
                                        ? 'Finalizado'
                                        : match.formattedTime))
                                : null;

                            return PvStickyTopBar(
                              title: showCompactScore ? scoreLabel : 'Partido',
                              subtitle: subLabel,
                              topInset: topInset,
                              progress: t,
                              showBack: true,
                              centerTitle: true,
                              onBack: () => Navigator.maybePop(context),
                              trailing: PvIconButton(
                                icon: isFollowed
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                iconSize: 22,
                                surfaceColor: t > 0.45 ? p.bg3 : p.bg1,
                                tooltip: isFollowed
                                    ? 'Dejar de seguir'
                                    : 'Seguir partido',
                                onTap: _toggleFollow,
                              ),
                            );
                          },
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

  Widget _buildTabContent(
    BuildContext context,
    SoccerMatch match,
    ChannelProvider channelProvider,
    SoccerProvider soccerProvider,
  ) {
    final detail = _detail;
    switch (_tab) {
      case 0:
        return _ResumenTab(
          match: match,
          detail: detail,
          loadingDetail: _loading && detail == null,
          errorDetail: _error,
          onRetry: _loadDetail,
          resolvedChannels: match.isWatchable
              ? soccerProvider.resolveChannelsForMatch(match, channelProvider)
              : const <Channel>[],
        );
      case 1:
        return _LineupsTab(
          match: match,
          homeLineup: detail?.homeLineup,
          awayLineup: detail?.awayLineup,
          loading: _loading && detail == null,
          showAway: _lineupAway,
          onSelectSide: (away) {
            HapticFeedback.selectionClick();
            setState(() => _lineupAway = away);
          },
        );
      case 2:
        return _StatsTab(
          match: match,
          statistics: detail?.statistics ?? const [],
          loading: _loading && detail == null,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _DetailHero extends StatelessWidget {
  const _DetailHero({
    required this.height,
    required this.topInset,
    this.titleOpacity = 1.0,
  });

  final double height;
  final double topInset;
  final double titleOpacity;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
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
                left: 72,
                right: 72,
                top: topInset + 33,
                child: Opacity(
                  opacity: titleOpacity.clamp(0.0, 1.0),
                  child: Text(
                    'Partido',
                    textAlign: TextAlign.center,
                    style: pvFont(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchHeaderCard extends StatelessWidget {
  const _MatchHeaderCard({
    required this.match,
    required this.stageScores,
    required this.onTapHome,
    required this.onTapAway,
  });

  final SoccerMatch match;
  final List<SoccerStageScore> stageScores;
  final VoidCallback onTapHome;
  final VoidCallback onTapAway;

  String _upcomingCountdown() {
    final start = match.startDateTime;
    if (start == null) return 'Por comenzar';
    final ms = start.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return 'Por comenzar';
    final h = ms ~/ 3600000;
    final m = math.max(1, ((ms % 3600000) / 60000).round());
    return h > 0 ? 'Empieza en $h h $m min' : 'Empieza en $m min';
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final isLive = match.isLive;
    final isFin = match.isFinished;
    final isProx = !isLive && !isFin;

    final hScore = match.homeTeamData.score;
    final aScore = match.awayTeamData.score;
    final homeLost = isFin && (match.awayTeamData.winner || aScore > hScore);
    final awayLost = isFin && (match.homeTeamData.winner || hScore > aScore);

    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 22),
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: BorderRadius.circular(kPvBig),
      ),
      child: Column(
        children: [
          // .ml
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if ((match.leagueData.logoUrl ?? '').isNotEmpty) ...[
                  CachedNetworkImage(
                    imageUrl: match.leagueData.logoUrl!,
                    cacheManager: ImageCacheHelper.logoCacheManager,
                    width: 20,
                    height: 20,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
                  const SizedBox(width: 9),
                ],
                Flexible(
                  child: Text(
                    [
                      if (match.leagueData.name.isNotEmpty)
                        match.leagueData.name,
                      if (match.stageRound.isNotEmpty) match.stageRound,
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(fontSize: 13, color: p.ink2),
                  ),
                ),
              ],
            ),
          ),
          // .mg
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _TeamColumn(
                  team: match.homeTeamData,
                  name: homeName,
                  dim: homeLost,
                  onTap: onTapHome,
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96),
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    children: [
                      Text(
                        isProx
                            ? (match.formattedTime.isNotEmpty
                                ? match.formattedTime
                                : '--:--')
                            : '$hScore - $aScore',
                        style: pvFont(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          height: 1,
                          color: p.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: isLive ? kPvLiveBg : p.bg1,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: isLive
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const PvPulseDot(size: 8, color: kPvLiveRed),
                                  const SizedBox(width: 7),
                                  Text(
                                    [
                                      if (match.time.isNotEmpty) match.time,
                                      if (match.matchStatus.label.isNotEmpty)
                                        match.matchStatus.label,
                                    ].join(' · '),
                                    style: pvFont(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: kPvLiveRed,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                isFin
                                    ? 'Finalizado'
                                    : (match.matchStatus.label.isNotEmpty
                                        ? match.matchStatus.label
                                        : 'Programado'),
                                style: pvFont(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isFin ? p.ink2 : p.ink,
                                ),
                              ),
                      ),
                      if (isProx) ...[
                        const SizedBox(height: 8),
                        Text(
                          _upcomingCountdown(),
                          textAlign: TextAlign.center,
                          style: pvFont(fontSize: 13, color: p.ink2),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _TeamColumn(
                  team: match.awayTeamData,
                  name: awayName,
                  dim: awayLost,
                  onTap: onTapAway,
                ),
              ),
            ],
          ),
          // .prog
          if (isLive) ...[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                children: [
                  SizedBox(
                    height: 12,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: p.bg1,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: match.elapsedPercent.clamp(0.05, 1.0),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: kPvLiveRed,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.center,
                          child: Container(
                            width: 2,
                            height: 12,
                            color: p.bg4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("0'", style: pvFont(fontSize: 11, color: p.ink3)),
                      Text("45'", style: pvFont(fontSize: 11, color: p.ink3)),
                      Text("90'", style: pvFont(fontSize: 11, color: p.ink3)),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (stageScores.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: stageScores
                  .map(
                    (s) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: p.bg1,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${s.stage}: ${s.homeScore}-${s.awayScore}',
                        style: pvFont(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.ink2,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _TeamColumn extends StatelessWidget {
  const _TeamColumn({
    required this.team,
    required this.name,
    required this.dim,
    required this.onTap,
  });

  final SoccerTeam team;
  final String name;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPress(
      scale: 0.96,
      onTap: onTap,
      child: Column(
        children: [
          Opacity(
            opacity: dim ? 0.7 : 1,
            child: PvTeamCrest(team: team, fallbackName: name, size: 72),
          ),
          const SizedBox(height: 10),
          Opacity(
            opacity: dim ? 0.55 : 1,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: p.ink,
                    ),
                  ),
                ),
                if (team.redCards > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    width: 9,
                    height: 13,
                    decoration: BoxDecoration(
                      color: kPvLiveRed,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WatchInPivoteBlock extends StatelessWidget {
  const _WatchInPivoteBlock({required this.channels});

  final List<Channel> channels;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PvSectionTitle('Ver en Pivote'),
          for (var i = 0; i < channels.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: PvPress(
                scale: 0.985,
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    pvRoute(PlayerScreen(channel: channels[i]), context: context),
                  );
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 62),
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                  decoration: BoxDecoration(
                    color: p.bg3,
                    borderRadius: pvRadiusFor(i, channels.length),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.acc,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.play_arrow_rounded,
                            size: 22, color: p.on),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          channels[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pvFont(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.bg1,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          'Ver ahora',
                          style: pvFont(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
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
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: PvPress(
                scale: 0.97,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration:
                      calm ? Duration.zero : const Duration(milliseconds: 200),
                  height: compact ? 40 : 44,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == i ? p.acc : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(
                      fontSize: compact ? 13.5 : 14,
                      fontWeight: FontWeight.w600,
                      color: selected == i ? p.on : p.ink3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResumenTab extends StatelessWidget {
  const _ResumenTab({
    required this.match,
    required this.detail,
    required this.loadingDetail,
    required this.errorDetail,
    required this.onRetry,
    required this.resolvedChannels,
  });

  final SoccerMatch match;
  final SoccerMatchDetail? detail;
  final bool loadingDetail;
  final String? errorDetail;
  final VoidCallback onRetry;
  final List<Channel> resolvedChannels;

  List<_TimelineEvent> _collectEvents() {
    final out = <_TimelineEvent>[];
    final detailEvents = detail?.events ?? const <SoccerMatchEvent>[];
    if (detailEvents.isNotEmpty) {
      for (final e in detailEvents) {
        if (e.isSubstitution) continue;
        final kind = e.isGoal
            ? (e.type.contains('pen')
                ? _EvKind.pen
                : (e.type.contains('own') ? _EvKind.own : _EvKind.goal))
            : (e.isRedCard
                ? (e.type == 'second_yellow' ? _EvKind.yred : _EvKind.red)
                : _EvKind.yellow);
        out.add(_TimelineEvent(
          kind: kind,
          isHome: e.isHome,
          minute: e.minute,
          minuteLabel:
              e.minuteDisplay.isNotEmpty ? e.minuteDisplay : "${e.minute}'",
          player: e.playerName,
          sub: e.secondaryPlayerName ?? '',
        ));
      }
      out.sort((a, b) => a.minute.compareTo(b.minute));
      return out;
    }

    for (final g in match.goals) {
      final isHome = g.teamSide == 'home' ||
          (g.teamId.isNotEmpty && g.teamId == match.homeTeamId);
      out.add(_TimelineEvent(
        kind: g.isPenalty
            ? _EvKind.pen
            : (g.isOwnGoal ? _EvKind.own : _EvKind.goal),
        isHome: isHome,
        minute: g.time,
        minuteLabel:
            g.timeToDisplay.isNotEmpty ? g.timeToDisplay : "${g.time}'",
        player: g.playerShortName.isNotEmpty ? g.playerShortName : g.playerName,
        sub: '',
      ));
    }
    for (final c in match.cards) {
      final isHome = c.teamSide == 'home' ||
          (c.teamId.isNotEmpty && c.teamId == match.homeTeamId);
      out.add(_TimelineEvent(
        kind: c.cardType.toLowerCase() == 'second_yellow'
            ? _EvKind.yred
            : (c.isRed ? _EvKind.red : _EvKind.yellow),
        isHome: isHome,
        minute: c.time,
        minuteLabel:
            c.timeToDisplay.isNotEmpty ? c.timeToDisplay : "${c.time}'",
        player: c.playerShortName.isNotEmpty ? c.playerShortName : c.playerName,
        sub: '',
      ));
    }
    out.sort((a, b) => a.minute.compareTo(b.minute));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final events = _collectEvents();
    final start = match.startDateTime;
    String dateStr = '';
    if (start != null) {
      try {
        final raw = DateFormat("EEEE d 'de' MMMM", 'es_AR').format(start);
        dateStr = raw.isEmpty ? '' : raw[0].toUpperCase() + raw.substring(1);
      } catch (_) {}
    }

    final infoRows = <PvKvRow>[
      if (dateStr.isNotEmpty) PvKvRow(label: 'Fecha', value: dateStr),
      if (match.formattedTime.isNotEmpty)
        PvKvRow(label: 'Hora', value: match.formattedTime),
      if (match.leagueData.name.isNotEmpty)
        PvKvRow(label: 'Competición', value: match.leagueData.name),
      if (match.leagueData.country.isNotEmpty)
        PvKvRow(label: 'País', value: match.leagueData.country),
      if (match.venue != null && match.venue!.formatted.isNotEmpty)
        PvKvRow(label: 'Estadio', value: match.venue!.formatted),
      if ((detail?.referee ?? '').isNotEmpty)
        PvKvRow(label: 'Árbitro', value: detail!.referee),
      if ((detail?.attendance ?? '').isNotEmpty)
        PvKvRow(label: 'Asistencia', value: detail!.attendance),
    ];

    final odds = match.odds;
    final hasOdds = odds != null && odds.hasValues;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Eventos (.tl2)
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PvSectionTitle('Eventos'),
              _TimelineCard(match: match, events: events),
            ],
          ),
        ),
        // Información (.kv)
        if (infoRows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PvSectionTitle('Información'),
                PvKvList(rows: infoRows),
              ],
            ),
          ),
        // Cuotas y probabilidad (.od)
        if (hasOdds)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: _OddsBlock(match: match, odds: odds),
          ),
        // Dónde verlo
        if (match.tvChannels.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PvSectionTitle('Dónde verlo'),
                for (var i = 0; i < match.tvChannels.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: _BroadcastRow(
                      channel: match.tvChannels[i],
                      playable: resolvedChannels.where(
                        (c) => c.id == match.tvChannels[i].id,
                      ).firstOrNull,
                      borderRadius: pvRadiusFor(i, match.tvChannels.length),
                    ),
                  ),
              ],
            ),
          ),
        // Cara a cara
        if (detail?.headToHead != null)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: _H2HBlock(match: match, h2h: detail!.headToHead!),
          ),
        // Noticias
        if (detail != null && detail!.news.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 26),
            child: _NewsBlock(news: detail!.news),
          ),
        if (errorDetail != null && detail == null && !loadingDetail)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: PvButton(
              label: 'Reintentar detalle completo',
              tone: PvTone.ghost,
              onTap: onRetry,
            ),
          ),
      ],
    );
  }
}

enum _EvKind { goal, pen, own, yellow, red, yred }

class _TimelineEvent {
  const _TimelineEvent({
    required this.kind,
    required this.isHome,
    required this.minute,
    required this.minuteLabel,
    required this.player,
    required this.sub,
  });

  final _EvKind kind;
  final bool isHome;
  final int minute;
  final String minuteLabel;
  final String player;
  final String sub;

  bool get isGoal =>
      kind == _EvKind.goal || kind == _EvKind.pen || kind == _EvKind.own;

  String get typeLabel => switch (kind) {
        _EvKind.goal => 'Gol',
        _EvKind.pen => 'Penal',
        _EvKind.own => 'En contra',
        _EvKind.yellow => 'Amarilla',
        _EvKind.red => 'Roja',
        _EvKind.yred => '2.ª amarilla',
      };
}

class _TimelineCard extends StatelessWidget {
  const _TimelineCard({required this.match, required this.events});

  final SoccerMatch match;
  final List<_TimelineEvent> events;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final isProx = match.isScheduled;
    final isLive = match.isLive;
    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;

    if (isProx) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: BorderRadius.circular(kPvBig),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
              decoration: BoxDecoration(
                color: p.bg1,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Text(
                'COMIENZA A LAS ${match.formattedTime.isNotEmpty ? match.formattedTime : '--:--'}',
                style: pvFont(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: p.ink2,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Los goles y tarjetas aparecerán acá en tiempo real.',
              textAlign: TextAlign.center,
              style: pvFont(fontSize: 14, height: 1.5, color: p.ink2),
            ),
          ],
        ),
      );
    }

    final currentMin = match.matchStatus.minute;
    final pastHalf = match.isFinished || currentMin > 45;
    var insertedHalf = false;
    final rows = <Widget>[];

    rows.add(const _TimelineMarker(label: 'Inicio'));
    if (events.isEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Container(
          color: p.bg1,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          child: Text(
            'Sin goles ni tarjetas por ahora.',
            textAlign: TextAlign.center,
            style: pvFont(fontSize: 14, color: p.ink2),
          ),
        ),
      ));
    } else {
      for (final e in events) {
        if (pastHalf && !insertedHalf && e.minute > 45) {
          rows.add(const _TimelineMarker(label: 'Descanso'));
          insertedHalf = true;
        }
        rows.add(_TimelineEventRow(event: e));
      }
    }
    if (pastHalf && !insertedHalf) {
      rows.add(const _TimelineMarker(label: 'Descanso'));
    }
    rows.add(_TimelineMarker(
      label: isLive
          ? 'En juego${match.time.isNotEmpty ? ' · ${match.time}' : ''}'
          : 'Final',
      live: isLive,
    ));

    return Column(
      children: [
        // .tlh
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        homeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.ink2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PvTeamCrest(
                      team: match.homeTeamData,
                      fallbackName: homeName,
                      size: 26,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 54),
              Expanded(
                child: Row(
                  children: [
                    PvTeamCrest(
                      team: match.awayTeamData,
                      fallbackName: awayName,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        awayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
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
        // .tl2 con línea vertical central
        Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned.fill(
              top: 14,
              bottom: 14,
              child: Center(
                child: Container(width: 2, color: p.bg4),
              ),
            ),
            Column(children: rows),
          ],
        ),
      ],
    );
  }
}

class _TimelineMarker extends StatelessWidget {
  const _TimelineMarker({required this.label, this.live = false});

  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      decoration: BoxDecoration(
        color: live ? kPvLiveBg : p.bg3,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live) ...[
            const PvPulseDot(size: 7, color: kPvLiveRed),
            const SizedBox(width: 7),
          ],
          Text(
            label.toUpperCase(),
            style: pvFont(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: live ? kPvLiveRed : p.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEventRow extends StatelessWidget {
  const _TimelineEventRow({required this.event});

  final _TimelineEvent event;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final isGoal = event.isGoal;

    final badge = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isGoal ? p.acc : p.bg1,
        shape: BoxShape.circle,
      ),
      child: isGoal
          ? Icon(Icons.sports_soccer_rounded, size: 18, color: p.on)
          : Container(
              width: 12,
              height: 17,
              decoration: BoxDecoration(
                color: event.kind == _EvKind.yellow
                    ? const Color(0xFFFFD400)
                    : kPvLiveRed,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
    );

    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!event.isHome) ...[badge, const SizedBox(width: 9)],
          Flexible(
            child: Column(
              crossAxisAlignment: event.isHome
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  event.player.isNotEmpty ? event.player : event.typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pvFont(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                Text(
                  event.sub.isNotEmpty
                      ? '${event.typeLabel} · ${event.sub}'
                      : event.typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pvFont(fontSize: 12, color: p.ink3),
                ),
              ],
            ),
          ),
          if (event.isHome) ...[const SizedBox(width: 9), badge],
        ],
      ),
    );

    final minCircle = Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isGoal ? p.acc : p.bg1,
        shape: BoxShape.circle,
        border: Border.all(
          color: isGoal ? p.bg1 : p.bg4,
          width: isGoal ? 3 : 2,
        ),
      ),
      child: Text(
        event.minuteLabel,
        style: pvFont(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: isGoal ? p.on : p.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: event.isHome
                ? Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: bubble,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          minCircle,
          Expanded(
            child: !event.isHome
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: bubble,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _OddsBlock extends StatelessWidget {
  const _OddsBlock({required this.match, required this.odds});

  final SoccerMatch match;
  final SoccerOdds odds;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final vals = [odds.home!, odds.draw!, odds.away!];
    final inv = vals.map((v) => v > 0 ? 1 / v : 0.0).toList();
    final sum = inv.reduce((a, b) => a + b);
    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;
    final labels = ['1 · $homeName', 'X · Empate', '2 · $awayName'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PvSectionTitle('Cuotas y probabilidad'),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 16),
                  decoration: BoxDecoration(
                    color: p.bg3,
                    borderRadius: pvHorizontalRadiusFor(i, 3),
                  ),
                  child: Column(
                    children: [
                      Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(fontSize: 12, color: p.ink3),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        vals[i].toStringAsFixed(2),
                        style: pvFont(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${sum > 0 ? (inv[i] / sum * 100).round() : 0}%',
                        style: pvFont(fontSize: 12.5, color: p.ink2),
                      ),
                      const SizedBox(height: 6),
                      FractionallySizedBox(
                        widthFactor: 0.7,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: SizedBox(
                            height: 5,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                    child: ColoredBox(color: p.bg1)),
                                FractionallySizedBox(
                                  widthFactor: sum > 0
                                      ? (inv[i] / sum).clamp(0.0, 1.0)
                                      : 0,
                                  child: ColoredBox(color: p.acc),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
          child: Text(
            'Cuotas de referencia informadas por la fuente de datos. La probabilidad es una estimación derivada de las cuotas.',
            style: pvFont(fontSize: 12, height: 1.45, color: p.ink3),
          ),
        ),
      ],
    );
  }
}

class _BroadcastRow extends StatelessWidget {
  const _BroadcastRow({
    required this.channel,
    required this.borderRadius,
    this.playable,
  });

  final SoccerTVChannel channel;
  final BorderRadius borderRadius;
  final Channel? playable;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final cat = switch (channel.category.toLowerCase()) {
      'tv' => 'TV',
      'streaming' => 'Streaming',
      'ppv' => 'Pago',
      _ => channel.category,
    };

    return PvPress(
      scale: playable != null ? 0.985 : 1.0,
      onTap: playable != null
          ? () {
              HapticFeedback.lightImpact();
              Navigator.push(
                context,
                pvRoute(PlayerScreen(channel: playable!), context: context),
              );
            }
          : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.fromLTRB(12, 8, 20, 8),
        decoration: BoxDecoration(color: p.bg3, borderRadius: borderRadius),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(7),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.bg1, shape: BoxShape.circle),
              child: (channel.logo ?? '').isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: channel.logo!,
                      cacheManager: ImageCacheHelper.logoCacheManager,
                      fit: BoxFit.contain,
                      errorWidget: (_, __, ___) => Text(
                        channel.name.isNotEmpty
                            ? channel.name
                                .substring(0, math.min(2, channel.name.length))
                            : 'TV',
                        style: pvFont(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: p.ink3,
                        ),
                      ),
                    )
                  : Text(
                      channel.name.isNotEmpty
                          ? channel.name
                              .substring(0, math.min(2, channel.name.length))
                          : 'TV',
                      style: pvFont(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.ink3,
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: pvFont(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: p.ink,
                ),
              ),
            ),
            if (cat.isNotEmpty)
              Text(
                cat,
                style: pvFont(fontSize: 12.5, color: p.ink3),
              ),
          ],
        ),
      ),
    );
  }
}

class _H2HBlock extends StatelessWidget {
  const _H2HBlock({required this.match, required this.h2h});

  final SoccerMatch match;
  final SoccerH2H h2h;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PvSectionTitle('Historial reciente'),
        Row(
          children: [
            Expanded(
              child: _MiniBox(
                label: homeName,
                value: '${h2h.homeWins}',
                radius: pvHorizontalRadiusFor(0, 3),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MiniBox(
                label: 'Empates',
                value: '${h2h.draws}',
                radius: pvHorizontalRadiusFor(1, 3),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MiniBox(
                label: awayName,
                value: '${h2h.awayWins}',
                radius: pvHorizontalRadiusFor(2, 3),
              ),
            ),
          ],
        ),
        if (h2h.recentMatches.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (var i = 0; i < math.min(5, h2h.recentMatches.length); i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: p.bg3,
                  borderRadius: pvRadiusFor(
                    i,
                    math.min(5, h2h.recentMatches.length),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${h2h.recentMatches[i].homeName} vs ${h2h.recentMatches[i].awayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pvFont(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: p.ink,
                            ),
                          ),
                          if (h2h.recentMatches[i].leagueName.isNotEmpty)
                            Text(
                              '${h2h.recentMatches[i].leagueName} · ${h2h.recentMatches[i].date}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pvFont(fontSize: 12, color: p.ink3),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${h2h.recentMatches[i].homeScore}-${h2h.recentMatches[i].awayScore}',
                      style: pvFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _MiniBox extends StatelessWidget {
  const _MiniBox({
    required this.label,
    required this.value,
    required this.radius,
  });

  final String label;
  final String value;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(color: p.bg3, borderRadius: radius),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: pvFont(fontSize: 12, color: p.ink3),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: pvFont(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewsBlock extends StatelessWidget {
  const _NewsBlock({required this.news});
  final List<SoccerNewsItem> news;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final count = math.min(4, news.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PvSectionTitle('Noticias'),
        for (var i = 0; i < count; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: PvPress(
              scale: 0.985,
              onTap: news[i].url.isNotEmpty
                  ? () async {
                      final uri = Uri.tryParse(news[i].url);
                      if (uri != null && await canLaunchUrl(uri)) {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      }
                    }
                  : null,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.bg3,
                  borderRadius: pvRadiusFor(i, count),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      news[i].headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: pvFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    if (news[i].description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        news[i].description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(fontSize: 13, color: p.ink2),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LineupsTab extends StatelessWidget {
  const _LineupsTab({
    required this.match,
    required this.homeLineup,
    required this.awayLineup,
    required this.loading,
    required this.showAway,
    required this.onSelectSide,
  });

  final SoccerMatch match;
  final SoccerLineup? homeLineup;
  final SoccerLineup? awayLineup;
  final bool loading;
  final bool showAway;
  final ValueChanged<bool> onSelectSide;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    if (loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    if (homeLineup == null && awayLineup == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: _EmptyTabState(
          icon: Icons.groups_outlined,
          title: 'Alineaciones no disponibles',
          subtitle: match.isScheduled
              ? 'Se publican poco antes del inicio del partido.'
              : 'La fuente todavía no informó las formaciones.',
        ),
      );
    }

    final useAway = showAway && awayLineup != null;
    final active = useAway ? awayLineup! : (homeLineup ?? awayLineup!);
    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cancha vertical .pitch
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: _VerticalPitchCard(
            match: match,
            home: homeLineup,
            away: awayLineup,
          ),
        ),
        if (homeLineup != null && awayLineup != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: _SegmentedTabs(
              labels: [homeName, awayName],
              selected: useAway ? 1 : 0,
              compact: true,
              onChanged: (i) => onSelectSide(i == 1),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 22, 6, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Titulares', style: pvFont(fontSize: 14, color: p.ink2)),
              Text(
                [
                  if (active.formation.isNotEmpty) active.formation,
                  if (active.coach != null && active.coach!.name.isNotEmpty)
                    'DT ${active.coach!.name}',
                ].join(' · '),
                style: pvFont(
                    fontSize: 13.5, fontWeight: FontWeight.w500, color: p.ink2),
              ),
            ],
          ),
        ),
        for (var i = 0; i < active.starters.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: _PlayerRow(
              player: active.starters[i],
              radius: pvRadiusFor(i, active.starters.length),
            ),
          ),
        if (active.bench.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 22, 6, 10),
            child:
                Text('Suplentes', style: pvFont(fontSize: 14, color: p.ink2)),
          ),
          for (var i = 0; i < active.bench.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: _PlayerRow(
                player: active.bench[i],
                radius: pvRadiusFor(i, active.bench.length),
              ),
            ),
        ],
      ],
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, required this.radius});

  final SoccerLineupPlayer player;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 8),
      decoration: BoxDecoration(color: p.bg3, borderRadius: radius),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.bg1, shape: BoxShape.circle),
            child: Text(
              player.jerseyNumber != null ? '${player.jerseyNumber}' : '–',
              style: pvFont(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                ),
                if (player.isCaptain) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration:
                        BoxDecoration(color: p.acc, shape: BoxShape.circle),
                    child: Text(
                      'C',
                      style: pvFont(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: p.on,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (player.position.isNotEmpty)
            Text(
              player.position,
              style: pvFont(fontSize: 12.5, color: p.ink3),
            ),
        ],
      ),
    );
  }
}

class _VerticalPitchCard extends StatelessWidget {
  const _VerticalPitchCard({
    required this.match,
    required this.home,
    required this.away,
  });

  final SoccerMatch match;
  final SoccerLineup? home;
  final SoccerLineup? away;

  List<({double x, double y, SoccerLineupPlayer player})> _layoutPlayers(
    SoccerLineup? lu,
    bool top,
  ) {
    if (lu == null || lu.starters.isEmpty) return const [];
    final starters = lu.starters;
    final parts = lu.formation
        .split('-')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .where((e) => e > 0)
        .toList();
    var rows = <int>[1, ...parts];
    final sum = rows.fold<int>(0, (a, b) => a + b);
    if (sum != starters.length) {
      rows = starters.length == 11 ? [1, 4, 4, 2] : [starters.length];
    }

    final pts = <({double x, double y, SoccerLineupPlayer player})>[];
    var idx = 0;
    for (var r = 0; r < rows.length; r++) {
      final count = rows[r];
      final yf = rows.length > 1 ? r / (rows.length - 1) : 0.0;
      final y = 0.08 + yf * 0.36;
      for (var j = 0; j < count && idx < starters.length; j++, idx++) {
        final x = (j + 1) / (count + 1);
        pts.add((x: x, y: top ? y : 1.0 - y, player: starters[idx]));
      }
    }
    return pts;
  }

  String _surname(String name) {
    final w = name.trim().split(RegExp(r'\s+'));
    return w.isEmpty ? '' : w.last;
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final homePts = _layoutPlayers(home, true);
    final awayPts = _layoutPlayers(away, false);

    final homeBg = match.homeTeamData.primaryColor ?? p.acc;
    final homeFg = match.homeTeamData.textColor ?? p.on;
    final awayBg = match.awayTeamData.primaryColor ?? p.bg4;
    final awayFg = match.awayTeamData.textColor ?? p.ink;

    return AspectRatio(
      aspectRatio: 3 / 4.1,
      child: Container(
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: BorderRadius.circular(kPvBig),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, c) {
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _VerticalPitchPainter(lineColor: p.bg4),
                  ),
                ),
                if (home != null)
                  Positioned(
                    left: 14,
                    top: 14,
                    child: _FormationBadge(
                      text:
                          '${match.homeTeamData.shortName.isNotEmpty ? match.homeTeamData.shortName : match.homeTeam}${home!.formation.isNotEmpty ? ' · ${home!.formation}' : ''}',
                    ),
                  ),
                if (away != null)
                  Positioned(
                    left: 14,
                    bottom: 14,
                    child: _FormationBadge(
                      text:
                          '${match.awayTeamData.shortName.isNotEmpty ? match.awayTeamData.shortName : match.awayTeam}${away!.formation.isNotEmpty ? ' · ${away!.formation}' : ''}',
                    ),
                  ),
                for (final q in homePts)
                  Positioned(
                    left: q.x * c.maxWidth - 32,
                    top: q.y * c.maxHeight - 24,
                    width: 64,
                    child: _PitchDot(
                      number: q.player.jerseyNumber?.toString() ?? '',
                      name: _surname(q.player.name),
                      bg: homeBg,
                      fg: homeFg,
                    ),
                  ),
                for (final q in awayPts)
                  Positioned(
                    left: q.x * c.maxWidth - 32,
                    top: q.y * c.maxHeight - 24,
                    width: 64,
                    child: _PitchDot(
                      number: q.player.jerseyNumber?.toString() ?? '',
                      name: _surname(q.player.name),
                      bg: awayBg,
                      fg: awayFg,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FormationBadge extends StatelessWidget {
  const _FormationBadge({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: p.bg1,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: pvFont(fontSize: 12, fontWeight: FontWeight.w600, color: p.ink2),
      ),
    );
  }
}

class _PitchDot extends StatelessWidget {
  const _PitchDot({
    required this.number,
    required this.name,
    required this.bg,
    required this.fg,
  });

  final String number;
  final String name;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 2,
            ),
          ),
          child: Text(
            number,
            style: pvFont(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: pvFont(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
      ],
    );
  }
}

class _VerticalPitchPainter extends CustomPainter {
  const _VerticalPitchPainter({required this.lineColor});
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..isAntiAlias = true;
    final w = size.width;
    final h = size.height;
    final padX = w * 0.03;
    final padY = h * 0.025;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(padX, padY, w - padX * 2, h - padY * 2),
        const Radius.circular(18),
      ),
      paint,
    );
    canvas.drawLine(Offset(padX, h / 2), Offset(w - padX, h / 2), paint);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.12, paint);
    canvas.drawRect(
      Rect.fromLTWH(w * 0.28, padY, w * 0.44, h * 0.14),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.39, padY, w * 0.22, h * 0.06),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.28, h - padY - h * 0.14, w * 0.44, h * 0.14),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.39, h - padY - h * 0.06, w * 0.22, h * 0.06),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _VerticalPitchPainter old) =>
      old.lineColor != lineColor;
}

class _StatsTab extends StatelessWidget {
  const _StatsTab({
    required this.match,
    required this.statistics,
    required this.loading,
  });

  final SoccerMatch match;
  final List<SoccerStat> statistics;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    if (loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    if (statistics.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: _EmptyTabState(
          icon: Icons.bar_chart_rounded,
          title: 'Estadísticas no disponibles',
          subtitle: match.isScheduled
              ? 'Aparecerán cuando comience el partido.'
              : 'La fuente todavía no informó estadísticas de este partido.',
        ),
      );
    }

    final homeName = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : match.homeTeam;
    final awayName = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : match.awayTeam;
    final calm = pvReduceMotion(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    PvTeamCrest(
                      team: match.homeTeamData,
                      fallbackName: homeName,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        homeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.ink2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        awayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.ink2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PvTeamCrest(
                      team: match.awayTeamData,
                      fallbackName: awayName,
                      size: 26,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < statistics.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: _StatCard(
              stat: statistics[i],
              radius: pvRadiusFor(i, statistics.length),
              calm: calm,
            ),
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.stat,
    required this.radius,
    required this.calm,
  });

  final SoccerStat stat;
  final BorderRadius radius;
  final bool calm;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final hWin = stat.homeNumeric > stat.awayNumeric;
    final aWin = stat.awayNumeric > stat.homeNumeric;
    final sum = stat.homeNumeric + stat.awayNumeric;
    final hFrac = sum > 0
        ? (stat.homeNumeric / sum).clamp(0.0, 1.0)
        : (stat.homePct / 100.0).clamp(0.0, 1.0);
    final aFrac = sum > 0
        ? (stat.awayNumeric / sum).clamp(0.0, 1.0)
        : (stat.awayPct / 100.0).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(color: p.bg3, borderRadius: radius),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  stat.homeValue,
                  style: pvFont(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: hWin ? p.ink : p.ink2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                stat.label,
                style: pvFont(fontSize: 13, color: p.ink3),
              ),
              Expanded(
                child: Text(
                  stat.awayValue,
                  textAlign: TextAlign.right,
                  style: pvFont(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: aWin ? p.ink : p.ink2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: p.bg1,
                    alignment: Alignment.centerRight,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: hFrac),
                      duration: calm
                          ? Duration.zero
                          : const Duration(milliseconds: 800),
                      curve: kPvRise,
                      builder: (context, v, _) => FractionallySizedBox(
                        widthFactor: v,
                        heightFactor: 1,
                        child: ColoredBox(color: hWin ? p.acc : p.bg4),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: p.bg1,
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: aFrac),
                      duration: calm
                          ? Duration.zero
                          : const Duration(milliseconds: 800),
                      curve: kPvRise,
                      builder: (context, v, _) => FractionallySizedBox(
                        widthFactor: v,
                        heightFactor: 1,
                        child: ColoredBox(color: aWin ? p.acc : p.bg4),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyTabState extends StatelessWidget {
  const _EmptyTabState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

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
            style: pvFont(fontSize: 15, height: 1.5, color: p.ink2),
          ),
        ),
      ],
    );
  }
}
