import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/radio/presentation/screens/radio_player_screen.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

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
    final audioManager = context.watch<AudioManager>();
    final radioProvider = context.watch<RadioProvider>();
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final danger = AppTheme.danger(context);

    final isCurrent = audioManager.currentRadio?.id == radio.id;
    final isPlaying = isCurrent && audioManager.isPlaying;
    final isLoading = isCurrent && audioManager.isLoading;

    return PivoteDiffusedCard(
      borderRadius: AppRadius.card,
      glowColor: accent,
      glowAlignment: const Alignment(-0.88, 0.0),
      glowOpacity: isCurrent ? 1.35 : 0.45,
      highlighted: isCurrent,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      onTap: () => _openPlayer(context),
      child: Row(
        children: [
          // Artwork de la emisora con encuadre limpio sin recorte agresivo
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(5.5),
            decoration: BoxDecoration(
              color: AppTheme.surface2(context),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: isCurrent
                    ? accent.withValues(alpha: 0.45)
                    : AppTheme.border(context),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Hero(
                tag: 'radio_tile_logo_${radio.id}',
                child: radio.logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        key: ValueKey<String>(radio.logoUrl),
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        imageUrl: radio.logoUrl,
                        fit: BoxFit.contain,
                        memCacheWidth: 128,
                        placeholder: (_, __) => const PivoteShimmer(
                          child: PivoteShimmerBone(
                            width: 36,
                            height: 36,
                            borderRadius: AppRadius.xs,
                          ),
                        ),
                        errorWidget: (_, __, ___) => Icon(
                          Icons.radio_rounded,
                          size: 20,
                          color: AppTheme.textTertiary(context),
                        ),
                      )
                    : Icon(
                        Icons.radio_rounded,
                        size: 20,
                        color: AppTheme.textTertiary(context),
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
                    letterSpacing: -0.2,
                    color: isCurrent ? accent : AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 3.5),
                Row(
                  children: [
                    if (radio.frequency.isNotEmpty) ...[
                      Text(
                        radio.frequency,
                        style: AppFont.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isCurrent
                              ? accent
                              : AppTheme.textSecondary(context),
                        ),
                      ),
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
                    Expanded(
                      child: Text(
                        radio.category ?? 'Radio en vivo',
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
              radioProvider.toggleFavorite(radio);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Icon(
                radio.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 19,
                color: radio.isFavorite
                    ? danger
                    : AppTheme.textTertiary(context),
              ),
            ),
          ),
          const SizedBox(width: 4),
          AnimatedContainer(
            duration: AppMotion.fast,
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isPlaying ? accent : AppTheme.surface2(context),
              border: Border.all(
                color: isPlaying ? accent : AppTheme.border(context),
              ),
            ),
            alignment: Alignment.center,
            child: isLoading
                ? PivoteLoader(
                    size: 15,
                    strokeWidth: 2,
                    color: isPlaying ? onAccent : accent,
                  )
                : isPlaying
                    ? _MiniLiveEqualizer(color: onAccent)
                    : Icon(
                        Icons.play_arrow_rounded,
                        size: 19,
                        color: AppTheme.textPrimary(context),
                      ),
          ),
        ],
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
              width: 2.4,
              height: h.clamp(4.0, 14.0),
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
            const SizedBox(width: 2.2),
            bar(h2),
            const SizedBox(width: 2.2),
            bar(h3),
          ],
        );
      },
    );
  }
}
