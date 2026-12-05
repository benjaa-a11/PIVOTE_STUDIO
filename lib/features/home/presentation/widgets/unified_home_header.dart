import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/home/presentation/providers/notifications_provider.dart';
import 'package:pivote/features/home/presentation/screens/notifications_screen.dart';
import 'package:pivote/features/home/presentation/screens/search_screen.dart';
import 'package:pivote/features/home/presentation/widgets/category_chips_row.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/widgets/matches_hero.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/user_avatar.dart';

class UnifiedHomeHeader extends StatelessWidget {
  final void Function(int tabIndex)? onNavigateToTab;

  const UnifiedHomeHeader({super.key, this.onNavigateToTab});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTopBar(context),
        const Padding(
          padding: EdgeInsets.only(top: 6, bottom: 6),
          child: CategoryChipsRow(),
        ),
        _buildMatchesSection(),
      ],
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.screenHorizontalPadding(context);

    return Padding(
      padding: hPad.add(const EdgeInsets.only(top: 10, bottom: 10)),
      child: Row(
        children: [
          UserAvatar(
            size: 40,
            showBorder: true,
            borderColor:
                isDark ? V5Colors.violet400 : AppTheme.accent(context),
            onTap: () => onNavigateToTab?.call(3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        boxShadow: isDark
                            ? const [
                                BoxShadow(
                                  color: AppTheme.accent(context).withValues(alpha: 0.24),
                                  blurRadius: 12,
                                ),
                              ]
                            : null,
                      ),
                      child: SvgPicture.asset(
                        'assets/logo-sin-fondo.svg',
                        width: 23,
                        height: 23,
                        fit: BoxFit.contain,
                        colorFilter: isDark
                            ? null
                            : ColorFilter.mode(
                                AppTheme.accent(context),
                                BlendMode.srcIn,
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Pivote',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 20.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.55,
                          height: 1.08,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2.5),
                Text(
                  'TV, Radio y Deportes en vivo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? V5Colors.textSubtitle
                        : AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiquidGlassIconButton(
                size: 42,
                customIcon: Hero(
                  tag: 'search_icon',
                  child: Material(
                    type: MaterialType.transparency,
                    child: V5VectorIcon(
                      kind: V5IconKind.search,
                      size: 19,
                      strokeWidth: 1.9,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
                tooltip: 'Buscar canales, partidos o radios',
                onTap: () {
                  Navigator.push(
                    context,
                    AppAnimations.createAuthRoute(const SearchScreen()),
                  );
                },
              ),
              const SizedBox(width: 9),
              Consumer<NotificationsProvider>(
                builder: (context, notifications, _) {
                  final unread = notifications.unreadCount;
                  final iconColor = unread > 0
                      ? (isDark ? V5Colors.violet200 : AppTheme.accent(context))
                      : AppTheme.textPrimary(context);
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      LiquidGlassIconButton(
                        size: 42,
                        active: unread > 0,
                        customIcon: Hero(
                          tag: 'notification_icon',
                          child: Material(
                            type: MaterialType.transparency,
                            child: V5VectorIcon(
                              kind: V5IconKind.bell,
                              size: 19,
                              strokeWidth: 1.9,
                              color: iconColor,
                            ),
                          ),
                        ),
                        tooltip: 'Notificaciones',
                        onTap: () {
                          Navigator.push(
                            context,
                            AppAnimations.createAuthRoute(
                              const NotificationsScreen(),
                            ),
                          );
                        },
                      ),
                      if (unread > 0)
                        Positioned(
                          right: -2,
                          top: -3,
                          child: IgnorePointer(
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 18,
                                minHeight: 18,
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4.5),
                              decoration: BoxDecoration(
                                color: AppTheme.danger(context),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                border: Border.all(
                                  color: AppTheme.bg(context),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.danger(context)
                                        .withValues(alpha: 0.45),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                unread > 99 ? '99+' : '$unread',
                                style: AppFont.mono(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMatchesSection() {
    return Consumer<SoccerProvider>(
      builder: (context, soccerProvider, child) {
        final isInitialPending = soccerProvider.soccerData == null &&
            soccerProvider.error == null &&
            (soccerProvider.isLoading || soccerProvider.lastFetchedAt == null);
        final soccerData = soccerProvider.soccerData;

        Widget content;
        if (isInitialPending) {
          content = const Padding(
            key: ValueKey<String>('matches_hero_skeleton'),
            padding: EdgeInsets.only(top: 2),
            child: PivoteMatchesHeroSkeleton(),
          );
        } else {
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

          if (featuredMatches.isEmpty) {
            content = const SizedBox.shrink(
              key: ValueKey<String>('matches_hero_empty'),
            );
          } else {
            content = Padding(
              key: const ValueKey<String>('matches_hero_live'),
              padding: const EdgeInsets.only(top: 2),
              child: MatchesHero(
                onSeeAll: onNavigateToTab != null
                    ? () => onNavigateToTab!(1)
                    : null,
              ),
            );
          }
        }

        return AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: V5Motion.springOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: V5Motion.springOut,
            child: content,
          ),
        );
      },
    );
  }
}
