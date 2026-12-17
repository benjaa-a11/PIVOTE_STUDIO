import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/home/presentation/providers/notifications_provider.dart';
import 'package:pivote/features/home/presentation/screens/notifications_screen.dart';
import 'package:pivote/features/home/presentation/screens/search_screen.dart';
import 'package:pivote/features/home/presentation/widgets/category_chips_row.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/soccer/presentation/widgets/matches_hero.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/widgets/channel_card.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex)? onNavigateToTab;

  const HomeScreen({super.key, this.onNavigateToTab});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);

  @override
  void dispose() {
    _scrollY.dispose();
    super.dispose();
  }

  void _scrollToTop(BuildContext context) {
    final controller = PrimaryScrollController.maybeOf(context);
    if (controller != null && controller.hasClients) {
      HapticFeedback.selectionClick();
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 420),
        curve: kPvRise,
      );
    }
  }

  double _smoothstep(double t) => t * t * (3 - 2 * t);

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final mq = MediaQuery.of(context);
    final topInset = mq.padding.top;
    final bottomInset = mq.padding.bottom;
    final screenWidth = mq.size.width;
    final isWide = screenWidth >= 600;
    final headerTotalHeight = topInset + 64.0;
    final topSectionHeight = topInset + 88.0;
    const sheetOverlap = 24.0;
    final gridCols = AppResponsive.channelColumns(context);
    final bottomPad = bottomInset + (isWide ? 116.0 : 110.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: p.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: p.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.bg1,
      ),
      child: Scaffold(
        backgroundColor: p.bg1,
        body: Stack(
          children: [
            // Contenido principal scrollable
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.axis == Axis.vertical) {
                  final y = math.max(0.0, n.metrics.pixels);
                  if ((y - _scrollY.value).abs() > 0.5) {
                    _scrollY.value = y;
                  }
                }
                return false;
              },
              child: CustomScrollView(
                primary: true,
                physics: const ClampingScrollPhysics(),
                slivers: [
                  // .top + arranque de .sheet con .chipsw
                  SliverToBoxAdapter(
                    child: Stack(
                      children: [
                        // .top con círculos parallax
                        ValueListenableBuilder<double>(
                          valueListenable: _scrollY,
                          builder: (context, y, _) {
                            final sy = math.min(y, 260.0);
                            return SizedBox(
                              height: topSectionHeight,
                              width: double.infinity,
                              child: ClipRect(
                                child: ColoredBox(
                                  color: p.bg4,
                                  child: Stack(
                                    children: [
                                      Positioned(
                                        left: -84,
                                        top: 30 + sy * 0.35,
                                        child: Container(
                                          width: 210,
                                          height: 210,
                                          decoration: BoxDecoration(
                                            color: p.bg3,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        right: -70,
                                        top: 40 + sy * 0.20,
                                        child: Container(
                                          width: 190,
                                          height: 190,
                                          decoration: BoxDecoration(
                                            color: p.line,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),

                        // .sheet superpuesta (-24px)
                        Padding(
                          padding: EdgeInsets.only(
                            top: topSectionHeight - sheetOverlap,
                          ),
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: p.bg1,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(46),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // .chipsw (desvanece y sube al scrollear)
                                ValueListenableBuilder<double>(
                                  valueListenable: _scrollY,
                                  builder: (context, y, child) {
                                    final c = (y / 56.0).clamp(0.0, 1.0);
                                    final opacity =
                                        (1.0 - c * 1.25).clamp(0.0, 1.0);
                                    final scale = 1.0 - c * 0.04;
                                    final dy = -14.0 * c;
                                    return IgnorePointer(
                                      ignoring: c > 0.98,
                                      child: Opacity(
                                        opacity: opacity,
                                        child: Transform.translate(
                                          offset: Offset(0, dy),
                                          child: Transform.scale(
                                            scale: scale,
                                            alignment: Alignment.topCenter,
                                            child: child,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.only(top: 20, bottom: 12),
                                    child: CategoryChipsRow(),
                                  ),
                                ),

                                // #hero: Partidos de hoy
                                PvRise(
                                  index: 0,
                                  child: _HomeMatchesSection(
                                    onNavigateToTab: widget.onNavigateToTab,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // #chs: Encabezado de Canales
                  SliverToBoxAdapter(
                    child: Consumer<ChannelProvider>(
                      builder: (context, channelProvider, _) {
                        final category = channelProvider.selectedCategory;
                        final count = channelProvider.channels.length;
                        final busy = channelProvider.isLoading ||
                            !channelProvider.isInitialized;
                        return PvRise(
                          index: 1,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(30, 18, 30, 12),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    category == 'Todos' ? 'Canales' : category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: pvFont(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.17,
                                      color: p.ink,
                                    ),
                                  ),
                                ),
                                if (!busy)
                                  Text(
                                    '$count',
                                    style: pvFont(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: p.ink3,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Grilla adaptativa de canales (ChannelCard conservando diseño)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, bottomPad),
                    sliver: Consumer<ChannelProvider>(
                      builder: (context, channelProvider, _) {
                        final showSkeleton = channelProvider.isLoading ||
                            !channelProvider.isInitialized;
                        if (showSkeleton && channelProvider.channels.isEmpty) {
                          return SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: gridCols,
                              childAspectRatio: 1.05,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => _ChannelSkeletonCard(p: p),
                              childCount: 6,
                            ),
                          );
                        }

                        final channels = channelProvider.channels;
                        if (channels.isEmpty) {
                          return SliverToBoxAdapter(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 28),
                              decoration: BoxDecoration(
                                color: p.bg3,
                                borderRadius: BorderRadius.circular(kPvBig),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.tv_off_rounded,
                                      size: 32, color: p.ink2),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No se encontraron canales',
                                    style: pvFont(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: p.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Ajusta el filtro de categoría para ver toda la programación.',
                                    textAlign: TextAlign.center,
                                    style: pvFont(
                                      fontSize: 14,
                                      color: p.ink2,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  PvPill(
                                    label: 'Mostrar todos',
                                    onTap: channelProvider.clearFilters,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: gridCols,
                            childAspectRatio: 1.05,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) => ChannelCard(
                              channel: channels[index],
                            ),
                            childCount: channels.length,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // .hd: Header fijo con blur progresivo suave al scrollear (sin línea ni sombra)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<double>(
                valueListenable: _scrollY,
                builder: (context, y, _) {
                  final raw =
                      ((y - headerTotalHeight * 0.25) / (headerTotalHeight * 0.75))
                          .clamp(0.0, 1.0);
                  final progress = _smoothstep(raw);
                  final btnBg = Color.lerp(p.bg1, p.bg3, progress)!;

                  return SizedBox(
                    height: headerTotalHeight + 28,
                    child: Stack(
                      children: [
                        if (progress > 0.01)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black,
                                    Color(0x9E000000),
                                    Color(0x3D000000),
                                    Colors.transparent,
                                  ],
                                  stops: [0.38, 0.64, 0.86, 1.0],
                                ).createShader(bounds),
                                blendMode: BlendMode.dstIn,
                                child: ClipRect(
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(
                                      sigmaX: 14.0 * progress,
                                      sigmaY: 14.0 * progress,
                                    ),
                                    child: Container(
                                      color: p.bg1.withValues(
                                        alpha: 0.92 * progress,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          top: topInset,
                          left: 24,
                          right: 24,
                          height: 64,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // .lgb: Logo Pivote (escala 1 -> 0.9 al scrollear, tap sube al inicio)
                              PvPress(
                                scale: 0.94,
                                onTap: () => _scrollToTop(context),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Transform.scale(
                                    scale: 1.0 - progress * 0.1,
                                    alignment: Alignment.centerLeft,
                                    child: SvgPicture.asset(
                                      'assets/logo-sin-fondo.svg',
                                      width: 38,
                                      height: 35,
                                      colorFilter: ColorFilter.mode(
                                        p.ink,
                                        BlendMode.srcIn,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // .acts: Buscar + Notificaciones
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _HomeHeaderButton(
                                    icon: Icons.search_rounded,
                                    bg: btnBg,
                                    tooltip: 'Buscar',
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.push(
                                        context,
                                        AppAnimations.createAuthRoute(
                                          const SearchScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 10),
                                  Consumer<NotificationsProvider>(
                                    builder: (context, notifications, _) {
                                      final unread = notifications.unreadCount;
                                      return _HomeHeaderButton(
                                        icon: Icons.notifications_none_rounded,
                                        bg: btnBg,
                                        showDot: unread > 0,
                                        tooltip: 'Notificaciones',
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          Navigator.push(
                                            context,
                                            AppAnimations.createAuthRoute(
                                              const NotificationsScreen(),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ],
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
      ),
    );
  }
}

class _HomeHeaderButton extends StatelessWidget {
  const _HomeHeaderButton({
    required this.icon,
    required this.bg,
    required this.tooltip,
    required this.onTap,
    this.showDot = false,
  });

  final IconData icon;
  final Color bg;
  final String tooltip;
  final VoidCallback onTap;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: PvPress(
        scale: 0.9,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 21, color: p.ink),
            ),
            if (showDot)
              Positioned(
                top: 10,
                right: 11,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: kPvLiveRed,
                    shape: BoxShape.circle,
                    border: Border.all(color: bg, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeMatchesSection extends StatelessWidget {
  const _HomeMatchesSection({this.onNavigateToTab});

  final void Function(int tabIndex)? onNavigateToTab;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Consumer<SoccerProvider>(
      builder: (context, soccerProvider, child) {
        final isInitialPending = soccerProvider.soccerData == null &&
            soccerProvider.error == null &&
            (soccerProvider.isLoading || soccerProvider.lastFetchedAt == null);
        final soccerData = soccerProvider.soccerData;

        if (isInitialPending) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(30, 18, 30, 12),
                child: Text(
                  'Partidos de hoy',
                  style: pvFont(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.17,
                    color: p.ink,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  height: 160,
                  decoration: BoxDecoration(
                    color: p.bg3,
                    borderRadius: BorderRadius.circular(kPvBig),
                  ),
                  alignment: Alignment.center,
                  child: SvgPicture.asset(
                    'assets/logo-sin-fondo.svg',
                    width: 34,
                    height: 31,
                    colorFilter: ColorFilter.mode(p.ink3, BlendMode.srcIn),
                  ),
                ),
              ),
            ],
          );
        }

        List<SoccerMatch> featuredMatches = [];
        if (soccerData != null) {
          featuredMatches = soccerData.matches.where((match) {
            if (match.shouldRemoveFromHero || match.isAutoFinished) {
              return false;
            }
            final isFeatured = match.isLive ||
                match.isScheduled ||
                (match.isFinished && !match.shouldRemoveFromHero);
            if (!isFeatured) return false;
            return match.tvChannels.any((c) => c.id != null);
          }).toList();
        }

        if (featuredMatches.isEmpty) return const SizedBox.shrink();

        return MatchesHero(
          onSeeAll: onNavigateToTab != null ? () => onNavigateToTab!(1) : null,
        );
      },
    );
  }
}

class _ChannelSkeletonCard extends StatelessWidget {
  const _ChannelSkeletonCard({required this.p});
  final PvPalette p;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: BorderRadius.circular(26),
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/logo-sin-fondo.svg',
        width: 30,
        height: 28,
        colorFilter: ColorFilter.mode(
          p.ink3.withValues(alpha: 0.5),
          BlendMode.srcIn,
        ),
      ),
    );
  }
}
