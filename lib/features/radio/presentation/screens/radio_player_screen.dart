import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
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

class _RadioPlayerScreenState extends State<RadioPlayerScreen>
    with SingleTickerProviderStateMixin {
  AudioManager? _audioManager;
  late final AnimationController _pulseController;
  String? _lastShownError;
  int _slideDirection = 1;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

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
    final manager = context.read<AudioManager>();
    if (_audioManager != manager) {
      _audioManager?.removeListener(_onAudioManagerChanged);
      _audioManager = manager;
      _audioManager!.addListener(_onAudioManagerChanged);
    }
  }

  void _onAudioManagerChanged() {
    if (!mounted) return;
    final audioManager = _audioManager;
    if (audioManager == null) return;

    if (audioManager.status == AudioManagerStatus.error &&
        audioManager.errorMessage != null &&
        audioManager.errorMessage != _lastShownError) {
      _lastShownError = audioManager.errorMessage;
      AppNotifications.showError(context, audioManager.errorMessage!);
    } else if (audioManager.status != AudioManagerStatus.error) {
      _lastShownError = null;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _audioManager?.removeListener(_onAudioManagerChanged);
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

    setState(() => _slideDirection = next ? 1 : -1);
    unawaited(HapticFeedback.selectionClick());
    unawaited(audioManager.playRadio(radios[newIndex]));
  }

  @override
  Widget build(BuildContext context) {
    final audioManager = context.watch<AudioManager>();
    final radioProvider = context.watch<RadioProvider>();
    final reduceAnimations = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );

    final activeRadio = radioProvider.radios.firstWhere(
      (r) => r.id == (audioManager.currentRadio?.id ?? widget.radio.id),
      orElse: () => audioManager.currentRadio ?? widget.radio,
    );

    final isPlaying = audioManager.isPlaying;
    final isLoading = audioManager.isLoading;
    final isError = audioManager.status == AudioManagerStatus.error;
    final isFav = activeRadio.isFavorite;
    final hPad = AppResponsive.screenHorizontalPadding(context);

    if ((reduceAnimations || (!isPlaying && !isLoading)) &&
        _pulseController.isAnimating) {
      _pulseController.stop();
    } else if (!reduceAnimations &&
        (isPlaying || isLoading) &&
        !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        intensity: isPlaying ? 1.25 : 0.75,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: hPad.add(const EdgeInsets.only(top: 6, bottom: 24)),
                child: Column(
                  children: [
                    // Cabecera limpia y minimalista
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

                    // Escenario central limpio con soporte de gesto horizontal
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd: (details) {
                          final velocity = details.primaryVelocity ?? 0;
                          if (velocity.abs() < 260) return;
                          _goToAdjacentRadio(
                            radioProvider,
                            audioManager,
                            velocity < 0,
                          );
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final stageSize = math
                                .min(
                                  constraints.maxWidth * 0.68,
                                  constraints.maxHeight * 0.44,
                                )
                                .clamp(148.0, 256.0);

                            return Center(
                              child: SingleChildScrollView(
                                physics: const ClampingScrollPhysics(),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Pedestal de estudio con transición fluida entre emisoras
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (context, child) {
                                        final breath = isPlaying
                                            ? _pulseController.value
                                            : 0.0;
                                        return _StudioArtworkPedestal(
                                          radio: activeRadio,
                                          size: stageSize,
                                          isPlaying: isPlaying,
                                          breathValue: breath,
                                          slideDirection: _slideDirection,
                                        );
                                      },
                                    ),

                                    const SizedBox(height: 30),

                                    // Indicador minimalista de transmisión
                                    _BroadcastStatusPill(
                                      isPlaying: isPlaying,
                                      isLoading: isLoading,
                                      isError: isError,
                                      pulseAnimation: _pulseController,
                                    ),

                                    const SizedBox(height: 16),

                                    // Nombre y metadatos con transición editorial limpia
                                    AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 240),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, animation) {
                                        return FadeTransition(
                                          opacity: animation,
                                          child: SlideTransition(
                                            position: Tween<Offset>(
                                              begin: Offset(
                                                0.04 * _slideDirection,
                                                0,
                                              ),
                                              end: Offset.zero,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        );
                                      },
                                      child: Column(
                                        key: ValueKey<String>(activeRadio.id),
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            child: Text(
                                              activeRadio.name,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFont.primary(
                                                fontSize: 26,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.7,
                                                height: 1.14,
                                                color: AppTheme.textPrimary(
                                                  context,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (activeRadio.frequency.isNotEmpty ||
                                              (activeRadio.category ?? '')
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            _StationSubtitleLine(
                                              frequency: activeRadio.frequency,
                                              category: activeRadio.category,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Cápsula de transporte limpia y táctil
                    _MinimalTransportCapsule(
                      isPlaying: isPlaying,
                      isLoading: isLoading,
                      canSkip: radioProvider.radios.length > 1,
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
                        unawaited(audioManager.playRadio(activeRadio));
                      },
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
}

class _StudioArtworkPedestal extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final bool isPlaying;
  final double breathValue;
  final int slideDirection;

  const _StudioArtworkPedestal({
    required this.radio,
    required this.size,
    required this.isPlaying,
    required this.breathValue,
    required this.slideDirection,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final outerRadius = (size * 0.22).clamp(28.0, 42.0);
    final bezelPad = (size * 0.055).clamp(10.0, 15.0);
    final innerRadius = outerRadius - bezelPad * 0.55;
    final logoInset = (size * 0.095).clamp(16.0, 26.0);

    final glowSpread = isPlaying ? (26.0 + breathValue * 10.0) : 18.0;
    final glowAlpha = isPlaying
        ? (isDark ? 0.16 + breathValue * 0.07 : 0.10 + breathValue * 0.04)
        : 0.0;

    Widget fallbackIcon() => Icon(
          Icons.radio_rounded,
          size: size * 0.28,
          color: AppTheme.textTertiary(context),
        );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      padding: EdgeInsets.all(bezelPad),
      decoration: BoxDecoration(
        color: AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(
          color: isPlaying
              ? accent.withValues(alpha: isDark ? 0.34 : 0.28)
              : AppTheme.border(context),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.46 : 0.08),
            blurRadius: 32,
            spreadRadius: -8,
            offset: const Offset(0, 16),
          ),
          if (glowAlpha > 0)
            BoxShadow(
              color: accent.withValues(alpha: glowAlpha),
              blurRadius: glowSpread,
              spreadRadius: -4,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(innerRadius),
          border: Border.all(
            color: AppTheme.border(context),
            width: 1.0,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(innerRadius - 1),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                    animation,
                  ),
                  child: child,
                ),
              );
            },
            child: Padding(
              key: ValueKey<String>('pedestal_${radio.id}'),
              padding: EdgeInsets.all(logoInset),
              child: Hero(
                tag: 'radio_tile_logo_${radio.id}',
                child: radio.logoUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        imageUrl: radio.logoUrl,
                        fit: BoxFit.contain,
                        memCacheWidth: 512,
                        fadeInDuration: const Duration(milliseconds: 160),
                        placeholder: (_, __) => PivoteShimmer(
                          child: PivoteShimmerBone(
                            width: size * 0.6,
                            height: size * 0.6,
                            borderRadius: AppRadius.lg,
                          ),
                        ),
                        errorWidget: (_, __, ___) => fallbackIcon(),
                      )
                    : fallbackIcon(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BroadcastStatusPill extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool isError;
  final Animation<double> pulseAnimation;

  const _BroadcastStatusPill({
    required this.isPlaying,
    required this.isLoading,
    required this.isError,
    required this.pulseAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);

    final bool live = isPlaying && !isLoading;
    final String label = isLoading
        ? 'CONECTANDO'
        : isError
            ? 'SIN SEÑAL'
            : live
                ? 'EN VIVO'
                : 'EN PAUSA';

    final Color statusColor = isLoading
        ? accent
        : isError
            ? danger
            : live
                ? accent
                : AppTheme.textTertiary(context);

    final Color bgColor = live
        ? AppTheme.accentDim(context)
        : isError
            ? AppTheme.dangerDim(context)
            : AppTheme.surface1(context);

    final Color borderColor = live
        ? accent.withValues(alpha: 0.30)
        : isError
            ? danger.withValues(alpha: 0.30)
            : AppTheme.border(context);

    return AnimatedContainer(
      duration: AppMotion.fast,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulseAnimation,
            builder: (context, _) {
              final dotOpacity = (live || isLoading)
                  ? (0.45 + 0.55 * pulseAnimation.value)
                  : 1.0;
              return Opacity(
                opacity: dotOpacity,
                child: Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: AppFont.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: statusColor,
            ),
          ),
        ],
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
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _MinimalTransportCapsule extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool canSkip;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToggle;

  const _MinimalTransportCapsule({
    required this.isPlaying,
    required this.isLoading,
    required this.canSkip,
    required this.onPrev,
    required this.onNext,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 288),
      child: PivoteGlassSurface(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _TransportCircleButton(
              icon: Icons.skip_previous_rounded,
              enabled: canSkip,
              onTap: onPrev,
            ),
            ApplePressable(
              scaleDownFactor: 0.93,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: isLoading ? null : onToggle,
              child: AnimatedContainer(
                duration: AppMotion.fast,
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                  boxShadow: AppShadows.glow(
                    accent,
                    alpha: isPlaying ? 0.30 : 0.18,
                  ),
                ),
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: AppMotion.fast,
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                    child: FadeTransition(opacity: anim, child: child),
                  ),
                  child: isLoading
                      ? PivoteLoader(
                          key: const ValueKey('loading'),
                          size: 22,
                          strokeWidth: 2.5,
                          color: onAccent,
                        )
                      : Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey<bool>(isPlaying),
                          size: 32,
                          color: onAccent,
                        ),
                ),
              ),
            ),
            _TransportCircleButton(
              icon: Icons.skip_next_rounded,
              enabled: canSkip,
              onTap: onNext,
            ),
          ],
        ),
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
      opacity: enabled ? 1.0 : 0.38,
      child: ApplePressable(
        scaleDownFactor: 0.92,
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
            size: 24,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}
