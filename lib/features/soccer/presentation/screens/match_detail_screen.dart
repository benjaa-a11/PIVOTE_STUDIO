import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/widgets/soccer_pitch_painter.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class MatchDetailScreen extends StatefulWidget {
  final SoccerMatch match;

  const MatchDetailScreen({
    super.key,
    required this.match,
  });

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  final SoccerService _service = SoccerService();
  SoccerMatchDetail? _detail;
  bool _loading = true;
  String? _error;
  int _selectedTab = 0; // 0: Resumen, 1: Estadísticas, 2: Alineaciones, 3: Historial
  Timer? _refreshTimer;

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
    } catch (e) {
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
    final nowFollowed = await FollowedMatchesService.toggle(_match.id);
    if (!mounted) return;
    if (nowFollowed) {
      AppNotifications.showSuccess(
        context,
        'Siguiendo ${_match.homeTeam} vs ${_match.awayTeam}',
        title: 'SIGUIENDO',
      );
    } else {
      AppNotifications.showInfo(
        context,
        'Partido quitado de Siguiendo',
      );
    }
  }

  Color _effectiveTeamColor(BuildContext context, Color? color, bool isHome) {
    if (color == null ||
        color.computeLuminance() < 0.05 ||
        color.computeLuminance() > 0.92) {
      return isHome ? AppTheme.accent(context) : AppTheme.textSecondary(context);
    }
    return color;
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
                ProfileGroupCard(
                  children: [
                    if (prefTeam.id.isNotEmpty)
                      ProfileGroupRow(
                        leading: ProfileSettingIconBox(
                          icon: isMain
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          highlight: true,
                        ),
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
                          AppNotifications.showSuccess(
                            context,
                            isMain
                                ? 'Quitado como equipo favorito'
                                : '${team.name} es ahora tu equipo favorito',
                            title: 'PREFERENCIA GUARDADA',
                          );
                        },
                      ),
                    if (prefTeam.id.isNotEmpty && !isMain)
                      ProfileGroupRow(
                        leading: ProfileSettingIconBox(
                          icon: isFollowed
                              ? Icons.notifications_off_outlined
                              : Icons.notifications_active_outlined,
                        ),
                        title: isFollowed
                            ? 'Dejar de seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}'
                            : 'Seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}',
                        subtitle: isFollowed
                            ? 'Ya no recibirás avisos de sus partidos'
                            : 'Recibir avisos reales cuando esté por jugar',
                        onTap: () async {
                          Navigator.pop(ctx);
                          if (isFollowed) {
                            await prefsProvider.removeTeam(prefTeam.id);
                          } else {
                            await prefsProvider
                                .setTeams([...prefs.teams, prefTeam]);
                          }
                          if (!context.mounted) return;
                          AppNotifications.showSuccess(
                            context,
                            isFollowed
                                ? 'Dejaste de seguir a ${team.name}'
                                : 'Ahora seguís a ${team.name} y recibirás avisos',
                            title: isFollowed ? 'ACTUALIZADO' : 'SIGUIENDO',
                          );
                        },
                      ),
                    ProfileGroupRow(
                      leading: const ProfileSettingIconBox(
                        icon: Icons.tune_rounded,
                      ),
                      title: 'Administrar todas mis preferencias',
                      subtitle: 'Equipos, país, ligas y anticipación de avisos',
                      showChevron: true,
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          AppAnimations.createRoute(
                            const SoccerPreferencesScreen(),
                          ),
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
    final match = _match;
    final channelProvider = context.watch<ChannelProvider>();
    final soccerProvider = context.watch<SoccerProvider>();
    final soccerPrefs = context.watch<SoccerPreferencesProvider>().prefs;
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final accent = AppTheme.accent(context);

    final resolvedChannels = match.isWatchable
        ? soccerProvider.resolveChannelsForMatch(match, channelProvider)
        : const <Channel>[];

    final homeColor =
        _effectiveTeamColor(context, match.homeTeamData.primaryColor, true);
    final awayColor =
        _effectiveTeamColor(context, match.awayTeamData.primaryColor, false);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        accentColor: match.isLive ? AppTheme.danger(context) : accent,
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: RefreshIndicator(
                color: accent,
                backgroundColor: AppTheme.surface1(context),
                onRefresh: () async {
                  unawaited(HapticFeedback.lightImpact());
                  await _loadDetail(silent: true);
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  slivers: [
                    // Top bar unificada con seguimiento de partido
                    SliverToBoxAdapter(
                      child: Padding(
                        padding:
                            hPad.add(const EdgeInsets.only(top: 8, bottom: 8)),
                        child: Row(
                          children: [
                            PivoteIconButton(
                              icon: Icons.arrow_back_ios_new_rounded,
                              iconSize: 17,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    match.leagueData.name.isNotEmpty
                                        ? match.leagueData.name
                                        : 'Fútbol',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFont.primary(
                                      color: AppTheme.textPrimary(context),
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  if (match.stageRound.isNotEmpty ||
                                      match.leagueData.country.isNotEmpty)
                                    Text(
                                      [
                                        if (match.leagueData.country.isNotEmpty)
                                          match.leagueData.country,
                                        if (match.stageRound.isNotEmpty)
                                          match.stageRound,
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.primary(
                                        color: AppTheme.textTertiary(context),
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ValueListenableBuilder<Set<String>>(
                              valueListenable:
                                  FollowedMatchesService.followedIds,
                              builder: (context, followed, _) {
                                final isFollowed = followed.contains(match.id);
                                return PivoteIconButton(
                                  icon: isFollowed
                                      ? Icons.star_rounded
                                      : Icons.star_border_rounded,
                                  size: 38,
                                  iconSize: 19,
                                  active: isFollowed,
                                  tooltip: isFollowed
                                      ? 'Dejar de seguir'
                                      : 'Seguir partido',
                                  onTap: _toggleFollow,
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                            PivoteIconButton(
                              icon: Icons.refresh_rounded,
                              size: 38,
                              iconSize: 18,
                              tooltip: 'Actualizar partido',
                              onTap: () {
                                unawaited(HapticFeedback.lightImpact());
                                unawaited(_loadDetail(silent: true));
                              },
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Scoreboard Hero con goleadores y progreso en vivo
                    SliverToBoxAdapter(
                      child: Padding(
                        padding:
                            hPad.add(const EdgeInsets.only(top: 6, bottom: 14)),
                        child: _ScoreboardCard(
                          match: match,
                          homeColor: homeColor,
                          awayColor: awayColor,
                          stageScores: _detail?.stageScores ?? const [],
                          soccerPrefs: soccerPrefs,
                          onTapHomeTeam: () => _showTeamPreferenceSheet(
                            context,
                            match.homeTeamData,
                            match.leagueData.name,
                          ),
                          onTapAwayTeam: () => _showTeamPreferenceSheet(
                            context,
                            match.awayTeamData,
                            match.leagueData.name,
                          ),
                        ),
                      ),
                    ),

                    // Canales para ver en Pivote
                    if (resolvedChannels.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: hPad.add(const EdgeInsets.only(bottom: 14)),
                          child: _WatchChannelsSection(
                            channels: resolvedChannels,
                          ),
                        ),
                      ),

                    // Metadatos del encuentro
                    if (match.tvChannels.isNotEmpty ||
                        (_detail?.gameInfo.isNotEmpty ?? false) ||
                        match.venue != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: hPad.add(const EdgeInsets.only(bottom: 14)),
                          child: _MatchMetadataCard(
                            match: match,
                            gameInfo: _detail?.gameInfo ?? const [],
                            attendance: _detail?.attendance ?? '',
                            referee: _detail?.referee ?? '',
                          ),
                        ),
                      ),

                    // Pestañas modernas con PivoteFilterPill
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 14),
                        child: _DetailTabs(
                          selectedIndex: _selectedTab,
                          onSelect: (i) {
                            unawaited(HapticFeedback.selectionClick());
                            setState(() => _selectedTab = i);
                          },
                        ),
                      ),
                    ),

                    // Cuerpo de la pestaña con Skeleton + Shimmer
                    if (_loading && _detail == null)
                      SliverPadding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 40)),
                        sliver: const SliverToBoxAdapter(
                          child: PivoteMatchDetailSkeleton(),
                        ),
                      )
                    else if (_error != null && _detail == null)
                      SliverPadding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 40)),
                        sliver: SliverToBoxAdapter(
                          child: AppStateView.error(
                            icon: Icons.wifi_off_rounded,
                            title: 'Detalle no disponible',
                            subtitle: _error!,
                            actionLabel: 'Reintentar',
                            onAction: _loadDetail,
                            compact: true,
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 44)),
                        sliver: SliverToBoxAdapter(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 230),
                            switchInCurve: AppAnimations.appleSpringEase,
                            switchOutCurve: Curves.easeInCubic,
                            child: KeyedSubtree(
                              key: ValueKey<int>(_selectedTab),
                              child: _buildTabContent(match),
                            ),
                          ),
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
  }

  Widget _buildTabContent(SoccerMatch match) {
    final detail = _detail;
    switch (_selectedTab) {
      case 0:
        return _SummaryTab(
          match: match,
          events: detail?.events ?? const [],
          recentForm: detail?.recentForm,
        );
      case 1:
        return _StatsTab(
          match: match,
          statistics: detail?.statistics ?? const [],
        );
      case 2:
        return _LineupsTab(
          match: match,
          homeLineup: detail?.homeLineup,
          awayLineup: detail?.awayLineup,
        );
      case 3:
        return _HistoryTab(
          match: match,
          headToHead: detail?.headToHead,
          news: detail?.news ?? const [],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _ScoreboardCard extends StatelessWidget {
  final SoccerMatch match;
  final Color homeColor;
  final Color awayColor;
  final List<SoccerStageScore> stageScores;
  final SoccerPreferences soccerPrefs;
  final VoidCallback? onTapHomeTeam;
  final VoidCallback? onTapAwayTeam;

  const _ScoreboardCard({
    required this.match,
    required this.homeColor,
    required this.awayColor,
    required this.stageScores,
    required this.soccerPrefs,
    this.onTapHomeTeam,
    this.onTapAwayTeam,
  });

  String? _teamBadge(SoccerTeam team, String fallbackName) {
    if (team.id.isNotEmpty) {
      if (soccerPrefs.mainTeam?.id == team.id) return 'MI EQUIPO';
      if (soccerPrefs.teamIds.contains(team.id)) return 'SEGUIDO';
    }
    final name = team.name.isNotEmpty ? team.name : fallbackName;
    if (soccerPrefs.hasNationalTarget &&
        name.isNotEmpty &&
        soccerPrefs.country!.normalizedNames
            .contains(normalizeSoccerText(name))) {
      return 'MI PAÍS';
    }
    return null;
  }

  String? _upcomingCountdown() {
    if (!match.isScheduled) return null;
    final start = match.startDateTime;
    if (start == null) return null;
    final diff = start.difference(DateTime.now());
    if (diff.isNegative || diff.inHours > 24) return null;
    if (diff.inMinutes < 1) return 'Comienza en instantes';
    if (diff.inMinutes < 60) return 'Comienza en ${diff.inMinutes} min';
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    return m > 0 ? 'Comienza en ${h}h ${m}m' : 'Comienza en ${h}h';
  }

  @override
  Widget build(BuildContext context) {
    final hasScore = !match.isScheduled;
    final statusText = match.isFinished
        ? (match.matchStatus.shortLabel.isNotEmpty
            ? match.matchStatus.shortLabel.toUpperCase()
            : 'FINAL')
        : match.isLive
            ? (match.time.isNotEmpty
                ? 'EN VIVO · ${match.time}'
                : (match.matchStatus.shortLabel.isNotEmpty
                    ? 'EN VIVO · ${match.matchStatus.shortLabel}'
                    : 'EN VIVO'))
            : (match.timeLocalAr.isNotEmpty
                ? '${match.dayLabel} · ${match.timeLocalAr}'
                : match.formattedTime);

    final statusColor = match.isLive
        ? AppTheme.danger(context)
        : match.isFinished
            ? AppTheme.textTertiary(context)
            : AppTheme.accent(context);

    final countdown = _upcomingCountdown();

    return PivoteDiffusedCard(
      borderRadius: AppRadius.hero,
      glowColor: homeColor,
      secondaryGlowColor: awayColor,
      glowAlignment: const Alignment(-0.88, -0.05),
      secondaryGlowAlignment: const Alignment(0.88, -0.05),
      glowOpacity: 1.5,
      highlighted: match.isLive,
      borderColor: match.isLive
          ? AppTheme.danger(context).withValues(alpha: 0.45)
          : null,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        children: [
          // Pill de estado
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.34),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (match.isLive) ...[
                  Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  statusText,
                  style: AppFont.mono(
                    color: statusColor,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),

          if (countdown != null) ...[
            const SizedBox(height: 6),
            Text(
              countdown,
              style: AppFont.mono(
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
                color: AppTheme.accent(context),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Equipos y marcador
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _TeamColumn(
                  name: match.homeTeamData.name.isNotEmpty
                      ? match.homeTeamData.name
                      : match.homeTeam,
                  logoUrl: match.homeTeamData.logoUrl ?? '',
                  redCards: match.homeTeamData.redCards,
                  preferenceBadge:
                      _teamBadge(match.homeTeamData, match.homeTeam),
                  onTap: onTapHomeTeam,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: hasScore
                    ? Column(
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${match.homeTeamData.score}',
                                style: AppFont.score(
                                  color: match.isLive
                                      ? AppTheme.accent(context)
                                      : AppTheme.textPrimary(context),
                                  fontSize: 44,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Container(
                                  width: 10,
                                  height: 3.5,
                                  decoration: BoxDecoration(
                                    color: AppTheme.textTertiary(context)
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Text(
                                '${match.awayTeamData.score}',
                                style: AppFont.score(
                                  color: match.isLive
                                      ? AppTheme.accent(context)
                                      : AppTheme.textPrimary(context),
                                  fontSize: 44,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                              ),
                            ],
                          ),
                          if (match.matchStatus.state.toUpperCase() == 'PEN')
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                'POR PENALES',
                                style: AppFont.mono(
                                  color: AppTheme.accent(context),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      )
                    : Text(
                        'VS',
                        style: AppFont.score(
                          color: AppTheme.textTertiary(context),
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
              ),
              Expanded(
                child: _TeamColumn(
                  name: match.awayTeamData.name.isNotEmpty
                      ? match.awayTeamData.name
                      : match.awayTeam,
                  logoUrl: match.awayTeamData.logoUrl ?? '',
                  redCards: match.awayTeamData.redCards,
                  preferenceBadge:
                      _teamBadge(match.awayTeamData, match.awayTeam),
                  onTap: onTapAwayTeam,
                ),
              ),
            ],
          ),

          // Barra de tiempo transcurrido en vivo (0' · 45' · 90')
          if (match.isLive) ...[
            const SizedBox(height: 15),
            Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: match.elapsedPercent.clamp(0.05, 1.0),
                    minHeight: 4.5,
                    backgroundColor: AppTheme.surface2(context),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.danger(context),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "0'",
                      style: AppFont.mono(
                        fontSize: 9.5,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                    Text(
                      "45'",
                      style: AppFont.mono(
                        fontSize: 9.5,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                    Text(
                      "90'",
                      style: AppFont.mono(
                        fontSize: 9.5,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],

          if (stageScores.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.surface2(context),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppTheme.border(context)),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: stageScores
                    .map(
                      (s) => Text(
                        '${s.stage}: ${s.homeScore}-${s.awayScore}',
                        style: AppFont.mono(
                          color: AppTheme.textSecondary(context),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],

          // Goleadores integrados EXCLUSIVAMENTE dentro del detalle del partido
          if (match.goals.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, thickness: 1, color: AppTheme.border(context)),
            const SizedBox(height: 11),
            _ScoreboardGoalsStrip(match: match),
          ],

          if (match.note.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              match.note.trim(),
              textAlign: TextAlign.center,
              style: AppFont.primary(
                color: AppTheme.textSecondary(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ScoreboardGoalsStrip extends StatelessWidget {
  final SoccerMatch match;

  const _ScoreboardGoalsStrip({required this.match});

  String _goalLabel(SoccerGoal g) {
    final name =
        g.playerShortName.isNotEmpty ? g.playerShortName : g.playerName;
    final tag = g.isPenalty
        ? ' (P)'
        : g.isOwnGoal
            ? ' (EC)'
            : '';
    return '${g.timeToDisplay} $name$tag';
  }

  @override
  Widget build(BuildContext context) {
    final homeGoals = match.goals
        .where((g) =>
            g.teamSide == 'home' ||
            (g.teamId.isNotEmpty && g.teamId == match.homeTeamId))
        .toList();
    final awayGoals = match.goals
        .where((g) =>
            g.teamSide == 'away' ||
            (g.teamId.isNotEmpty && g.teamId == match.awayTeamId))
        .toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: homeGoals
                .map(
                  (g) => Padding(
                    padding: const EdgeInsets.only(bottom: 3.5),
                    child: Text(
                      _goalLabel(g),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Icon(
            Icons.sports_soccer_rounded,
            size: 14,
            color: AppTheme.accent(context),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: awayGoals
                .map(
                  (g) => Padding(
                    padding: const EdgeInsets.only(bottom: 3.5),
                    child: Text(
                      _goalLabel(g),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _TeamColumn extends StatelessWidget {
  final String name;
  final String logoUrl;
  final int redCards;
  final String? preferenceBadge;
  final VoidCallback? onTap;

  const _TeamColumn({
    required this.name,
    required this.logoUrl,
    this.redCards = 0,
    this.preferenceBadge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final isFav = preferenceBadge != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 58,
                height: 58,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.surface2(context).withValues(alpha: 0.72),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isFav
                        ? accent.withValues(alpha: 0.6)
                        : AppTheme.border(context),
                    width: isFav ? 1.5 : 1.0,
                  ),
                ),
                child: logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: logoUrl,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) => Icon(
                          Icons.shield_outlined,
                          color: AppTheme.textTertiary(context),
                          size: 26,
                        ),
                      )
                    : Icon(
                        Icons.shield_outlined,
                        color: AppTheme.textTertiary(context),
                        size: 26,
                      ),
              ),
              if (redCards > 0)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.danger(context),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: AppTheme.surface1(context),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      '$redCards',
                      style: AppFont.mono(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              color: AppTheme.textPrimary(context),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
              height: 1.2,
            ),
          ),
          if (preferenceBadge != null) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.accentDim(context),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: accent.withValues(alpha: 0.36)),
              ),
              child: Text(
                preferenceBadge!,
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
    );
  }
}

class _WatchChannelsSection extends StatelessWidget {
  final List<Channel> channels;

  const _WatchChannelsSection({required this.channels});

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return PivoteDiffusedCard(
      borderRadius: AppRadius.card,
      glowColor: accent,
      glowAlignment: const Alignment(-0.85, -0.7),
      glowOpacity: 1.25,
      highlighted: true,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.play_circle_fill_rounded, color: accent, size: 19),
              const SizedBox(width: 8),
              Text(
                'Ver en Pivote',
                style: AppFont.primary(
                  color: AppTheme.textPrimary(context),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: channels.map((ch) {
              return ApplePressable(
                scaleDownFactor: 0.95,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                onTap: () {
                  unawaited(HapticFeedback.lightImpact());
                  Navigator.of(context).push(
                    AppAnimations.createRoute(PlayerScreen(channel: ch)),
                  );
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_arrow_rounded, color: onAccent, size: 18),
                      const SizedBox(width: 5),
                      Text(
                        ch.name,
                        style: AppFont.primary(
                          color: onAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _MatchMetadataCard extends StatelessWidget {
  final SoccerMatch match;
  final List<SoccerGameInfoItem> gameInfo;
  final String attendance;
  final String referee;

  const _MatchMetadataCard({
    required this.match,
    required this.gameInfo,
    required this.attendance,
    required this.referee,
  });

  @override
  Widget build(BuildContext context) {
    final infoItems = <SoccerGameInfoItem>[...gameInfo];
    if (infoItems.isEmpty &&
        match.venue != null &&
        match.venue!.name.isNotEmpty) {
      infoItems.add(
        SoccerGameInfoItem(label: 'Estadio', value: match.venue!.formatted),
      );
    }
    if (referee.isNotEmpty &&
        !infoItems.any((e) => e.label.toLowerCase().contains('árbitro'))) {
      infoItems.add(SoccerGameInfoItem(label: 'Árbitro', value: referee));
    }
    if (attendance.isNotEmpty) {
      infoItems.add(SoccerGameInfoItem(label: 'Asistencia', value: attendance));
    }

    return PivoteDiffusedCard(
      borderRadius: AppRadius.card,
      glowOpacity: 0.5,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (infoItems.isNotEmpty)
            Wrap(
              spacing: 18,
              runSpacing: 10,
              children: infoItems.map((item) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.label.toUpperCase(),
                      style: AppFont.mono(
                        color: AppTheme.textTertiary(context),
                        fontSize: 9.8,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.value,
                      style: AppFont.primary(
                        color: AppTheme.textPrimary(context),
                        fontSize: 13.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          if (match.tvChannels.isNotEmpty) ...[
            if (infoItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              Divider(height: 1, thickness: 1, color: AppTheme.border(context)),
              const SizedBox(height: 12),
            ],
            Text(
              'TRANSMISIÓN OFICIAL',
              style: AppFont.mono(
                color: AppTheme.textTertiary(context),
                fontSize: 9.8,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: match.tvChannels
                  .map(
                    (tv) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surface2(context),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: AppTheme.border(context)),
                      ),
                      child: Text(
                        tv.name,
                        style: AppFont.primary(
                          color: AppTheme.textSecondary(context),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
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

class _DetailTabs extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _DetailTabs({required this.selectedIndex, required this.onSelect});

  static const _tabs = ['Resumen', 'Estadísticas', 'Alineaciones', 'Historial'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: AppResponsive.screenHorizontalPadding(context),
        itemCount: _tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) => PivoteFilterPill(
          label: _tabs[i],
          selected: i == selectedIndex,
          onTap: () => onSelect(i),
        ),
      ),
    );
  }
}

enum _EventFilter { all, goals, cards, subs }

class _SummaryTab extends StatefulWidget {
  final SoccerMatch match;
  final List<SoccerMatchEvent> events;
  final SoccerRecentForm? recentForm;

  const _SummaryTab({
    required this.match,
    required this.events,
    required this.recentForm,
  });

  @override
  State<_SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<_SummaryTab> {
  _EventFilter _eventFilter = _EventFilter.all;

  List<SoccerMatchEvent> get _allEffectiveEvents {
    if (widget.events.isNotEmpty) return widget.events;
    return widget.match.goals
        .map(
          (g) => SoccerMatchEvent(
            type: 'goal',
            teamSide: g.teamSide,
            minute: g.time,
            minuteDisplay: g.timeToDisplay,
            playerName:
                g.playerName.isNotEmpty ? g.playerName : g.playerShortName,
          ),
        )
        .toList();
  }

  List<SoccerMatchEvent> _filteredEvents(List<SoccerMatchEvent> source) {
    switch (_eventFilter) {
      case _EventFilter.all:
        return source;
      case _EventFilter.goals:
        return source.where((e) => e.isGoal).toList();
      case _EventFilter.cards:
        return source.where((e) => e.isYellowCard || e.isRedCard).toList();
      case _EventFilter.subs:
        return source.where((e) => e.isSubstitution).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _allEffectiveEvents;
    final goalsCount = source.where((e) => e.isGoal).length;
    final cardsCount = source.where((e) => e.isYellowCard || e.isRedCard).length;
    final subsCount = source.where((e) => e.isSubstitution).length;
    final filtered = _filteredEvents(source);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (source.isNotEmpty)
          _SectionCard(
            title: 'Línea de tiempo',
            trailing: Text(
              '${source.length} eventos',
              style: AppFont.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textTertiary(context),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (goalsCount > 0 || cardsCount > 0 || subsCount > 0) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: Row(
                      children: [
                        _MiniFilterChip(
                          label: 'Todo',
                          count: source.length,
                          selected: _eventFilter == _EventFilter.all,
                          onTap: () =>
                              setState(() => _eventFilter = _EventFilter.all),
                        ),
                        if (goalsCount > 0) ...[
                          const SizedBox(width: 6),
                          _MiniFilterChip(
                            label: 'Goles',
                            count: goalsCount,
                            selected: _eventFilter == _EventFilter.goals,
                            onTap: () => setState(
                              () => _eventFilter = _EventFilter.goals,
                            ),
                          ),
                        ],
                        if (cardsCount > 0) ...[
                          const SizedBox(width: 6),
                          _MiniFilterChip(
                            label: 'Tarjetas',
                            count: cardsCount,
                            selected: _eventFilter == _EventFilter.cards,
                            onTap: () => setState(
                              () => _eventFilter = _EventFilter.cards,
                            ),
                          ),
                        ],
                        if (subsCount > 0) ...[
                          const SizedBox(width: 6),
                          _MiniFilterChip(
                            label: 'Cambios',
                            count: subsCount,
                            selected: _eventFilter == _EventFilter.subs,
                            onTap: () => setState(
                              () => _eventFilter = _EventFilter.subs,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // Encabezado Local / Visita de la línea de tiempo
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.match.homeTeamData.shortName.isNotEmpty
                            ? widget.match.homeTeamData.shortName.toUpperCase()
                            : 'LOCAL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.mono(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accent(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 52),
                    Expanded(
                      child: Text(
                        widget.match.awayTeamData.shortName.isNotEmpty
                            ? widget.match.awayTeamData.shortName.toUpperCase()
                            : 'VISITA',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.mono(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Divider(height: 1, color: AppTheme.border(context)),
                const SizedBox(height: 4),
                ...filtered.map((ev) => _BroadcastEventRow(event: ev)),
              ],
            ),
          )
        else
          const AppStateView.empty(
            icon: Icons.sports_soccer_rounded,
            title: 'Sin incidencias registradas',
            subtitle:
                'Los goles, tarjetas y sustituciones aparecerán aquí en cuanto comiencen.',
            compact: true,
          ),

        // Forma reciente interactiva (con detalle de los últimos 5 partidos)
        if (widget.recentForm != null &&
            (widget.recentForm!.home.isNotEmpty ||
                widget.recentForm!.away.isNotEmpty)) ...[
          const SizedBox(height: 14),
          _InteractiveRecentFormCard(
            match: widget.match,
            recentForm: widget.recentForm!,
          ),
        ],

        // Probabilidades implícitas + cuotas
        if (widget.match.odds != null && widget.match.odds!.hasValues) ...[
          const SizedBox(height: 14),
          _OddsProbabilityCard(match: widget.match, odds: widget.match.odds!),
        ],
      ],
    );
  }
}

class _MiniFilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _MiniFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    return GestureDetector(
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        onTap();
      },
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? accent : AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? accent : AppTheme.border(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppFont.primary(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? onAccent : AppTheme.textSecondary(context),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: AppFont.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: selected
                    ? onAccent.withValues(alpha: 0.85)
                    : AppTheme.textTertiary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BroadcastEventRow extends StatelessWidget {
  final SoccerMatchEvent event;

  const _BroadcastEventRow({required this.event});

  @override
  Widget build(BuildContext context) {
    IconData icon = Icons.circle_outlined;
    Color iconColor = AppTheme.textTertiary(context);

    if (event.isGoal) {
      icon = Icons.sports_soccer_rounded;
      iconColor = AppTheme.accent(context);
    } else if (event.isYellowCard) {
      icon = Icons.style_rounded;
      iconColor = AppTheme.warning(context);
    } else if (event.isRedCard) {
      icon = Icons.style_rounded;
      iconColor = AppTheme.danger(context);
    } else if (event.isSubstitution) {
      icon = Icons.swap_horiz_rounded;
      iconColor = AppTheme.textSecondary(context);
    }

    final isHome = event.isHome;
    final secondaryText = event.secondaryPlayerName != null &&
            event.secondaryPlayerName!.isNotEmpty
        ? (event.isSubstitution
            ? 'Sale: ${event.secondaryPlayerName}'
            : 'Asist: ${event.secondaryPlayerName}')
        : null;

    Widget buildSideContent({required bool alignRight}) {
      return Column(
        crossAxisAlignment:
            alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment:
                alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (!alignRight) ...[
                Icon(icon, color: iconColor, size: 15),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  event.playerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: alignRight ? TextAlign.end : TextAlign.start,
                  style: AppFont.primary(
                    color: AppTheme.textPrimary(context),
                    fontSize: 13,
                    fontWeight:
                        event.isGoal ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
              ),
              if (alignRight) ...[
                const SizedBox(width: 6),
                Icon(icon, color: iconColor, size: 15),
              ],
            ],
          ),
          if (secondaryText != null)
            Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Text(
                secondaryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: alignRight ? TextAlign.end : TextAlign.start,
                style: AppFont.primary(
                  color: AppTheme.textTertiary(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: isHome
                ? buildSideContent(alignRight: false)
                : const SizedBox.shrink(),
          ),
          Container(
            width: 44,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: event.isGoal
                  ? AppTheme.accentDim(context)
                  : AppTheme.surface2(context),
              borderRadius: BorderRadius.circular(AppRadius.xs),
              border: Border.all(
                color: event.isGoal
                    ? AppTheme.accent(context).withValues(alpha: 0.35)
                    : AppTheme.border(context),
              ),
            ),
            child: Text(
              event.minuteDisplay.isNotEmpty ? event.minuteDisplay : '-',
              style: AppFont.mono(
                color: event.isGoal
                    ? AppTheme.accent(context)
                    : AppTheme.textSecondary(context),
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: !isHome
                ? buildSideContent(alignRight: true)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _InteractiveRecentFormCard extends StatefulWidget {
  final SoccerMatch match;
  final SoccerRecentForm recentForm;

  const _InteractiveRecentFormCard({
    required this.match,
    required this.recentForm,
  });

  @override
  State<_InteractiveRecentFormCard> createState() =>
      _InteractiveRecentFormCardState();
}

class _InteractiveRecentFormCardState
    extends State<_InteractiveRecentFormCard> {
  int? _expandedTeam; // 0 = home, 1 = away

  @override
  Widget build(BuildContext context) {
    final rf = widget.recentForm;
    final hasHomeMatches = rf.homeMatches.isNotEmpty;
    final hasAwayMatches = rf.awayMatches.isNotEmpty;

    return _SectionCard(
      title: 'Forma reciente',
      trailing: (hasHomeMatches || hasAwayMatches)
          ? Text(
              'Tocá para detallar',
              style: AppFont.primary(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary(context),
              ),
            )
          : null,
      child: Column(
        children: [
          if (rf.home.isNotEmpty)
            _FormTeamBlock(
              teamName: widget.match.homeTeam,
              results: rf.home,
              matches: rf.homeMatches,
              expanded: _expandedTeam == 0,
              onToggle: hasHomeMatches
                  ? () {
                      unawaited(HapticFeedback.selectionClick());
                      setState(
                        () => _expandedTeam = _expandedTeam == 0 ? null : 0,
                      );
                    }
                  : null,
            ),
          if (rf.home.isNotEmpty && rf.away.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: AppTheme.border(context)),
            ),
          if (rf.away.isNotEmpty)
            _FormTeamBlock(
              teamName: widget.match.awayTeam,
              results: rf.away,
              matches: rf.awayMatches,
              expanded: _expandedTeam == 1,
              onToggle: hasAwayMatches
                  ? () {
                      unawaited(HapticFeedback.selectionClick());
                      setState(
                        () => _expandedTeam = _expandedTeam == 1 ? null : 1,
                      );
                    }
                  : null,
            ),
        ],
      ),
    );
  }
}

class _FormTeamBlock extends StatelessWidget {
  final String teamName;
  final List<String> results;
  final List<SoccerRecentMatch> matches;
  final bool expanded;
  final VoidCallback? onToggle;

  const _FormTeamBlock({
    required this.teamName,
    required this.results,
    required this.matches,
    required this.expanded,
    this.onToggle,
  });

  Color _resultColor(BuildContext context, String raw) {
    final u = raw.toUpperCase();
    if (u == 'W' || u == 'G') return AppTheme.accent(context);
    if (u == 'L' || u == 'P') return AppTheme.danger(context);
    return AppTheme.textTertiary(context);
  }

  String _localizeResult(String raw) {
    switch (raw.toUpperCase()) {
      case 'W':
        return 'G';
      case 'D':
        return 'E';
      case 'L':
        return 'P';
      default:
        return raw.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        teamName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          color: AppTheme.textPrimary(context),
                          fontSize: 13.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (onToggle != null) ...[
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: results.take(5).map((r) {
                  final color = _resultColor(context, r);
                  return Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(left: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: color.withValues(alpha: 0.34)),
                    ),
                    child: Text(
                      _localizeResult(r),
                      style: AppFont.mono(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          crossFadeState:
              expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: matches.take(5).map((rm) {
                final c = _resultColor(context, rm.result);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.5),
                  child: Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          _localizeResult(rm.result),
                          style: AppFont.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: c,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (rm.opponentLogo.isNotEmpty) ...[
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CachedNetworkImage(
                            imageUrl: rm.opponentLogo,
                            cacheManager: ImageCacheHelper.logoCacheManager,
                            fit: BoxFit.contain,
                            errorWidget: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          'vs ${rm.opponentName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFont.primary(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${rm.scoreFor} - ${rm.scoreAgainst}',
                        style: AppFont.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}

class _OddsProbabilityCard extends StatelessWidget {
  final SoccerMatch match;
  final SoccerOdds odds;

  const _OddsProbabilityCard({
    required this.match,
    required this.odds,
  });

  @override
  Widget build(BuildContext context) {
    final h = odds.home!;
    final d = odds.draw!;
    final a = odds.away!;

    final invH = h > 0 ? 1.0 / h : 0.0;
    final invD = d > 0 ? 1.0 / d : 0.0;
    final invA = a > 0 ? 1.0 / a : 0.0;
    final total = invH + invD + invA;

    final pctH = total > 0 ? ((invH / total) * 100).round() : 34;
    final pctD = total > 0 ? ((invD / total) * 100).round() : 33;
    final pctA = (100 - pctH - pctD).clamp(1, 98);

    final accent = AppTheme.accent(context);
    final homeLabel = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : 'Local';
    final awayLabel = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : 'Visita';

    return _SectionCard(
      title: 'Probabilidades de encuentro',
      trailing: odds.provider.isNotEmpty
          ? Text(
              odds.provider,
              style: AppFont.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textTertiary(context),
              ),
            )
          : null,
      child: Column(
        children: [
          // Barra visual de probabilidades implícitas
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  Expanded(
                    flex: pctH.clamp(5, 90),
                    child: Container(color: accent),
                  ),
                  const SizedBox(width: 2.5),
                  Expanded(
                    flex: pctD.clamp(5, 90),
                    child: Container(
                      color: AppTheme.textTertiary(context)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  const SizedBox(width: 2.5),
                  Expanded(
                    flex: pctA.clamp(5, 90),
                    child: Container(
                      color: AppTheme.textPrimary(context)
                          .withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _H2HStatBox(
                label: '$homeLabel · $pctH%',
                value: h.toStringAsFixed(2),
                color: accent,
              ),
              const SizedBox(width: 8),
              _H2HStatBox(
                label: 'Empate · $pctD%',
                value: d.toStringAsFixed(2),
                color: AppTheme.textSecondary(context),
              ),
              const SizedBox(width: 8),
              _H2HStatBox(
                label: '$awayLabel · $pctA%',
                value: a.toStringAsFixed(2),
                color: AppTheme.textPrimary(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatsTab extends StatelessWidget {
  final SoccerMatch match;
  final List<SoccerStat> statistics;

  const _StatsTab({required this.match, required this.statistics});

  @override
  Widget build(BuildContext context) {
    if (statistics.isEmpty) {
      return const AppStateView.empty(
        icon: Icons.bar_chart_rounded,
        title: 'Estadísticas no disponibles',
        subtitle:
            'Las métricas de posesión, remates y faltas aparecerán cuando haya datos del partido.',
        compact: true,
      );
    }

    final accent = AppTheme.accent(context);
    final awayBar = AppTheme.textTertiary(context);

    return _SectionCard(
      title: 'Estadísticas comparativas',
      child: Column(
        children: [
          // Leyenda de equipos
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  match.homeTeamData.shortName.isNotEmpty
                      ? match.homeTeamData.shortName
                      : match.homeTeam,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  match.awayTeamData.shortName.isNotEmpty
                      ? match.awayTeamData.shortName
                      : match.awayTeam,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: awayBar.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: AppTheme.border(context)),
          const SizedBox(height: 6),
          ...statistics.map((st) {
            final homeFrac = (st.homePct / 100).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        st.homeValue,
                        style: AppFont.mono(
                          color: st.homeNumeric >= st.awayNumeric
                              ? accent
                              : AppTheme.textPrimary(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          st.label,
                          textAlign: TextAlign.center,
                          style: AppFont.primary(
                            color: AppTheme.textSecondary(context),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        st.awayValue,
                        style: AppFont.mono(
                          color: st.awayNumeric >= st.homeNumeric
                              ? AppTheme.textPrimary(context)
                              : AppTheme.textTertiary(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.5, end: homeFrac),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                      builder: (context, animFrac, _) {
                        final leftFlex = (animFrac * 100).round().clamp(1, 99);
                        final rightFlex =
                            ((1 - animFrac) * 100).round().clamp(1, 99);
                        return SizedBox(
                          height: 6.5,
                          child: Row(
                            children: [
                              Expanded(
                                flex: leftFlex,
                                child: Container(color: accent),
                              ),
                              const SizedBox(width: 2.5),
                              Expanded(
                                flex: rightFlex,
                                child: Container(
                                  color: awayBar.withValues(alpha: 0.42),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _LineupsTab extends StatefulWidget {
  final SoccerMatch match;
  final SoccerLineup? homeLineup;
  final SoccerLineup? awayLineup;

  const _LineupsTab({
    required this.match,
    required this.homeLineup,
    required this.awayLineup,
  });

  @override
  State<_LineupsTab> createState() => _LineupsTabState();
}

class _LineupsTabState extends State<_LineupsTab> {
  int _teamIndex = 0;

  void _showPlayerInspector(
    BuildContext context,
    SoccerLineupPlayer player,
    String teamName,
  ) {
    unawaited(HapticFeedback.selectionClick());
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);

    AppDialogs.showModal<void>(
      context: context,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.accentDim(context),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.36),
                      ),
                    ),
                    child: Text(
                      player.jerseyNumber != null
                          ? '#${player.jerseyNumber}'
                          : '—',
                      style: AppFont.mono(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${player.name}${player.isCaptain ? ' (C)' : ''}',
                          style: AppFont.primary(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            teamName,
                            if (player.formationPosition.isNotEmpty)
                              player.formationPosition
                            else if (player.position.isNotEmpty)
                              player.position,
                            player.starter ? 'Titular' : 'Suplente',
                          ].join(' · '),
                          style: AppFont.primary(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _H2HStatBox(
                    label: 'Goles',
                    value: '${player.goals}',
                    color: player.goals > 0
                        ? accent
                        : AppTheme.textPrimary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Asist.',
                    value: '${player.assists}',
                    color: player.assists > 0
                        ? accent
                        : AppTheme.textPrimary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Amarillas',
                    value: '${player.yellowCards}',
                    color: player.yellowCards > 0
                        ? AppTheme.warning(context)
                        : AppTheme.textSecondary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Rojas',
                    value: '${player.redCards}',
                    color: player.redCards > 0
                        ? danger
                        : AppTheme.textSecondary(context),
                  ),
                ],
              ),
              if (player.subbedIn || player.subbedOut) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surface2(context),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: AppTheme.border(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        player.subbedIn
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 16,
                        color: player.subbedIn ? accent : danger,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        player.subbedIn
                            ? 'Ingresó desde el banco durante el partido'
                            : 'Fue reemplazado durante el partido',
                        style: AppFont.primary(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.homeLineup;
    final away = widget.awayLineup;
    if (home == null && away == null) {
      return const AppStateView.empty(
        icon: Icons.groups_rounded,
        title: 'Alineaciones no confirmadas',
        subtitle:
            'Los titulares, suplentes y formación táctica estarán disponibles cerca del inicio.',
        compact: true,
      );
    }

    final current = _teamIndex == 0 ? (home ?? away!) : (away ?? home!);
    final teamDisplayName = current.teamName.isNotEmpty
        ? current.teamName
        : (_teamIndex == 0 ? widget.match.homeTeam : widget.match.awayTeam);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (home != null && away != null) ...[
          Row(
            children: [
              Expanded(
                child: _TeamSwitchPill(
                  label: home.teamName.isNotEmpty
                      ? home.teamName
                      : widget.match.homeTeam,
                  formation: home.formation,
                  selected: _teamIndex == 0,
                  onTap: () => setState(() => _teamIndex = 0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TeamSwitchPill(
                  label: away.teamName.isNotEmpty
                      ? away.teamName
                      : widget.match.awayTeam,
                  formation: away.formation,
                  selected: _teamIndex == 1,
                  onTap: () => setState(() => _teamIndex = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        _SectionCard(
          title:
              'Cancha táctica${current.formation.isNotEmpty ? ' · ${current.formation}' : ''}',
          trailing: current.coach != null && current.coach!.name.isNotEmpty
              ? Text(
                  'DT: ${current.coach!.name}',
                  style: AppFont.primary(
                    color: AppTheme.textTertiary(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : null,
          child: Column(
            children: [
              if (current.starters.isNotEmpty) ...[
                _TacticalPitchBoard(
                  starters: current.starters,
                  formation: current.formation,
                  onPlayerTap: (p) =>
                      _showPlayerInspector(context, p, teamDisplayName),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tocá cualquier jugador para ver su ficha y rendimiento',
                  style: AppFont.primary(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: AppTheme.border(context),
                ),
                const SizedBox(height: 8),
              ],
              ...current.starters.map(
                (p) => _PlayerRow(
                  player: p,
                  onTap: () =>
                      _showPlayerInspector(context, p, teamDisplayName),
                ),
              ),
            ],
          ),
        ),
        if (current.bench.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Suplentes',
            child: Column(
              children: current.bench
                  .map(
                    (p) => _PlayerRow(
                      player: p,
                      onTap: () =>
                          _showPlayerInspector(context, p, teamDisplayName),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }
}

class _TacticalPitchBoard extends StatelessWidget {
  final List<SoccerLineupPlayer> starters;
  final String formation;
  final ValueChanged<SoccerLineupPlayer> onPlayerTap;

  const _TacticalPitchBoard({
    required this.starters,
    required this.formation,
    required this.onPlayerTap,
  });

  List<List<SoccerLineupPlayer>> _buildFormationColumns() {
    if (starters.isEmpty) return const [];
    final digits = formation
        .split(RegExp(r'[^0-9]+'))
        .where((s) => s.isNotEmpty)
        .map(int.tryParse)
        .whereType<int>()
        .where((n) => n > 0)
        .toList();

    final cols = <List<SoccerLineupPlayer>>[];
    if (digits.isNotEmpty &&
        digits.fold<int>(0, (a, b) => a + b) == starters.length - 1) {
      cols.add([starters.first]);
      var offset = 1;
      for (final count in digits) {
        final end = (offset + count).clamp(0, starters.length);
        if (offset < end) {
          cols.add(starters.sublist(offset, end));
        }
        offset = end;
      }
      return cols;
    }

    cols.add([starters.first]);
    final rest = starters.skip(1).toList();
    if (rest.length <= 4) {
      cols.add(rest);
    } else if (rest.length <= 7) {
      cols.add(rest.sublist(0, 4));
      cols.add(rest.sublist(4));
    } else {
      final defCount = 4.clamp(1, rest.length);
      final midCount = 3.clamp(1, rest.length - defCount);
      cols.add(rest.sublist(0, defCount));
      cols.add(rest.sublist(defCount, defCount + midCount));
      if (defCount + midCount < rest.length) {
        cols.add(rest.sublist(defCount + midCount));
      }
    }
    return cols;
  }

  String _shortName(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '-';
    final parts = clean.split(RegExp(r'\s+'));
    return parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final columns = _buildFormationColumns();
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);

    return Container(
      height: 232,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBg2 : AppColors.lightBg2,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: SoccerPitchPainter(
                lineColor: accent.withValues(alpha: isDark ? 0.22 : 0.24),
                strokeWidth: 1.25,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: columns.map((col) {
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: col.map((player) {
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onPlayerTap(player),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.45 : 0.14,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    player.jerseyNumber != null
                                        ? '${player.jerseyNumber}'
                                        : '•',
                                    style: AppFont.mono(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.onAccent(context),
                                    ),
                                  ),
                                ),
                                if (player.goals > 0)
                                  Positioned(
                                    right: -4,
                                    top: -4,
                                    child: Container(
                                      padding: const EdgeInsets.all(1.5),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surface1(context),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.sports_soccer_rounded,
                                        size: 10,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2.5),
                            Text(
                              _shortName(player.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppFont.primary(
                                fontSize: 9.8,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary(context),
                                height: 1.05,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamSwitchPill extends StatelessWidget {
  final String label;
  final String formation;
  final bool selected;
  final VoidCallback onTap;

  const _TeamSwitchPill({
    required this.label,
    required this.formation,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return ApplePressable(
      scaleDownFactor: 0.96,
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.accentDim(context)
              : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.5)
                : AppTheme.border(context),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                color: selected ? accent : AppTheme.textPrimary(context),
                fontSize: 13.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (formation.isNotEmpty)
              Text(
                formation,
                style: AppFont.mono(
                  color: AppTheme.textTertiary(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  final SoccerLineupPlayer player;
  final VoidCallback onTap;

  const _PlayerRow({
    required this.player,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7.5),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme.surface2(context),
                borderRadius: BorderRadius.circular(AppRadius.xs),
                border: Border.all(color: AppTheme.border(context)),
              ),
              child: Text(
                player.jerseyNumber != null ? '${player.jerseyNumber}' : '-',
                style: AppFont.mono(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${player.name}${player.isCaptain ? ' (C)' : ''}',
                    style: AppFont.primary(
                      color: AppTheme.textPrimary(context),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (player.formationPosition.isNotEmpty ||
                      player.position.isNotEmpty)
                    Text(
                      player.formationPosition.isNotEmpty
                          ? player.formationPosition
                          : player.position,
                      style: AppFont.primary(
                        color: AppTheme.textTertiary(context),
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
            ),
            if (player.subbedIn)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: Icon(Icons.arrow_upward_rounded, color: accent, size: 15),
              ),
            if (player.subbedOut)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child:
                    Icon(Icons.arrow_downward_rounded, color: danger, size: 15),
              ),
            if (player.goals > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child:
                    Icon(Icons.sports_soccer_rounded, color: accent, size: 15),
              ),
            if (player.yellowCards > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.style_rounded,
                  color: AppTheme.warning(context),
                  size: 15,
                ),
              ),
            if (player.redCards > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.style_rounded,
                  color: danger,
                  size: 15,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  final SoccerMatch match;
  final SoccerH2H? headToHead;
  final List<SoccerNewsItem> news;

  const _HistoryTab({
    required this.match,
    required this.headToHead,
    required this.news,
  });

  Future<void> _openNewsUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return;
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (headToHead == null && news.isEmpty) {
      return const AppStateView.empty(
        icon: Icons.history_rounded,
        title: 'Sin historial disponible',
        subtitle:
            'No hay enfrentamientos previos ni noticias registradas para este cruce.',
        compact: true,
      );
    }

    final accent = AppTheme.accent(context);
    final h2hTotal = headToHead != null
        ? (headToHead!.homeWins + headToHead!.draws + headToHead!.awayWins)
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (headToHead != null) ...[
          _SectionCard(
            title: 'Historial directo',
            trailing: h2hTotal > 0
                ? Text(
                    '$h2hTotal cruces',
                    style: AppFont.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textTertiary(context),
                    ),
                  )
                : null,
            child: Column(
              children: [
                if (h2hTotal > 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: SizedBox(
                      height: 7,
                      child: Row(
                        children: [
                          if (headToHead!.homeWins > 0)
                            Expanded(
                              flex: headToHead!.homeWins,
                              child: Container(color: accent),
                            ),
                          if (headToHead!.homeWins > 0 &&
                              (headToHead!.draws > 0 ||
                                  headToHead!.awayWins > 0))
                            const SizedBox(width: 2.5),
                          if (headToHead!.draws > 0)
                            Expanded(
                              flex: headToHead!.draws,
                              child: Container(
                                color: AppTheme.textTertiary(context)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                          if (headToHead!.draws > 0 && headToHead!.awayWins > 0)
                            const SizedBox(width: 2.5),
                          if (headToHead!.awayWins > 0)
                            Expanded(
                              flex: headToHead!.awayWins,
                              child: Container(
                                color: AppTheme.textPrimary(context)
                                    .withValues(alpha: 0.72),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    _H2HStatBox(
                      label: match.homeTeamData.shortName.isNotEmpty
                          ? match.homeTeamData.shortName
                          : 'Local',
                      value: '${headToHead!.homeWins}',
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    _H2HStatBox(
                      label: 'Empates',
                      value: '${headToHead!.draws}',
                      color: AppTheme.textSecondary(context),
                    ),
                    const SizedBox(width: 8),
                    _H2HStatBox(
                      label: match.awayTeamData.shortName.isNotEmpty
                          ? match.awayTeamData.shortName
                          : 'Visita',
                      value: '${headToHead!.awayWins}',
                      color: AppTheme.textPrimary(context),
                    ),
                  ],
                ),
                if (headToHead!.recentMatches.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: AppTheme.border(context)),
                  const SizedBox(height: 6),
                  ...headToHead!.recentMatches.take(6).map((m) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${m.homeName} vs ${m.awayName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.primary(
                                    color: AppTheme.textPrimary(context),
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (m.leagueName.isNotEmpty ||
                                    m.date.isNotEmpty)
                                  Text(
                                    [
                                      if (m.leagueName.isNotEmpty) m.leagueName,
                                      if (m.date.isNotEmpty) m.date,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFont.primary(
                                      color: AppTheme.textTertiary(context),
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surface2(context),
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                              border:
                                  Border.all(color: AppTheme.border(context)),
                            ),
                            child: Text(
                              '${m.homeScore} - ${m.awayScore}',
                              style: AppFont.mono(
                                color: AppTheme.textPrimary(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (news.isNotEmpty)
          _SectionCard(
            title: 'Noticias relacionadas',
            child: Column(
              children: news.take(4).map((n) {
                final hasUrl = n.url.trim().isNotEmpty;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: hasUrl ? () => _openNewsUrl(context, n.url) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (n.image.trim().isNotEmpty) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            child: CachedNetworkImage(
                              imageUrl: n.image,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                n.headline,
                                style: AppFont.primary(
                                  color: AppTheme.textPrimary(context),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                              if (n.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  n.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.primary(
                                    color: AppTheme.textSecondary(context),
                                    fontSize: 12.2,
                                  ),
                                ),
                              ],
                              if (hasUrl) ...[
                                const SizedBox(height: 5),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Leer nota completa',
                                      style: AppFont.primary(
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w700,
                                        color: accent,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Icon(
                                      Icons.open_in_new_rounded,
                                      size: 12,
                                      color: accent,
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _H2HStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _H2HStatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: AppTheme.border(context)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppFont.mono(
                color: color,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                color: AppTheme.textTertiary(context),
                fontSize: 10.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowOpacity: 0.6,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppFont.primary(
                    color: AppTheme.textPrimary(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
