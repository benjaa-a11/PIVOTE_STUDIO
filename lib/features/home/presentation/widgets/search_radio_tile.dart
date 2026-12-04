import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/radio/presentation/screens/radio_player_screen.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';

class SearchRadioTile extends StatelessWidget {
  final radio_model.Radio radio;

  const SearchRadioTile({super.key, required this.radio});

  void _openPlayer(BuildContext context) {
    unawaited(HapticFeedback.selectionClick());
    Navigator.push(
      context,
      AppAnimations.slideUpTransition(RadioPlayerScreen(radio: radio)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);

    return RepaintBoundary(
      child: Selector2<
          AudioManager,
          RadioProvider,
          ({bool isCurrent, bool isPlaying, bool isLoading, bool isFav})>(
        selector: (_, audioManager, __) {
          final isCurrent = audioManager.currentRadio?.id == radio.id;
          return (
            isCurrent: isCurrent,
            isPlaying: isCurrent && audioManager.isPlaying,
            isLoading: isCurrent && audioManager.isLoading,
            isFav: radio.isFavorite,
          );
        },
        builder: (context, state, _) {
          final isCurrent = state.isCurrent;
          final isPlaying = state.isPlaying;
          final isLoading = state.isLoading;

          return ApplePressable(
            scaleDownFactor: 0.985,
            onTap: () => _openPlayer(context),
            child: AnimatedContainer(
        duration: V5Motion.hover,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: isCurrent
              ? (isDark
                  ? const Color(0xFF151024)
                  : AppTheme.accentDim(context))
              : (isDark
                  ? const Color(0xFF0C0C12)
                  : AppTheme.surface1(context)),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isCurrent
                ? V5Colors.violet400.withValues(alpha: 0.50)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.085)
                    : AppTheme.border(context)),
          ),
        ),
        child: Row(
          children: [
            // Logo limpio directo con esquinas redondeadas (sin recuadros dobles)
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 50,
                height: 50,
                child: Hero(
                  tag: 'radio_tile_logo_${radio.id}',
                  child: radio.logoUrl.isNotEmpty
                      ? CachedNetworkImage(
                          key: ValueKey<String>(radio.logoUrl),
                          cacheManager: ImageCacheHelper.logoCacheManager,
                          imageUrl: radio.logoUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 150,
                          placeholder: (_, __) => const PivoteShimmer(
                            child: PivoteShimmerBone(
                              width: 50,
                              height: 50,
                              borderRadius: 13,
                            ),
                          ),
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: isDark
                                ? const Color(0xFF161622)
                                : AppTheme.surface2(context),
                            child: Icon(
                              Icons.radio_rounded,
                              size: 20,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        )
                      : ColoredBox(
                          color: isDark
                              ? const Color(0xFF161622)
                              : AppTheme.surface2(context),
                          child: Icon(
                            Icons.radio_rounded,
                            size: 20,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    radio.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 14.8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                      color: isCurrent && isDark
                          ? V5Colors.white
                          : AppTheme.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 3.5),
                  Row(
                    children: [
                      if (radio.frequency.trim().isNotEmpty) ...[
                        Text(
                          radio.frequency.trim(),
                          style: AppFont.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isCurrent
                                ? (isDark ? V5Colors.violet200 : accent)
                                : AppTheme.textSecondary(context),
                          ),
                        ),
                        if ((radio.category ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: AppTheme.textTertiary(context),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                      if ((radio.category ?? '').trim().isNotEmpty)
                        Expanded(
                          child: Text(
                            radio.category!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFont.primary(
                              fontSize: 12,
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
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                unawaited(HapticFeedback.selectionClick());
                context.read<RadioProvider>().toggleFavorite(radio);
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Icon(
                  state.isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: state.isFav
                      ? const Color(0xFFFB7185)
                      : AppTheme.textTertiary(context),
                ),
              ),
            ),
            const SizedBox(width: 4),
            AnimatedContainer(
              duration: V5Motion.hover,
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPlaying
                    ? (isDark ? V5Colors.white : accent)
                    : (isDark
                        ? const Color(0xFF151520)
                        : AppTheme.surface2(context)),
                border: Border.all(
                  color: isPlaying
                      ? (isDark ? V5Colors.white : accent)
                      : (isDark
                          ? V5Colors.white.withValues(alpha: 0.10)
                          : AppTheme.border(context)),
                ),
              ),
              alignment: Alignment.center,
              child: isLoading
                  ? V5Spinner(
                      size: 14,
                      strokeWidth: 2,
                      color: isPlaying
                          ? (isDark ? V5Colors.ctaText : Colors.white)
                          : (isDark ? V5Colors.violet300 : accent),
                    )
                  : isPlaying
                      ? _MiniLiveEqualizer(
                          color: isDark ? V5Colors.ctaText : Colors.white,
                        )
                      : V5VectorIcon(
                          kind: V5IconKind.play,
                          size: 14,
                          color: AppTheme.textPrimary(context),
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

class _MiniLiveEqualizer extends StatefulWidget {
  final Color color;

  const _MiniLiveEqualizer({required this.color});

  @override
  State<_MiniLiveEqualizer> createState() => _MiniLiveEqualizerState();
}

class _MiniLiveEqualizerState extends State<_MiniLiveEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    if (reduce && _controller.isAnimating) {
      _controller.stop();
    } else if (!reduce && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = reduce ? 0.65 : _controller.value;
        final h1 = 5.0 + 8.0 * t;
        final h2 = 13.0 - 7.0 * t;
        final h3 = 6.5 + 6.5 * (1.0 - (t - 0.5).abs() * 2.0);

        Widget bar(double h) => Container(
              width: 2.3,
              height: h.clamp(4.0, 13.5),
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(2),
              ),
            );

        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            bar(h1),
            const SizedBox(width: 2.1),
            bar(h2),
            const SizedBox(width: 2.1),
            bar(h3),
          ],
        );
      },
    );
  }
}
