import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class RadioPlayerScreen extends StatefulWidget {
  final radio_model.Radio radio;

  const RadioPlayerScreen({
    super.key,
    required this.radio,
  });

  @override
  State<RadioPlayerScreen> createState() => _RadioPlayerScreenState();
}

class _RadioPlayerScreenState extends State<RadioPlayerScreen> {
  AudioManager? _audioManager;
  int _slideDirection = 1;
  double _dragOffsetX = 0.0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final audioManager = context.read<AudioManager>();
      if (audioManager.currentRadio?.id != widget.radio.id ||
          (!audioManager.isPlaying && !audioManager.isLoading)) {
        unawaited(audioManager.playRadio(widget.radio));
      }
      try {
        unawaited(context.read<AppActivityService>().trackRadioListen());
      } catch (e) {
        debugPrint('Error tracking radio listen: $e');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _audioManager ??= context.read<AudioManager>();
  }

  @override
  void dispose() {
    unawaited(_audioManager?.stop() ?? Future.value());
    super.dispose();
  }

  void _goToAdjacentRadio(
    RadioProvider provider,
    AudioManager audioManager,
    bool next,
  ) {
    final radios = provider.radios;
    if (radios.length <= 1) return;

    final currentId = audioManager.currentRadio?.id ?? widget.radio.id;
    final currentIndex = radios.indexWhere((r) => r.id == currentId);
    if (currentIndex == -1) return;

    var newIndex = next ? currentIndex + 1 : currentIndex - 1;
    if (newIndex >= radios.length) newIndex = 0;
    if (newIndex < 0) newIndex = radios.length - 1;

    setState(() {
      _slideDirection = next ? 1 : -1;
      _dragOffsetX = 0.0;
      _isDragging = false;
    });
    unawaited(HapticFeedback.selectionClick());
    unawaited(audioManager.playRadio(radios[newIndex]));
  }

  void _handleDragUpdate(DragUpdateDetails details, bool canSkip) {
    if (!canSkip) return;
    setState(() {
      _isDragging = true;
      _dragOffsetX = (_dragOffsetX + details.delta.dx * 0.45).clamp(-44.0, 44.0);
    });
  }

  void _handleDragEnd(
    DragEndDetails details,
    RadioProvider provider,
    AudioManager audioManager,
    bool canSkip,
  ) {
    if (!canSkip) {
      if (_dragOffsetX != 0.0 || _isDragging) {
        setState(() {
          _dragOffsetX = 0.0;
          _isDragging = false;
        });
      }
      return;
    }

    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() >= 240) {
      _goToAdjacentRadio(provider, audioManager, velocity < 0);
      return;
    }
    if (_dragOffsetX.abs() >= 28) {
      _goToAdjacentRadio(provider, audioManager, _dragOffsetX < 0);
      return;
    }

    setState(() {
      _dragOffsetX = 0.0;
      _isDragging = false;
    });
  }

  void _handleDragCancel() {
    if (!_isDragging && _dragOffsetX == 0.0) return;
    setState(() {
      _dragOffsetX = 0.0;
      _isDragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final audioManager = context.read<AudioManager>();
    final radioProvider = context.read<RadioProvider>();

    final audioState = context.select<AudioManager,
        ({String? radioId, radio_model.Radio? current, AudioManagerStatus status})>(
      (m) => (
        radioId: m.currentRadio?.id,
        current: m.currentRadio,
        status: m.status,
      ),
    );

    final radios = context.select<RadioProvider, List<radio_model.Radio>>(
      (p) => p.radios,
    );
    final activeRadio = radios.firstWhere(
      (r) => r.id == (audioState.radioId ?? widget.radio.id),
      orElse: () => audioState.current ?? widget.radio,
    );
    final isFav = context.select<RadioProvider, bool>((p) {
      for (final r in p.radios) {
        if (r.id == activeRadio.id) return r.isFavorite;
      }
      return activeRadio.isFavorite;
    });

    final reduceAnimations = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );

    final isPlaying = audioState.status == AudioManagerStatus.playing;
    final isLoading = audioState.status == AudioManagerStatus.loading;
    final canSkip = radios.length > 1;
    final hPad = AppResponsive.screenHorizontalPadding(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        intensity: isPlaying ? 1.15 : 0.72,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: hPad.add(const EdgeInsets.only(top: 6, bottom: 20)),
                child: Column(
                  children: [
                    PivoteSubHeader(
                      title: 'Radio',
                      onBack: () => Navigator.maybePop(context),
                      trailing: PivoteIconButton(
                        icon: isFav
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        danger: isFav,
                        tooltip: isFav
                            ? 'Quitar de favoritos'
                            : 'Guardar en favoritos',
                        onTap: () {
                          unawaited(HapticFeedback.selectionClick());
                          radioProvider.toggleFavorite(activeRadio);
                        },
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isLandscapeLayout =
                              constraints.maxWidth > constraints.maxHeight * 1.15 &&
                                  constraints.maxHeight < 480;

                          if (isLandscapeLayout) {
                            final artworkSize = math
                                .min(
                                  constraints.maxWidth * 0.36,
                                  constraints.maxHeight * 0.78,
                                )
                                .clamp(132.0, 236.0);

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: _buildArtworkGestureStage(
                                    activeRadio: activeRadio,
                                    artworkSize: artworkSize,
                                    isPlaying: isPlaying,
                                    isLoading: isLoading,
                                    reduceAnimations: reduceAnimations,
                                    canSkip: canSkip,
                                    radioProvider: radioProvider,
                                    audioManager: audioManager,
                                  ),
                                ),
                                const SizedBox(width: 24),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _StationMetadataBlock(
                                        radio: activeRadio,
                                        slideDirection: _slideDirection,
                                        reduceAnimations: reduceAnimations,
                                        compact: true,
                                      ),
                                      const SizedBox(height: 24),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: _PlayerTransportBar(
                                          isPlaying: isPlaying,
                                          isLoading: isLoading,
                                          canSkip: canSkip,
                                          reduceAnimations: reduceAnimations,
                                          onPrev: () => _goToAdjacentRadio(
                                            radioProvider,
                                            audioManager,
                                            false,
                                          ),
                                          onNext: () => _goToAdjacentRadio(
                                            radioProvider,
                                            audioManager,
                                            true,
                                          ),
                                          onToggle: () {
                                            unawaited(
                                              HapticFeedback.mediumImpact(),
                                            );
                                            unawaited(
                                              audioManager.playRadio(
                                                activeRadio,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }

                          final isCompactHeight = constraints.maxHeight < 520;
                          final reservedBottom = isCompactHeight ? 168.0 : 196.0;
                          final availableStageH = math.max(
                            132.0,
                            constraints.maxHeight - reservedBottom,
                          );
                          final artworkSize = math
                              .min(
                                constraints.maxWidth * 0.74,
                                availableStageH * 0.80,
                              )
                              .clamp(148.0, 296.0);

                          return Column(
                            children: [
                              Expanded(
                                child: _buildArtworkGestureStage(
                                  activeRadio: activeRadio,
                                  artworkSize: artworkSize,
                                  isPlaying: isPlaying,
                                  isLoading: isLoading,
                                  reduceAnimations: reduceAnimations,
                                  canSkip: canSkip,
                                  radioProvider: radioProvider,
                                  audioManager: audioManager,
                                ),
                              ),
                              _StationMetadataBlock(
                                radio: activeRadio,
                                slideDirection: _slideDirection,
                                reduceAnimations: reduceAnimations,
                                compact: isCompactHeight,
                              ),
                              SizedBox(height: isCompactHeight ? 18 : 26),
                              Center(
                                child: _PlayerTransportBar(
                                  isPlaying: isPlaying,
                                  isLoading: isLoading,
                                  canSkip: canSkip,
                                  reduceAnimations: reduceAnimations,
                                  onPrev: () => _goToAdjacentRadio(
                                    radioProvider,
                                    audioManager,
                                    false,
                                  ),
                                  onNext: () => _goToAdjacentRadio(
                                    radioProvider,
                                    audioManager,
                                    true,
                                  ),
                                  onToggle: () {
                                    unawaited(HapticFeedback.mediumImpact());
                                    unawaited(
                                      audioManager.playRadio(activeRadio),
                                    );
                                  },
                                ),
                              ),
                              SizedBox(height: isCompactHeight ? 4 : 8),
                            ],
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
  }

  Widget _buildArtworkGestureStage({
    required radio_model.Radio activeRadio,
    required double artworkSize,
    required bool isPlaying,
    required bool isLoading,
    required bool reduceAnimations,
    required bool canSkip,
    required RadioProvider radioProvider,
    required AudioManager audioManager,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => _handleDragUpdate(d, canSkip),
      onHorizontalDragEnd: (d) =>
          _handleDragEnd(d, radioProvider, audioManager, canSkip),
      onHorizontalDragCancel: _handleDragCancel,
      child: Center(
        child: AnimatedContainer(
          duration: _isDragging
              ? Duration.zero
              : (reduceAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 260)),
          curve: AppAnimations.appleSpringEase,
          transform: Matrix4.translationValues(_dragOffsetX, 0, 0),
          child: _CenteredStationArtwork(
            radio: activeRadio,
            size: artworkSize,
            isActive: isPlaying || isLoading,
            slideDirection: _slideDirection,
            reduceAnimations: reduceAnimations,
          ),
        ),
      ),
    );
  }
}

class _CenteredStationArtwork extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final bool isActive;
  final int slideDirection;
  final bool reduceAnimations;

  const _CenteredStationArtwork({
    required this.radio,
    required this.size,
    required this.isActive,
    required this.slideDirection,
    required this.reduceAnimations,
  });

  @override
  Widget build(BuildContext context) {
    final cornerRadius = (size * 0.11).clamp(18.0, 26.0);
    final borderRadius = BorderRadius.circular(cornerRadius);
    final targetScale = reduceAnimations ? 1.0 : (isActive ? 1.0 : 0.935);

    Widget fallbackIcon() => Icon(
          Icons.radio_rounded,
          size: size * 0.34,
          color: AppTheme.textTertiary(context),
        );

    return AnimatedScale(
      scale: targetScale,
      duration: reduceAnimations
          ? Duration.zero
          : const Duration(milliseconds: 360),
      curve: AppAnimations.appleSpringEase,
      child: SizedBox(
        width: size,
        height: size,
        child: AnimatedSwitcher(
          duration: reduceAnimations
              ? Duration.zero
              : const Duration(milliseconds: 320),
          reverseDuration: reduceAnimations
              ? Duration.zero
              : const Duration(milliseconds: 200),
          switchInCurve: AppAnimations.appleSpringEase,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final isIncoming = child.key == ValueKey<String>('art_${radio.id}');
            final slideOffset = isIncoming
                ? Offset(0.08 * slideDirection, 0)
                : Offset(-0.04 * slideDirection, 0);

            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: slideOffset,
                  end: Offset.zero,
                ).animate(animation),
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                    animation,
                  ),
                  child: child,
                ),
              ),
            );
          },
          child: Hero(
            key: ValueKey<String>('art_${radio.id}'),
            tag: 'radio_tile_logo_${radio.id}',
            child: ClipRRect(
              borderRadius: borderRadius,
              child: SizedBox(
                width: size,
                height: size,
                child: radio.logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        imageUrl: radio.logoUrl,
                        fit: BoxFit.contain,
                        memCacheWidth: 640,
                        fadeInDuration: const Duration(milliseconds: 160),
                        placeholder: (_, __) => PivoteShimmer(
                          child: PivoteShimmerBone(
                            width: size,
                            height: size,
                            borderRadius: cornerRadius,
                          ),
                        ),
                        errorWidget: (_, __, ___) => Center(
                          child: fallbackIcon(),
                        ),
                      )
                    : Center(child: fallbackIcon()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StationMetadataBlock extends StatelessWidget {
  final radio_model.Radio radio;
  final int slideDirection;
  final bool reduceAnimations;
  final bool compact;

  const _StationMetadataBlock({
    required this.radio,
    required this.slideDirection,
    required this.reduceAnimations,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final hasFreq = radio.frequency.trim().isNotEmpty;
    final hasCat = (radio.category ?? '').trim().isNotEmpty;

    return SizedBox(
      width: double.infinity,
      child: AnimatedSwitcher(
        duration: reduceAnimations
            ? Duration.zero
            : const Duration(milliseconds: 280),
        reverseDuration: reduceAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        switchInCurve: AppAnimations.appleSpringEase,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              ...previousChildren,
              if (currentChild != null) currentChild,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<String>('meta_${radio.id}');
          final beginOffset = isIncoming
              ? Offset(0.05 * slideDirection, 0)
              : Offset(-0.03 * slideDirection, 0);

          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: Column(
          key: ValueKey<String>('meta_${radio.id}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              radio.name,
              textAlign: TextAlign.left,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: compact ? 23 : 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.65,
                height: 1.12,
                color: AppTheme.textPrimary(context),
              ),
            ),
            if (hasFreq || hasCat) ...[
              const SizedBox(height: 6),
              _StationSubtitleLine(
                frequency: radio.frequency,
                category: radio.category,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StationSubtitleLine extends StatelessWidget {
  final String frequency;
  final String? category;

  const _StationSubtitleLine({
    required this.frequency,
    required this.category,
  });

  @override
  Widget build(BuildContext context) {
    final hasFreq = frequency.trim().isNotEmpty;
    final hasCat = (category ?? '').trim().isNotEmpty;

    return Row(
      mainAxisSize: MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        if (hasFreq)
          Text(
            frequency.trim(),
            style: AppFont.mono(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.accent(context),
            ),
          ),
        if (hasFreq && hasCat)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(
                color: AppTheme.textTertiary(context),
                shape: BoxShape.circle,
              ),
            ),
          ),
        if (hasCat)
          Flexible(
            child: Text(
              category!.trim(),
              textAlign: TextAlign.left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _PlayerTransportBar extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool canSkip;
  final bool reduceAnimations;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToggle;

  const _PlayerTransportBar({
    required this.isPlaying,
    required this.isLoading,
    required this.canSkip,
    required this.reduceAnimations,
    required this.onPrev,
    required this.onNext,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return PivoteGlassSurface(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _TransportCircleButton(
            icon: Icons.skip_previous_rounded,
            enabled: canSkip,
            onTap: onPrev,
          ),
          const SizedBox(width: 20),
          ApplePressable(
            scaleDownFactor: 0.92,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: isLoading ? null : onToggle,
            child: AnimatedContainer(
              duration: reduceAnimations ? Duration.zero : AppMotion.normal,
              curve: AppAnimations.appleSpringEase,
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
                boxShadow: AppShadows.glow(
                  accent,
                  alpha: isPlaying ? 0.34 : 0.16,
                ),
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: reduceAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 190),
                switchInCurve: AppAnimations.appleSpringEase,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: isLoading
                    ? PivoteLoader(
                        key: const ValueKey('loading'),
                        size: 24,
                        strokeWidth: 2.6,
                        color: onAccent,
                      )
                    : Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey<bool>(isPlaying),
                        size: 35,
                        color: onAccent,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          _TransportCircleButton(
            icon: Icons.skip_next_rounded,
            enabled: canSkip,
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

class _TransportCircleButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _TransportCircleButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.36,
      child: ApplePressable(
        scaleDownFactor: 0.91,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.surface2(context),
            border: Border.all(color: AppTheme.border(context)),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 26,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}
