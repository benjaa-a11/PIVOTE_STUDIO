import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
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

class _MatchDetailScreenState extends State<MatchDetailScreen>
    with WidgetsBindingObserver {
  final SoccerService _service = SoccerService();
  SoccerMatchDetail? _detail;
  bool _loading = true;
  String? _error;
  int _selectedTab = 0; // 0: Resumen, 1: Estadísticas, 2: Alineaciones, 3: Historial
  Timer? _refreshTimer;

  SoccerMatch get _match => _detail?.match ?? widget.match;

  static const List<Color> _fallbackClubPalette = [
    Color(0xFFA855F7),
    Color(0xFF3B82F6),
    Color(0xFF10B981),
    Color(0xFFF43F5E),
    Color(0xFF06B6D4),
    Color(0xFFF59E0B),
    Color(0xFF6366F1),
    Color(0xFFEC4899),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDetail();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_loadDetail(silent: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
          _error = 'No se pudo sincronizar el detalle completo del encuentro.';
        }
      });
      _syncRefreshTimer(_match);
    }
  }

  void _syncRefreshTimer(SoccerMatch match) {
    // Cargas automáticas e invisibles en segundo plano
    if (match.isLive || match.isScheduled) {
      final interval = match.isLive
          ? const Duration(seconds: 15)
          : const Duration(seconds: 45);
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(interval, (_) {
        if (mounted) unawaited(_loadDetail(silent: true));
      });
    } else {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    }
  }

  Color _resolveVibrantTeamColor(
    Color? rawColor,
    String seedName, {
    Color? avoidSimilarTo,
  }) {
    Color candidate;
    if (rawColor != null &&
        rawColor.computeLuminance() >= 0.035 &&
        rawColor.computeLuminance() <= 0.90) {
      final hsl = HSLColor.fromColor(rawColor);
      candidate = hsl
          .withSaturation((hsl.saturation * 1.15).clamp(0.42, 0.95))
          .withLightness(hsl.lightness.clamp(0.42, 0.68))
          .toColor();
    } else {
      var hash = 0;
      for (final unit in seedName.codeUnits) {
        hash = (hash * 31 + unit) & 0x7FFFFFFF;
      }
      candidate = _fallbackClubPalette[hash % _fallbackClubPalette.length];
    }

    if (avoidSimilarTo != null) {
      final h1 = HSLColor.fromColor(candidate).hue;
      final h2 = HSLColor.fromColor(avoidSimilarTo).hue;
      final diff = (h1 - h2).abs();
      final hueDist = diff > 180 ? 360 - diff : diff;
      if (hueDist < 28) {
        final shifted = HSLColor.fromColor(candidate);
        return shifted
            .withHue((shifted.hue + 145) % 360)
            .withSaturation(0.75)
            .withLightness(0.56)
            .toColor();
      }
    }
    return candidate;
  }

  Future<void> _showTeamPreferenceSheet(
    BuildContext context,
    SoccerTeam team,
    String leagueName,
    Color teamAccent,
  ) async {
    if (team.id.isEmpty && team.name.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    final prefsProvider = context.read<SoccerPreferencesProvider>();
    final prefs = prefsProvider.prefs;
    final prefTeam = PrefTeam.fromSoccerTeam(team, leagueName: leagueName);
    final isMain = prefs.mainTeam?.id == prefTeam.id && prefTeam.id.isNotEmpty;
    final isFollowed =
        prefs.teams.any((t) => t.id == prefTeam.id) && prefTeam.id.isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.76),
      builder: (ctx) => Theme(
        data: AppTheme.darkTheme,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 540),
          decoration: BoxDecoration(
            color: const Color(0xFF0B0B10),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: V5Colors.white.withValues(alpha: 0.13)),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                top: -80,
                left: 0,
                right: 0,
                height: 190,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.35),
                        radius: 0.95,
                        colors: [
                          teamAccent.withValues(alpha: 0.24),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: V5Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF151520),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: teamAccent.withValues(alpha: 0.45),
                              ),
                            ),
                            child: (team.logoUrl ?? '').isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: team.logoUrl!,
                                    cacheManager:
                                        ImageCacheHelper.logoCacheManager,
                                    fit: BoxFit.contain,
                                    errorWidget: (_, __, ___) =>
                                        const V5VectorIcon(
                                      kind: V5IconKind.shield,
                                      size: 22,
                                      color: V5Colors.violet300,
                                    ),
                                  )
                                : const V5VectorIcon(
                                    kind: V5IconKind.shield,
                                    size: 22,
                                    color: V5Colors.violet300,
                                  ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  team.name,
                                  style: V5Typography.sans(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.35,
                                    color: V5Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  leagueName.isNotEmpty
                                      ? leagueName
                                      : 'Preferencias y alertas de club',
                                  style: V5Typography.sans(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: V5Colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      if (prefTeam.id.isNotEmpty) ...[
                        _V5ClubSheetOption(
                          icon: V5IconKind.star,
                          accent: V5Colors.violet400,
                          highlighted: isMain,
                          title: isMain
                              ? 'Quitar como club principal'
                              : 'Elegir como mi club principal',
                          subtitle:
                              'Máxima prioridad en Fútbol y avisos previos al inicio',
                          onTap: () async {
                            Navigator.pop(ctx);
                            await prefsProvider.setMainTeam(
                              isMain ? null : prefTeam,
                            );
                            if (!context.mounted) return;
                            AppNotifications.showSuccess(
                              context,
                              isMain
                                  ? '${team.name} dejó de ser tu club principal.'
                                  : '${team.name} es ahora tu club principal.',
                            );
                          },
                        ),
                        if (!isMain) ...[
                          const SizedBox(height: 10),
                          _V5ClubSheetOption(
                            icon: isFollowed
                                ? V5IconKind.bellOff
                                : V5IconKind.bell,
                            accent: V5Colors.emerald400,
                            highlighted: isFollowed,
                            title: isFollowed
                                ? 'Dejar de seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}'
                                : 'Seguir a ${team.shortName.isNotEmpty ? team.shortName : team.name}',
                            subtitle: isFollowed
                                ? 'Desactivar alertas automáticas para este club'
                                : 'Destacar sus partidos y recibir alertas en tu dispositivo',
                            onTap: () async {
                              Navigator.pop(ctx);
                              if (isFollowed) {
                                await prefsProvider.removeTeam(prefTeam.id);
                              } else {
                                await prefsProvider.setTeams([
                                  ...prefs.teams,
                                  prefTeam,
                                ]);
                              }
                              if (!context.mounted) return;
                              AppNotifications.showSuccess(
                                context,
                                isFollowed
                                    ? 'Dejaste de seguir a ${team.name}.'
                                    : 'Ahora seguís a ${team.name}.',
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 10),
                      ],
                      _V5ClubSheetOption(
                        icon: V5IconKind.sliders,
                        accent: V5Colors.violet300,
                        title: 'Gestionar todas mis preferencias',
                        subtitle:
                            'Clubes, selección nacional, ligas y anticipación',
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
    final match = _match;
    final channelProvider = context.watch<ChannelProvider>();
    final soccerProvider = context.watch<SoccerProvider>();
    final soccerPrefs = context.watch<SoccerPreferencesProvider>().prefs;
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.screenHorizontalPadding(context);

    final resolvedChannels = match.isWatchable
        ? soccerProvider.resolveChannelsForMatch(match, channelProvider)
        : const <Channel>[];

    final homeSeed = match.homeTeamData.name.isNotEmpty
        ? match.homeTeamData.name
        : match.homeTeam;
    final awaySeed = match.awayTeamData.name.isNotEmpty
        ? match.awayTeamData.name
        : match.awayTeam;

    final homeColor = _resolveVibrantTeamColor(
      match.homeTeamData.primaryColor,
      homeSeed,
    );
    final awayColor = _resolveVibrantTeamColor(
      match.awayTeamData.primaryColor,
      awaySeed,
      avoidSimilarTo: homeColor,
    );

    final hasMetadata = match.tvChannels.isNotEmpty ||
        (_detail?.gameInfo.isNotEmpty ?? false) ||
        match.venue != null ||
        (_detail?.referee.isNotEmpty ?? false) ||
        (_detail?.attendance.isNotEmpty ?? false);

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: _V5DualTeamScreenBackdrop(
        homeColor: homeColor,
        awayColor: awayColor,
        isDark: isDark,
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  // ── 1. Cabecera Limpia (Sin botón reload: cargas automáticas e invisibles) ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding:
                          hPad.add(const EdgeInsets.only(top: 10, bottom: 10)),
                      child: Row(
                        children: [
                          ApplePressable(
                            scaleDownFactor: 0.93,
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.of(context).pop(),
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xCC12121A)
                                    : AppTheme.surface1(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDark
                                      ? V5Colors.white.withValues(alpha: 0.12)
                                      : AppTheme.border(context),
                                ),
                              ),
                              child: V5VectorIcon(
                                kind: V5IconKind.chevronLeft,
                                size: 18,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          if ((match.leagueData.logoUrl ?? '').isNotEmpty) ...[
                            Container(
                              width: 32,
                              height: 32,
                              padding: const EdgeInsets.all(4.5),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xCC14141E)
                                    : AppTheme.surface1(context),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: isDark
                                      ? V5Colors.white.withValues(alpha: 0.10)
                                      : AppTheme.border(context),
                                ),
                              ),
                              child: CachedNetworkImage(
                                imageUrl: match.leagueData.logoUrl!,
                                cacheManager: ImageCacheHelper.logoCacheManager,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) => V5VectorIcon(
                                  kind: V5IconKind.trophy,
                                  size: 15,
                                  color: AppTheme.textTertiary(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  match.leagueData.name.isNotEmpty
                                      ? match.leagueData.name
                                      : 'Encuentro',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFont.primary(
                                    color: AppTheme.textPrimary(context),
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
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
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── 2. Hero Scoreboard Bicolor (Mezclando colores de ambos equipos) ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding:
                          hPad.add(const EdgeInsets.only(top: 4, bottom: 16)),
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
                          homeColor,
                        ),
                        onTapAwayTeam: () => _showTeamPreferenceSheet(
                          context,
                          match.awayTeamData,
                          match.leagueData.name,
                          awayColor,
                        ),
                      ),
                    ),
                  ),

                  // ── 3. Pestañas de Análisis ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _DetailTabs(
                        selectedIndex: _selectedTab,
                        onSelect: (i) {
                          unawaited(HapticFeedback.selectionClick());
                          setState(() => _selectedTab = i);
                        },
                      ),
                    ),
                  ),

                  // ── 4. Contenido de Pestaña o Skeleton Multicapa v5.0 ──
                  if (_loading && _detail == null)
                    SliverPadding(
                      padding: hPad.add(const EdgeInsets.only(bottom: 16)),
                      sliver: const SliverToBoxAdapter(
                        child: PivoteMatchDetailSkeleton(),
                      ),
                    )
                  else if (_error != null && _detail == null)
                    SliverPadding(
                      padding: hPad.add(const EdgeInsets.only(bottom: 16)),
                      sliver: SliverToBoxAdapter(
                        child: AppStateView.error(
                          icon: Icons.wifi_off_rounded,
                          title: 'Detalle temporalmente no disponible',
                          subtitle: _error!,
                          actionLabel: 'Reintentar',
                          onAction: _loadDetail,
                          compact: true,
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: hPad.add(const EdgeInsets.only(bottom: 16)),
                      sliver: SliverToBoxAdapter(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          switchInCurve: V5Motion.springOut,
                          switchOutCurve: Curves.easeInCubic,
                          child: KeyedSubtree(
                            key: ValueKey<int>(_selectedTab),
                            child: _buildTabContent(
                              match,
                              homeColor: homeColor,
                              awayColor: awayColor,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // ── 5. Ficha Técnica del Encuentro (Estadio, Árbitro, TV Oficial) ──
                  if (hasMetadata)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 16)),
                        child: _MatchMetadataCard(
                          match: match,
                          gameInfo: _detail?.gameInfo ?? const [],
                          attendance: _detail?.attendance ?? '',
                          referee: _detail?.referee ?? '',
                        ),
                      ),
                    ),

                  // ── 6. "Ver en Pivote" — UBICADO AL FINAL COMO ÚLTIMA SECCIÓN ──
                  if (resolvedChannels.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: hPad.add(const EdgeInsets.only(bottom: 16)),
                        child: _WatchChannelsSection(
                          channels: resolvedChannels,
                          isLive: match.isLive,
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 36)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent(
    SoccerMatch match, {
    required Color homeColor,
    required Color awayColor,
  }) {
    final detail = _detail;
    switch (_selectedTab) {
      case 0:
        return _SummaryTab(
          match: match,
          events: detail?.events ?? const [],
          recentForm: detail?.recentForm,
          homeColor: homeColor,
          awayColor: awayColor,
        );
      case 1:
        return _StatsTab(
          match: match,
          statistics: detail?.statistics ?? const [],
          homeColor: homeColor,
          awayColor: awayColor,
        );
      case 2:
        return _LineupsTab(
          match: match,
          homeLineup: detail?.homeLineup,
          awayLineup: detail?.awayLineup,
          homeColor: homeColor,
          awayColor: awayColor,
        );
      case 3:
        return _HistoryTab(
          match: match,
          headToHead: detail?.headToHead,
          news: detail?.news ?? const [],
          homeColor: homeColor,
          awayColor: awayColor,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _V5ClubSheetOption extends StatelessWidget {
  final V5IconKind icon;
  final Color accent;
  final String title;
  final String subtitle;
  final bool highlighted;
  final bool showChevron;
  final VoidCallback onTap;

  const _V5ClubSheetOption({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted
          ? accent.withValues(alpha: 0.12)
          : const Color(0xFF13131C),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted
                  ? accent.withValues(alpha: 0.42)
                  : V5Colors.white.withValues(alpha: 0.09),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: V5VectorIcon(kind: icon, size: 17, color: accent),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: V5Typography.sans(
                        fontSize: 14.2,
                        fontWeight: FontWeight.w600,
                        color: V5Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: V5Typography.sans(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w400,
                        color: V5Colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (showChevron)
                const V5VectorIcon(
                  kind: V5IconKind.chevronRight,
                  size: 16,
                  color: V5Colors.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Atmósfera Superior Bicolor de Pantalla Completa ───────────────────────────

class _V5DualTeamScreenBackdrop extends StatelessWidget {
  final Color homeColor;
  final Color awayColor;
  final bool isDark;
  final Widget child;

  const _V5DualTeamScreenBackdrop({
    required this.homeColor,
    required this.awayColor,
    required this.isDark,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!isDark) {
      return PivoteAmbientBackdrop(child: child);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _V5DualAtmospherePainter(
              homeColor: homeColor,
              awayColor: awayColor,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _V5DualAtmospherePainter extends CustomPainter {
  final Color homeColor;
  final Color awayColor;

  const _V5DualAtmospherePainter({
    required this.homeColor,
    required this.awayColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = V5Colors.canvas);
    if (size.width <= 0 || size.height <= 0) return;

    final maxReach = size.height * 0.52;

    // Halo atmosférico izquierdo (Equipo Local)
    final leftShader = ui.Gradient.radial(
      Offset(size.width * 0.14, size.height * 0.04),
      maxReach,
      [
        homeColor.withValues(alpha: 0.42),
        homeColor.withValues(alpha: 0.16),
        const Color(0x00000000),
      ],
      const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = leftShader);

    // Halo atmosférico derecho (Equipo Visitante)
    final rightShader = ui.Gradient.radial(
      Offset(size.width * 0.86, size.height * 0.04),
      maxReach,
      [
        awayColor.withValues(alpha: 0.42),
        awayColor.withValues(alpha: 0.16),
        const Color(0x00000000),
      ],
      const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = rightShader);

    // Puente atmosférico central sutil para fundir ambos colores con armonía
    final bridgeColor = Color.lerp(homeColor, awayColor, 0.5) ?? V5Colors.violet500;
    final centerShader = ui.Gradient.radial(
      Offset(size.width * 0.50, -size.height * 0.02),
      size.width * 0.65,
      [
        bridgeColor.withValues(alpha: 0.24),
        V5Colors.violet700.withValues(alpha: 0.10),
        const Color(0x00000000),
      ],
      const [0.0, 0.52, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = centerShader);
  }

  @override
  bool shouldRepaint(covariant _V5DualAtmospherePainter oldDelegate) {
    return oldDelegate.homeColor != homeColor ||
        oldDelegate.awayColor != awayColor;
  }
}

// ── Tarjeta Scoreboard Hero Bicolor Moderna (VS / Marcador) ───────────────────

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
      if (soccerPrefs.mainTeam?.id == team.id) return 'MI CLUB';
      if (soccerPrefs.teamIds.contains(team.id)) return 'SEGUIDO';
    }
    final name = team.name.isNotEmpty ? team.name : fallbackName;
    if (soccerPrefs.hasNationalTarget &&
        name.isNotEmpty &&
        soccerPrefs.country!.normalizedNames
            .contains(normalizeSoccerText(name))) {
      return 'MI SELECCIÓN';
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
    final isDark = AppTheme.isDark(context);
    final hasScore = !match.isScheduled;
    final statusText = match.isFinished
        ? (match.matchStatus.shortLabel.isNotEmpty
            ? match.matchStatus.shortLabel.toUpperCase()
            : 'FINALIZADO')
        : match.isLive
            ? (match.time.isNotEmpty
                ? 'EN VIVO · ${match.time}'
                : (match.matchStatus.shortLabel.isNotEmpty
                    ? 'EN VIVO · ${match.matchStatus.shortLabel}'
                    : 'EN VIVO'))
            : (match.timeLocalAr.isNotEmpty
                ? '${match.dayLabel} · ${match.timeLocalAr}'
                : match.formattedTime);

    final countdown = _upcomingCountdown();

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            homeColor.withValues(alpha: isDark ? 0.52 : 0.32),
            isDark
                ? V5Colors.white.withValues(alpha: 0.16)
                : AppTheme.border(context),
            awayColor.withValues(alpha: isDark ? 0.52 : 0.32),
          ],
          stops: const [0.0, 0.50, 1.0],
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.65),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.all(1.2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24.8),
        child: Stack(
          children: [
            // Malla cromática bicolor de alta precisión mezclando Local + Visitante
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _V5HeroSplitMeshPainter(
                    homeColor: homeColor,
                    awayColor: awayColor,
                    isDark: isDark,
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
              child: Column(
                children: [
                  // Pill superior de estado / horario
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: match.isLive
                          ? const Color(0xFFEF4444).withValues(alpha: 0.22)
                          : (isDark
                              ? Colors.black.withValues(alpha: 0.42)
                              : Colors.white.withValues(alpha: 0.85)),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: match.isLive
                            ? const Color(0xFFF87171).withValues(alpha: 0.48)
                            : (isDark
                                ? V5Colors.white.withValues(alpha: 0.14)
                                : AppTheme.border(context)),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (match.isLive) ...[
                          Container(
                            width: 6.5,
                            height: 6.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF87171),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          statusText,
                          style: AppFont.mono(
                            color: match.isLive
                                ? const Color(0xFFFCA5A5)
                                : AppTheme.textPrimary(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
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
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? V5Colors.violet200
                            : AppTheme.accent(context),
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Escudos, Marcador / Medallón VS
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _TeamColumn(
                          name: match.homeTeamData.name.isNotEmpty
                              ? match.homeTeamData.name
                              : match.homeTeam,
                          logoUrl: match.homeTeamData.logoUrl ?? '',
                          teamColor: homeColor,
                          redCards: match.homeTeamData.redCards,
                          preferenceBadge:
                              _teamBadge(match.homeTeamData, match.homeTeam),
                          onTap: onTapHomeTeam,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 10,
                          right: 10,
                          top: 8,
                        ),
                        child: hasScore
                            ? Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.black.withValues(alpha: 0.36)
                                          : Colors.white.withValues(alpha: 0.8),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? V5Colors.white
                                                .withValues(alpha: 0.12)
                                            : AppTheme.border(context),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${match.homeTeamData.score}',
                                          style: AppFont.score(
                                            color: AppTheme.textPrimary(context),
                                            fontSize: 48,
                                            fontWeight: FontWeight.w900,
                                            height: 1.0,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          child: Container(
                                            width: 9,
                                            height: 3,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [homeColor, awayColor],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${match.awayTeamData.score}',
                                          style: AppFont.score(
                                            color: AppTheme.textPrimary(context),
                                            fontSize: 48,
                                            fontWeight: FontWeight.w900,
                                            height: 1.0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (match.matchStatus.state.toUpperCase() ==
                                      'PEN')
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'POR PENALES',
                                        style: AppFont.mono(
                                          color: V5Colors.violet200,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : Container(
                                width: 52,
                                height: 52,
                                padding: const EdgeInsets.all(1.3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [
                                      homeColor.withValues(alpha: 0.78),
                                      awayColor.withValues(alpha: 0.78),
                                    ],
                                  ),
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isDark
                                        ? const Color(0xFF0B0B11)
                                        : Colors.white,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'VS',
                                      style: AppFont.score(
                                        color: AppTheme.textPrimary(context),
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      Expanded(
                        child: _TeamColumn(
                          name: match.awayTeamData.name.isNotEmpty
                              ? match.awayTeamData.name
                              : match.awayTeam,
                          logoUrl: match.awayTeamData.logoUrl ?? '',
                          teamColor: awayColor,
                          redCards: match.awayTeamData.redCards,
                          preferenceBadge:
                              _teamBadge(match.awayTeamData, match.awayTeam),
                          onTap: onTapAwayTeam,
                        ),
                      ),
                    ],
                  ),

                  // Barra de progreso en directo con degradado bicolor
                  if (match.isLive) ...[
                    const SizedBox(height: 18),
                    Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Container(
                            height: 4.5,
                            width: double.infinity,
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.10)
                                : AppTheme.surface2(context),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor:
                                  match.elapsedPercent.clamp(0.06, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      homeColor,
                                      const Color(0xFFEF4444),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.34)
                            : AppTheme.surface2(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? V5Colors.white.withValues(alpha: 0.09)
                              : AppTheme.border(context),
                        ),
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
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],

                  // Goleadores integrados en el Hero
                  if (match.goals.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark
                          ? V5Colors.white.withValues(alpha: 0.10)
                          : AppTheme.border(context),
                    ),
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
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V5HeroSplitMeshPainter extends CustomPainter {
  final Color homeColor;
  final Color awayColor;
  final bool isDark;

  const _V5HeroSplitMeshPainter({
    required this.homeColor,
    required this.awayColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..color = isDark ? const Color(0xFF0A0A10) : const Color(0xFFF8FAFC),
    );
    if (size.width <= 0 || size.height <= 0) return;

    final leftAlpha = isDark ? 0.38 : 0.16;
    final rightAlpha = isDark ? 0.38 : 0.16;

    // Resplandor envolvente izquierdo del equipo local
    final homeGlow = ui.Gradient.radial(
      Offset(size.width * 0.12, size.height * 0.34),
      size.width * 0.72,
      [
        homeColor.withValues(alpha: leftAlpha),
        homeColor.withValues(alpha: leftAlpha * 0.42),
        const Color(0x00000000),
      ],
      const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = homeGlow);

    // Resplandor envolvente derecho del equipo visitante
    final awayGlow = ui.Gradient.radial(
      Offset(size.width * 0.88, size.height * 0.34),
      size.width * 0.72,
      [
        awayColor.withValues(alpha: rightAlpha),
        awayColor.withValues(alpha: rightAlpha * 0.42),
        const Color(0x00000000),
      ],
      const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = awayGlow);

    // Fusión horizontal diagonal suave en la franja superior
    final topBlend = ui.Gradient.linear(
      Offset.zero,
      Offset(size.width, size.height * 0.55),
      [
        homeColor.withValues(alpha: isDark ? 0.16 : 0.08),
        (Color.lerp(homeColor, awayColor, 0.5) ?? V5Colors.violet500)
            .withValues(alpha: isDark ? 0.10 : 0.05),
        awayColor.withValues(alpha: isDark ? 0.16 : 0.08),
      ],
      const [0.0, 0.5, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = topBlend);

    // Sombra inferior obsidiana para contraste cristalino de textos y goleadores
    if (isDark) {
      final bottomVignette = ui.Gradient.linear(
        Offset(0, size.height * 0.38),
        Offset(0, size.height),
        [
          const Color(0x0009090F),
          const Color(0xCC08080D),
        ],
      );
      canvas.drawRect(rect, Paint()..shader = bottomVignette);
    }
  }

  @override
  bool shouldRepaint(covariant _V5HeroSplitMeshPainter oldDelegate) {
    return oldDelegate.homeColor != homeColor ||
        oldDelegate.awayColor != awayColor ||
        oldDelegate.isDark != isDark;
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
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          child: V5VectorIcon(
            kind: V5IconKind.soccerBall,
            size: 14,
            color: AppTheme.textTertiary(context),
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
                        fontWeight: FontWeight.w600,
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
  final Color teamColor;
  final int redCards;
  final String? preferenceBadge;
  final VoidCallback? onTap;

  const _TeamColumn({
    required this.name,
    required this.logoUrl,
    required this.teamColor,
    this.redCards = 0,
    this.preferenceBadge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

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
                width: 66,
                height: 66,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.44)
                      : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: teamColor.withValues(alpha: 0.65),
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: teamColor.withValues(alpha: isDark ? 0.28 : 0.14),
                      blurRadius: 18,
                      spreadRadius: -2,
                    ),
                  ],
                ),
                child: logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: logoUrl,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        fit: BoxFit.contain,
                        memCacheWidth: 160,
                        errorWidget: (_, __, ___) => V5VectorIcon(
                          kind: V5IconKind.shield,
                          color: AppTheme.textTertiary(context),
                          size: 26,
                        ),
                      )
                    : V5VectorIcon(
                        kind: V5IconKind.shield,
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
                      horizontal: 5.5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: const Color(0xFF0A0A10),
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
          const SizedBox(height: 11),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              color: AppTheme.textPrimary(context),
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              height: 1.2,
            ),
          ),
          if (preferenceBadge != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2),
              decoration: BoxDecoration(
                color: V5Colors.violet500.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: V5Colors.violet300.withValues(alpha: 0.42),
                ),
              ),
              child: Text(
                preferenceBadge!,
                style: AppFont.mono(
                  fontSize: 8.6,
                  fontWeight: FontWeight.w700,
                  color: isDark ? V5Colors.violet200 : AppTheme.accent(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Sección "Ver en Pivote" (Ubicada al final, logos amplios sin achicarse) ──

class _WatchChannelsSection extends StatelessWidget {
  final List<Channel> channels;
  final bool isLive;

  const _WatchChannelsSection({
    required this.channels,
    required this.isLive,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accentColor = isLive ? const Color(0xFFEF4444) : V5Colors.violet500;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.34),
        ),
        gradient: isDark
            ? RadialGradient(
                center: const Alignment(-0.85, -0.8),
                radius: 1.5,
                colors: [
                  accentColor.withValues(alpha: 0.14),
                  const Color(0xFF0C0C12),
                ],
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.34),
                  ),
                ),
                child: V5VectorIcon(
                  kind: V5IconKind.tv,
                  size: 16,
                  color: isLive
                      ? const Color(0xFFF87171)
                      : V5Colors.violet300,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ver en Pivote',
                      style: AppFont.primary(
                        color: AppTheme.textPrimary(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.25,
                      ),
                    ),
                    Text(
                      channels.length == 1
                          ? '1 señal disponible para reproducir'
                          : '${channels.length} señales disponibles para reproducir',
                      style: AppFont.primary(
                        color: AppTheme.textTertiary(context),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            children: [
              for (int i = 0; i < channels.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _WatchChannelTile(
                  channel: channels[i],
                  isLive: isLive,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _WatchChannelTile extends StatelessWidget {
  final Channel channel;
  final bool isLive;

  const _WatchChannelTile({
    required this.channel,
    required this.isLive,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final logo = channel.getLogoUrl(isDark).isNotEmpty
        ? channel.getLogoUrl(isDark)
        : (channel.logoUrl.isNotEmpty ? channel.logoUrl.first : '');
    final quality = (channel.quality ?? '').trim();

    return Material(
      color: isDark ? const Color(0xFF13131C) : AppTheme.surface2(context),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: () {
          unawaited(HapticFeedback.lightImpact());
          Navigator.of(context).push(
            AppAnimations.createRoute(PlayerScreen(channel: channel)),
          );
        },
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: isDark
                  ? V5Colors.white.withValues(alpha: 0.10)
                  : AppTheme.border(context),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 82,
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B1B28) : Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: isDark
                        ? V5Colors.white.withValues(alpha: 0.12)
                        : AppTheme.border(context),
                  ),
                ),
                child: logo.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: logo,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        fit: BoxFit.contain,
                        memCacheWidth: 260,
                        errorWidget: (_, __, ___) => const V5VectorIcon(
                          kind: V5IconKind.tv,
                          size: 20,
                          color: V5Colors.violet300,
                        ),
                      )
                    : const V5VectorIcon(
                        kind: V5IconKind.tv,
                        size: 20,
                        color: V5Colors.violet300,
                      ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        color: AppTheme.textPrimary(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (quality.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: V5Colors.violet500.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              quality.toUpperCase(),
                              style: AppFont.mono(
                                fontSize: 9.2,
                                fontWeight: FontWeight.w700,
                                color: V5Colors.violet200,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            channel.category.isNotEmpty
                                ? channel.category
                                : 'Señal en directo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFont.primary(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: isLive
                      ? const Color(0xFFEF4444)
                      : (isDark ? V5Colors.white : AppTheme.accent(context)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      size: 16,
                      color: isLive
                          ? Colors.white
                          : (isDark ? V5Colors.ctaText : Colors.white),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Ver',
                      style: AppFont.primary(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isLive
                            ? Colors.white
                            : (isDark ? V5Colors.ctaText : Colors.white),
                      ),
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
    final isDark = AppTheme.isDark(context);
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

    if (infoItems.isEmpty && match.tvChannels.isEmpty) {
      return const SizedBox.shrink();
    }

    return _SectionCard(
      title: 'Ficha del encuentro',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (infoItems.isNotEmpty)
            Wrap(
              spacing: 20,
              runSpacing: 12,
              children: infoItems.map((item) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.label.toUpperCase(),
                      style: AppFont.mono(
                        color: AppTheme.textTertiary(context),
                        fontSize: 9.6,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 2.5),
                    Text(
                      item.value,
                      style: AppFont.primary(
                        color: AppTheme.textPrimary(context),
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          if (match.tvChannels.isNotEmpty) ...[
            if (infoItems.isNotEmpty) ...[
              const SizedBox(height: 13),
              Divider(
                height: 1,
                thickness: 1,
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'TRANSMISIÓN OFICIAL',
              style: AppFont.mono(
                color: AppTheme.textTertiary(context),
                fontSize: 9.6,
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
                        color: isDark
                            ? const Color(0xFF14141D)
                            : AppTheme.surface2(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark
                              ? V5Colors.white.withValues(alpha: 0.08)
                              : AppTheme.border(context),
                        ),
                      ),
                      child: Text(
                        tv.name,
                        style: AppFont.primary(
                          color: AppTheme.textSecondary(context),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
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
  final Color homeColor;
  final Color awayColor;

  const _SummaryTab({
    required this.match,
    required this.events,
    required this.recentForm,
    required this.homeColor,
    required this.awayColor,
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
    final isDark = AppTheme.isDark(context);
    final source = _allEffectiveEvents;
    final goalsCount = source.where((e) => e.isGoal).length;
    final cardsCount =
        source.where((e) => e.isYellowCard || e.isRedCard).length;
    final subsCount = source.where((e) => e.isSubstitution).length;
    final filtered = _filteredEvents(source);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (source.isNotEmpty)
          _SectionCard(
            title: 'Cronología del partido',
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
                          fontWeight: FontWeight.w700,
                          color: widget.homeColor,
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
                          fontWeight: FontWeight.w700,
                          color: widget.awayColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Divider(
                  height: 1,
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.08)
                      : AppTheme.border(context),
                ),
                const SizedBox(height: 4),
                ...filtered.map(
                  (ev) => _BroadcastEventRow(
                    event: ev,
                    homeColor: widget.homeColor,
                    awayColor: widget.awayColor,
                  ),
                ),
              ],
            ),
          )
        else
          const AppStateView.empty(
            icon: Icons.sports_soccer_rounded,
            title: 'Sin incidencias registradas',
            subtitle:
                'Los goles, tarjetas y sustituciones aparecerán automáticamente en vivo.',
            compact: true,
          ),

        if (widget.recentForm != null &&
            (widget.recentForm!.home.isNotEmpty ||
                widget.recentForm!.away.isNotEmpty)) ...[
          const SizedBox(height: 14),
          _InteractiveRecentFormCard(
            match: widget.match,
            recentForm: widget.recentForm!,
          ),
        ],

        if (widget.match.odds != null && widget.match.odds!.hasValues) ...[
          const SizedBox(height: 14),
          _OddsProbabilityCard(
            match: widget.match,
            odds: widget.match.odds!,
            homeColor: widget.homeColor,
            awayColor: widget.awayColor,
          ),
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
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        onTap();
      },
      child: AnimatedContainer(
        duration: V5Motion.hover,
        padding: const EdgeInsets.symmetric(horizontal: 10.5, vertical: 5.5),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? V5Colors.white : accent)
              : (isDark
                  ? const Color(0xFF151520)
                  : AppTheme.surface2(context)),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected
                ? (isDark ? V5Colors.white : accent)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppFont.primary(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: selected
                    ? (isDark ? V5Colors.ctaText : Colors.white)
                    : AppTheme.textSecondary(context),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: AppFont.mono(
                fontSize: 10.2,
                fontWeight: FontWeight.w700,
                color: selected
                    ? (isDark
                        ? V5Colors.ctaText.withValues(alpha: 0.72)
                        : Colors.white.withValues(alpha: 0.85))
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
  final Color homeColor;
  final Color awayColor;

  const _BroadcastEventRow({
    required this.event,
    required this.homeColor,
    required this.awayColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isHome = event.isHome;
    final sideColor = isHome ? homeColor : awayColor;

    Widget eventIcon;
    if (event.isGoal) {
      eventIcon = V5VectorIcon(
        kind: V5IconKind.soccerBall,
        size: 14.5,
        color: sideColor,
      );
    } else if (event.isYellowCard) {
      eventIcon = Container(
        width: 9,
        height: 12.5,
        decoration: BoxDecoration(
          color: const Color(0xFFFACC15),
          borderRadius: BorderRadius.circular(2),
        ),
      );
    } else if (event.isRedCard) {
      eventIcon = Container(
        width: 9,
        height: 12.5,
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444),
          borderRadius: BorderRadius.circular(2),
        ),
      );
    } else {
      eventIcon = Icon(
        Icons.swap_horiz_rounded,
        size: 15,
        color: AppTheme.textSecondary(context),
      );
    }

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
                eventIcon,
                const SizedBox(width: 7),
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
                        event.isGoal ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              if (alignRight) ...[
                const SizedBox(width: 7),
                eventIcon,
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
            width: 46,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: event.isGoal
                  ? sideColor.withValues(alpha: 0.16)
                  : (isDark
                      ? const Color(0xFF151520)
                      : AppTheme.surface2(context)),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: event.isGoal
                    ? sideColor.withValues(alpha: 0.42)
                    : (isDark
                        ? V5Colors.white.withValues(alpha: 0.08)
                        : AppTheme.border(context)),
              ),
            ),
            child: Text(
              event.minuteDisplay.isNotEmpty ? event.minuteDisplay : '-',
              style: AppFont.mono(
                color: event.isGoal
                    ? sideColor
                    : AppTheme.textSecondary(context),
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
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
  int? _expandedTeam;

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
                fontWeight: FontWeight.w500,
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
              child: Divider(
                height: 1,
                color: AppTheme.isDark(context)
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context),
              ),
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
    if (u == 'W' || u == 'G') return V5Colors.emerald400;
    if (u == 'L' || u == 'P') return const Color(0xFFF87171);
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
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (onToggle != null) ...[
                      const SizedBox(width: 5),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: V5VectorIcon(
                          kind: V5IconKind.chevronDown,
                          size: 14,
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
                        fontSize: 10.8,
                        fontWeight: FontWeight.w700,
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
                            fontWeight: FontWeight.w700,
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
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${rm.scoreFor} - ${rm.scoreAgainst}',
                        style: AppFont.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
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
  final Color homeColor;
  final Color awayColor;

  const _OddsProbabilityCard({
    required this.match,
    required this.odds,
    required this.homeColor,
    required this.awayColor,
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

    final homeLabel = match.homeTeamData.shortName.isNotEmpty
        ? match.homeTeamData.shortName
        : 'Local';
    final awayLabel = match.awayTeamData.shortName.isNotEmpty
        ? match.awayTeamData.shortName
        : 'Visita';

    return _SectionCard(
      title: 'Probabilidades del encuentro',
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
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: 6.5,
              child: Row(
                children: [
                  Expanded(
                    flex: pctH.clamp(5, 90),
                    child: ColoredBox(color: homeColor),
                  ),
                  const SizedBox(width: 2.5),
                  Expanded(
                    flex: pctD.clamp(5, 90),
                    child: ColoredBox(
                      color: AppTheme.textTertiary(context)
                          .withValues(alpha: 0.42),
                    ),
                  ),
                  const SizedBox(width: 2.5),
                  Expanded(
                    flex: pctA.clamp(5, 90),
                    child: ColoredBox(color: awayColor),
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
                color: homeColor,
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
                color: awayColor,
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
  final Color homeColor;
  final Color awayColor;

  const _StatsTab({
    required this.match,
    required this.statistics,
    required this.homeColor,
    required this.awayColor,
  });

  @override
  Widget build(BuildContext context) {
    if (statistics.isEmpty) {
      return const AppStateView.empty(
        icon: Icons.bar_chart_rounded,
        title: 'Estadísticas aún no disponibles',
        subtitle:
            'Las métricas comparativas de posesión, remates y faltas se actualizarán automáticamente.',
        compact: true,
      );
    }

    return _SectionCard(
      title: 'Estadísticas comparativas',
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: homeColor,
                  shape: BoxShape.circle,
                ),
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
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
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
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: awayColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: AppTheme.isDark(context)
                ? V5Colors.white.withValues(alpha: 0.08)
                : AppTheme.border(context),
          ),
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
                              ? homeColor
                              : AppTheme.textSecondary(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          st.label,
                          textAlign: TextAlign.center,
                          style: AppFont.primary(
                            color: AppTheme.textSecondary(context),
                            fontSize: 12.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        st.awayValue,
                        style: AppFont.mono(
                          color: st.awayNumeric >= st.homeNumeric
                              ? awayColor
                              : AppTheme.textSecondary(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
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
                          height: 6,
                          child: Row(
                            children: [
                              Expanded(
                                flex: leftFlex,
                                child: ColoredBox(color: homeColor),
                              ),
                              const SizedBox(width: 2.5),
                              Expanded(
                                flex: rightFlex,
                                child: ColoredBox(color: awayColor),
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
  final Color homeColor;
  final Color awayColor;

  const _LineupsTab({
    required this.match,
    required this.homeLineup,
    required this.awayLineup,
    required this.homeColor,
    required this.awayColor,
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
    Color teamColor,
  ) {
    unawaited(HapticFeedback.selectionClick());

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
                      color: teamColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: teamColor.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Text(
                      player.jerseyNumber != null
                          ? '#${player.jerseyNumber}'
                          : '—',
                      style: AppFont.mono(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: teamColor,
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
                            fontWeight: FontWeight.w700,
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
                            fontWeight: FontWeight.w500,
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
                        ? teamColor
                        : AppTheme.textPrimary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Asist.',
                    value: '${player.assists}',
                    color: player.assists > 0
                        ? teamColor
                        : AppTheme.textPrimary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Amarillas',
                    value: '${player.yellowCards}',
                    color: player.yellowCards > 0
                        ? const Color(0xFFFACC15)
                        : AppTheme.textSecondary(context),
                  ),
                  const SizedBox(width: 8),
                  _H2HStatBox(
                    label: 'Rojas',
                    value: '${player.redCards}',
                    color: player.redCards > 0
                        ? const Color(0xFFEF4444)
                        : AppTheme.textSecondary(context),
                  ),
                ],
              ),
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
        title: 'Alineaciones aún no confirmadas',
        subtitle:
            'Los titulares, suplentes y disposición táctica se publicarán antes del comienzo.',
        compact: true,
      );
    }

    final useHome = _teamIndex == 0 ? home != null : away == null;
    final current = useHome ? home! : away!;
    final activeColor = useHome ? widget.homeColor : widget.awayColor;
    final teamDisplayName = current.teamName.isNotEmpty
        ? current.teamName
        : (useHome ? widget.match.homeTeam : widget.match.awayTeam);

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
                  accent: widget.homeColor,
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
                  accent: widget.awayColor,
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
              'Pizarra táctica${current.formation.isNotEmpty ? ' · ${current.formation}' : ''}',
          trailing: current.coach != null && current.coach!.name.isNotEmpty
              ? Text(
                  'DT: ${current.coach!.name}',
                  style: AppFont.primary(
                    color: AppTheme.textTertiary(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                )
              : null,
          child: Column(
            children: [
              if (current.starters.isNotEmpty) ...[
                _TacticalPitchBoard(
                  starters: current.starters,
                  formation: current.formation,
                  teamColor: activeColor,
                  onPlayerTap: (p) => _showPlayerInspector(
                    context,
                    p,
                    teamDisplayName,
                    activeColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tocá cualquier dorsal para ver rendimiento individual',
                  style: AppFont.primary(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: AppTheme.isDark(context)
                      ? V5Colors.white.withValues(alpha: 0.08)
                      : AppTheme.border(context),
                ),
                const SizedBox(height: 8),
              ],
              ...current.starters.map(
                (p) => _PlayerRow(
                  player: p,
                  teamColor: activeColor,
                  onTap: () => _showPlayerInspector(
                    context,
                    p,
                    teamDisplayName,
                    activeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (current.bench.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Banco de suplentes',
            child: Column(
              children: current.bench
                  .map(
                    (p) => _PlayerRow(
                      player: p,
                      teamColor: activeColor,
                      onTap: () => _showPlayerInspector(
                        context,
                        p,
                        teamDisplayName,
                        activeColor,
                      ),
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
  final Color teamColor;
  final ValueChanged<SoccerLineupPlayer> onPlayerTap;

  const _TacticalPitchBoard({
    required this.starters,
    required this.formation,
    required this.teamColor,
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

    return Container(
      height: 236,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101018) : AppColors.lightBg2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.09)
              : AppTheme.border(context),
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: SoccerPitchPainter(
                lineColor: teamColor.withValues(alpha: isDark ? 0.24 : 0.28),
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
                            Container(
                              width: 29,
                              height: 29,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: teamColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black
                                        .withValues(alpha: isDark ? 0.5 : 0.16),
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
                                  color: teamColor.computeLuminance() > 0.58
                                      ? V5Colors.ctaText
                                      : Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _shortName(player.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppFont.primary(
                                fontSize: 9.8,
                                fontWeight: FontWeight.w600,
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
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  const _TeamSwitchPill({
    required this.label,
    required this.formation,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return ApplePressable(
      scaleDownFactor: 0.96,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: V5Motion.hover,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : (isDark
                  ? const Color(0xFF0C0C12)
                  : AppTheme.surface1(context)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.52)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context)),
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
                fontWeight: FontWeight.w700,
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
  final Color teamColor;
  final VoidCallback onTap;

  const _PlayerRow({
    required this.player,
    required this.teamColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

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
                color: isDark
                    ? const Color(0xFF151520)
                    : AppTheme.surface2(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.08)
                      : AppTheme.border(context),
                ),
              ),
              child: Text(
                player.jerseyNumber != null ? '${player.jerseyNumber}' : '-',
                style: AppFont.mono(
                  color: teamColor,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w700,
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
                      fontWeight: FontWeight.w600,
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
              const Padding(
                padding: EdgeInsets.only(left: 5),
                child: Icon(
                  Icons.arrow_upward_rounded,
                  color: V5Colors.emerald400,
                  size: 15,
                ),
              ),
            if (player.subbedOut)
              const Padding(
                padding: EdgeInsets.only(left: 5),
                child: Icon(
                  Icons.arrow_downward_rounded,
                  color: Color(0xFFF87171),
                  size: 15,
                ),
              ),
            if (player.goals > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: V5VectorIcon(
                  kind: V5IconKind.soccerBall,
                  color: teamColor,
                  size: 14,
                ),
              ),
            if (player.yellowCards > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  width: 8,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFACC15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            if (player.redCards > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  width: 8,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(2),
                  ),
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
  final Color homeColor;
  final Color awayColor;

  const _HistoryTab({
    required this.match,
    required this.headToHead,
    required this.news,
    required this.homeColor,
    required this.awayColor,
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
    final isDark = AppTheme.isDark(context);
    if (headToHead == null && news.isEmpty) {
      return const AppStateView.empty(
        icon: Icons.history_rounded,
        title: 'Sin historial previo',
        subtitle:
            'No se registran enfrentamientos recientes ni notas asociadas para este cruce.',
        compact: true,
      );
    }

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
                      height: 6.5,
                      child: Row(
                        children: [
                          if (headToHead!.homeWins > 0)
                            Expanded(
                              flex: headToHead!.homeWins,
                              child: ColoredBox(color: homeColor),
                            ),
                          if (headToHead!.homeWins > 0 &&
                              (headToHead!.draws > 0 ||
                                  headToHead!.awayWins > 0))
                            const SizedBox(width: 2.5),
                          if (headToHead!.draws > 0)
                            Expanded(
                              flex: headToHead!.draws,
                              child: ColoredBox(
                                color: AppTheme.textTertiary(context)
                                    .withValues(alpha: 0.42),
                              ),
                            ),
                          if (headToHead!.draws > 0 && headToHead!.awayWins > 0)
                            const SizedBox(width: 2.5),
                          if (headToHead!.awayWins > 0)
                            Expanded(
                              flex: headToHead!.awayWins,
                              child: ColoredBox(color: awayColor),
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
                      color: homeColor,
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
                      color: awayColor,
                    ),
                  ],
                ),
                if (headToHead!.recentMatches.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: isDark
                        ? V5Colors.white.withValues(alpha: 0.08)
                        : AppTheme.border(context),
                  ),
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
                                    fontWeight: FontWeight.w600,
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
                              color: isDark
                                  ? const Color(0xFF151520)
                                  : AppTheme.surface2(context),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: isDark
                                    ? V5Colors.white.withValues(alpha: 0.08)
                                    : AppTheme.border(context),
                              ),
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
            title: 'Cobertura editorial',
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
                            borderRadius: BorderRadius.circular(10),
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
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              if (hasUrl) ...[
                                const SizedBox(height: 5),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Leer artículo',
                                      style: AppFont.primary(
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w600,
                                        color: V5Colors.violet300,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const V5VectorIcon(
                                      kind: V5IconKind.arrowRight,
                                      size: 11,
                                      color: V5Colors.violet300,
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
    final isDark = AppTheme.isDark(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF14141D) : AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.08)
                : AppTheme.border(context),
          ),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppFont.mono(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w700,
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
                fontWeight: FontWeight.w500,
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
    final isDark = AppTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.085)
              : AppTheme.border(context),
        ),
      ),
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
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 11),
          child,
        ],
      ),
    );
  }
}
