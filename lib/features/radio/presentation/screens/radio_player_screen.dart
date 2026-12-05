import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Reproductor de Radio — **Pivote v5.0 Liquid Glass Studio**.
///
/// Diseño limpio inspirado en Apple Music / iOS 26 (`swiftui-liquid-glass` y
/// `apple-motion-feel`):
/// - Portada única centrada con esquinas redondeadas y respiración elástica al reproducir.
/// - Cabecera simétrica con controles circulares Liquid Glass (Cerrar + Selector rápido).
/// - Textos editoriales alineados a la izquierda acompañados de ecualizador geométrico sutil.
/// - Consola táctil ergonómica de 5 controles circulares Liquid Glass (sin barra de volumen).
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
  String? _lastShownError;
  int _slideDirection = 1;
  late final AnimationController _heartPopCtrl;

  @override
  void initState() {
    super.initState();
    _heartPopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final audioManager = context.read<AudioManager>();
      if (audioManager.volume <= 0.01) {
        unawaited(audioManager.setVolume(1.0));
      }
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
    _heartPopCtrl.dispose();
    _audioManager?.removeListener(_onAudioManagerChanged);
    if ((_audioManager?.volume ?? 1.0) <= 0.01) {
      unawaited(_audioManager?.setVolume(1.0) ?? Future.value());
    }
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

  void _openStationsSheet(
    BuildContext context,
    RadioProvider provider,
    AudioManager audioManager,
    radio_model.Radio activeRadio,
  ) {
    unawaited(HapticFeedback.selectionClick());
    showV5BottomSheet<void>(
      context: context,
      builder: (ctx) => _QuickStationSwitcherSheet(
        radios: provider.radios.isNotEmpty ? provider.radios : [activeRadio],
        activeId: activeRadio.id,
        onSelect: (selected) {
          Navigator.of(ctx).pop();
          if (selected.id == activeRadio.id) return;
          setState(() => _slideDirection = 1);
          unawaited(HapticFeedback.selectionClick());
          unawaited(audioManager.playRadio(selected));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioManager = context.watch<AudioManager>();
    final radioProvider = context.watch<RadioProvider>();
    final isDark = AppTheme.isDark(context);

    final activeRadio = radioProvider.radios.firstWhere(
      (r) => r.id == (audioManager.currentRadio?.id ?? widget.radio.id),
      orElse: () => audioManager.currentRadio ?? widget.radio,
    );

    final isPlaying = audioManager.isPlaying;
    final isLoading = audioManager.isLoading;
    final isMuted = audioManager.volume <= 0.01;
    final isFav = activeRadio.isFavorite;
    final hPad = AppResponsive.horizontalPadding(context);

    final subtitleParts = <String>[
      if (activeRadio.frequency.trim().isNotEmpty) activeRadio.frequency.trim(),
      if ((activeRadio.category ?? '').trim().isNotEmpty)
        activeRadio.category!.trim(),
    ];
    final subtitleText =
        subtitleParts.isNotEmpty ? subtitleParts.join(' · ') : 'Emisora';

    final body = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              math.max(20.0, hPad + 4),
              10,
              math.max(20.0, hPad + 4),
              26,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Barra superior simétrica con botones circulares Liquid Glass ──
                Row(
                  children: [
                    LiquidGlassIconButton(
                      size: 42,
                      tooltip: 'Minimizar reproductor',
                      onTap: () => Navigator.maybePop(context),
                      customIcon: V5VectorIcon(
                        kind: V5IconKind.chevronDown,
                        size: 19,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 40,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: (isDark ? V5Colors.white : Colors.black)
                            .withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    const Spacer(),
                    LiquidGlassIconButton(
                      size: 42,
                      tooltip: 'Cambiar emisora',
                      onTap: () => _openStationsSheet(
                        context,
                        radioProvider,
                        audioManager,
                        activeRadio,
                      ),
                      customIcon: _RadioStudioIcon(
                        kind: _RadioStudioIconKind.stationList,
                        size: 18.5,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                  ],
                ),

                // ── Escenario principal adaptable con soporte de swipe horizontal ──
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
                        final logoSize = math
                            .min(
                              constraints.maxWidth * 0.84,
                              constraints.maxHeight * 0.56,
                            )
                            .clamp(168.0, 296.0);
                        final isCompactHeight = constraints.maxHeight < 420;

                        return Column(
                          children: [
                            const Spacer(flex: 3),

                            // ── 1. Portada de estudio centrada con respiración elástica ──
                            Center(
                              child: _CleanRadioArtwork(
                                radio: activeRadio,
                                size: logoSize,
                                isPlaying: isPlaying,
                              ),
                            ),

                            const Spacer(flex: 3),

                            // ── 2. Identidad editorial + Ecualizador geométrico silencioso ──
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 250),
                                    switchInCurve: V5Motion.springOut,
                                    switchOutCurve: Curves.easeInCubic,
                                    layoutBuilder:
                                        (currentChild, previousChildren) {
                                      return Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [
                                          ...previousChildren,
                                          if (currentChild != null)
                                            currentChild,
                                        ],
                                      );
                                    },
                                    transitionBuilder: (child, animation) {
                                      return FadeTransition(
                                        opacity: animation,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: Offset(
                                              0.055 * _slideDirection,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          activeRadio.name,
                                          textAlign: TextAlign.left,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFont.primary(
                                            fontSize:
                                                isCompactHeight ? 21 : 24.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.65,
                                            height: 1.16,
                                            color:
                                                AppTheme.textPrimary(context),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          subtitleText,
                                          textAlign: TextAlign.left,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFont.primary(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: -0.15,
                                            color: isDark
                                                ? V5Colors.textModalBody
                                                : AppTheme.textSecondary(
                                                    context,
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                _RadioSoundwaveBars(
                                  isPlaying: isPlaying && !isMuted,
                                ),
                              ],
                            ),

                            SizedBox(height: isCompactHeight ? 22 : 34),

                            // ── 3. Consola de Transporte Liquid Glass (5 botones ergonómicos, sin volumen) ──
                            _LiquidRadioControlDeck(
                              isPlaying: isPlaying,
                              isLoading: isLoading,
                              isMuted: isMuted,
                              isFavorite: isFav,
                              canSkip: radioProvider.radios.length > 1,
                              heartPopAnimation: _heartPopCtrl,
                              onToggleMute: () {
                                unawaited(HapticFeedback.selectionClick());
                                unawaited(
                                  audioManager.setVolume(isMuted ? 1.0 : 0.0),
                                );
                              },
                              onPrev: () => _goToAdjacentRadio(
                                radioProvider,
                                audioManager,
                                false,
                              ),
                              onTogglePlay: () {
                                unawaited(HapticFeedback.mediumImpact());
                                unawaited(audioManager.playRadio(activeRadio));
                              },
                              onNext: () => _goToAdjacentRadio(
                                radioProvider,
                                audioManager,
                                true,
                              ),
                              onToggleFavorite: () {
                                unawaited(HapticFeedback.lightImpact());
                                final reduce = MediaQuery.maybeOf(context)
                                        ?.disableAnimations ??
                                    false;
                                if (!reduce) {
                                  _heartPopCtrl.forward(from: 0.0);
                                }
                                radioProvider.toggleFavorite(activeRadio);
                              },
                            ),

                            const Spacer(flex: 2),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: isDark
          ? V5AtmosphereBackdrop(child: body)
          : PivoteAmbientBackdrop(child: body),
    );
  }
}

// ── Portada Única con Respiración Elástica estilo Apple Music ──────────────────

class _CleanRadioArtwork extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final bool isPlaying;

  const _CleanRadioArtwork({
    required this.radio,
    required this.size,
    required this.isPlaying,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final cornerRadius = (size * 0.12).clamp(22.0, 34.0);

    Widget fallbackArtwork() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? V5Colors.obsidian : AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(cornerRadius),
        ),
        child: _RadioStudioIcon(
          kind: _RadioStudioIconKind.radioWave,
          size: size * 0.30,
          color: isDark ? V5Colors.violet300 : AppTheme.accent(context),
        ),
      );
    }

    return AnimatedScale(
      scale: isPlaying ? 1.0 : 0.91,
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : V5Motion.viewSwitch,
      curve: V5Motion.springOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 360),
        curve: V5Motion.springOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(cornerRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: isPlaying ? (isDark ? 0.66 : 0.16) : (isDark ? 0.38 : 0.08),
              ),
              blurRadius: isPlaying ? 42 : 24,
              spreadRadius: -6,
              offset: Offset(0, isPlaying ? 22 : 12),
            ),
            if (isPlaying && isDark)
              BoxShadow(
                color: V5Colors.violet500.withValues(alpha: 0.24),
                blurRadius: 36,
                spreadRadius: -8,
                offset: const Offset(0, 10),
              ),
          ],
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: V5Motion.springOut,
          switchOutCurve: Curves.easeInCubic,
          child: ClipRRect(
            key: ValueKey<String>('clean_radio_art_${radio.id}'),
            borderRadius: BorderRadius.circular(cornerRadius),
            child: CustomPaint(
              foregroundPainter: LiquidGlassRimPainter(
                borderRadius: cornerRadius,
                isDark: isDark,
                intensity: 0.72,
              ),
              child: SizedBox(
                width: size,
                height: size,
                child: Hero(
                  tag: 'radio_tile_logo_${radio.id}',
                  child: radio.logoUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: ImageCacheHelper.logoCacheManager,
                          imageUrl: radio.logoUrl,
                          fit: BoxFit.cover,
                          width: size,
                          height: size,
                          memCacheWidth: 640,
                          fadeInDuration: const Duration(milliseconds: 160),
                          placeholder: (_, __) => PivoteShimmer(
                            child: PivoteShimmerBone(
                              width: size,
                              height: size,
                              borderRadius: cornerRadius,
                            ),
                          ),
                          errorWidget: (_, __, ___) => fallbackArtwork(),
                        )
                      : fallbackArtwork(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Indicador Geométrico Silencioso de Ondas de Audio ─────────────────────────

class _RadioSoundwaveBars extends StatefulWidget {
  final bool isPlaying;

  const _RadioSoundwaveBars({required this.isPlaying});

  @override
  State<_RadioSoundwaveBars> createState() => _RadioSoundwaveBarsState();
}

class _RadioSoundwaveBarsState extends State<_RadioSoundwaveBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _RadioSoundwaveBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.isPlaying && !_reduceMotion) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final activeColor = isDark ? V5Colors.violet300 : AppTheme.accent(context);
    final restingColor = AppTheme.textTertiary(context).withValues(alpha: 0.42);

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.isPlaying
            ? activeColor.withValues(alpha: isDark ? 0.14 : 0.10)
            : (isDark
                ? Colors.white.withValues(alpha: 0.05)
                : AppTheme.surface2(context)),
      ),
      child: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            const phases = [0.0, 0.35, 0.72, 0.18];
            const restingHeights = [5.0, 9.0, 6.5, 4.5];
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: List.generate(4, (i) {
                double h;
                if (!widget.isPlaying) {
                  h = 4.0;
                } else if (_reduceMotion) {
                  h = restingHeights[i] + 4.0;
                } else {
                  final wave = 0.5 +
                      0.5 * math.sin((_ctrl.value + phases[i]) * math.pi * 2);
                  h = 4.5 + (11.5 * wave);
                }
                return Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 2.6 : 0),
                  child: Container(
                    width: 2.6,
                    height: h,
                    decoration: BoxDecoration(
                      color: widget.isPlaying ? activeColor : restingColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}

// ── Consola de Transporte Liquid Glass (5 Controles Simétricos) ────────────────

class _LiquidRadioControlDeck extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool isMuted;
  final bool isFavorite;
  final bool canSkip;
  final Animation<double> heartPopAnimation;
  final VoidCallback onToggleMute;
  final VoidCallback onPrev;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;
  final VoidCallback onToggleFavorite;

  const _LiquidRadioControlDeck({
    required this.isPlaying,
    required this.isLoading,
    required this.isMuted,
    required this.isFavorite,
    required this.canSkip,
    required this.heartPopAnimation,
    required this.onToggleMute,
    required this.onPrev,
    required this.onTogglePlay,
    required this.onNext,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final primaryBg = isDark ? V5Colors.white : accent;
    final primaryFg = isDark ? V5Colors.ctaText : Colors.white;
    const favTint = Color(0xFFF43F5E);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 356),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 340,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 1. Silenciar / Activar sonido (un toque, sin slider)
                LiquidGlassIconButton(
                  size: 44,
                  active: isMuted,
                  danger: isMuted,
                  enableHaptics: false,
                  tooltip: isMuted ? 'Activar sonido' : 'Silenciar',
                  onTap: onToggleMute,
                  customIcon: _RadioStudioIcon(
                    kind: isMuted
                        ? _RadioStudioIconKind.speakerOff
                        : _RadioStudioIconKind.speakerOn,
                    size: 18.5,
                    color: isMuted
                        ? const Color(0xFFFF6B7A)
                        : AppTheme.textSecondary(context),
                  ),
                ),

                // 2. Emisora anterior
                Opacity(
                  opacity: canSkip ? 1.0 : 0.36,
                  child: LiquidGlassIconButton(
                    size: 54,
                    enableHaptics: false,
                    tooltip: 'Emisora anterior',
                    onTap: canSkip ? onPrev : null,
                    customIcon: _RadioStudioIcon(
                      kind: _RadioStudioIconKind.skipPrev,
                      size: 20.5,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),

                // 3. Botón central Play / Pause con aro especular y física de resorte
                ApplePressable(
                  scaleDownFactor: 0.91,
                  enableHaptics: false,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  onTap: isLoading ? null : onTogglePlay,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: V5Motion.springOut,
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryBg,
                      boxShadow: [
                        BoxShadow(
                          color: (isDark ? V5Colors.violet500 : primaryBg)
                              .withValues(alpha: isPlaying ? 0.36 : 0.16),
                          blurRadius: isPlaying ? 30 : 20,
                          spreadRadius: -3,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      foregroundPainter: const LiquidGlassRimPainter(
                        isCircle: true,
                        isDark: false,
                        intensity: 0.9,
                      ),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 190),
                          switchInCurve: AppAnimations.appleSpringBouncy,
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale:
                                Tween<double>(begin: 0.76, end: 1.0).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: isLoading
                              ? V5Spinner(
                                  key: const ValueKey('loading'),
                                  size: 25,
                                  strokeWidth: 2.5,
                                  color: primaryFg,
                                )
                              : _RadioStudioIcon(
                                  key: ValueKey<bool>(isPlaying),
                                  kind: isPlaying
                                      ? _RadioStudioIconKind.pause
                                      : _RadioStudioIconKind.play,
                                  size: 28,
                                  color: primaryFg,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Siguiente emisora
                Opacity(
                  opacity: canSkip ? 1.0 : 0.36,
                  child: LiquidGlassIconButton(
                    size: 54,
                    enableHaptics: false,
                    tooltip: 'Siguiente emisora',
                    onTap: canSkip ? onNext : null,
                    customIcon: _RadioStudioIcon(
                      kind: _RadioStudioIconKind.skipNext,
                      size: 20.5,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),

                // 5. Favorito con tinte rubí Liquid Glass y rebote elástico
                AnimatedBuilder(
                  animation: heartPopAnimation,
                  builder: (context, child) {
                    final t = heartPopAnimation.value;
                    final popScale = t <= 0.0 || t >= 1.0
                        ? 1.0
                        : 1.0 + 0.22 * math.sin(t * math.pi);
                    return Transform.scale(scale: popScale, child: child);
                  },
                  child: LiquidGlassIconButton(
                    size: 44,
                    active: isFavorite,
                    tintOverride: isFavorite ? favTint : null,
                    enableHaptics: false,
                    tooltip: isFavorite
                        ? 'Quitar de favoritas'
                        : 'Guardar en favoritas',
                    onTap: onToggleFavorite,
                    customIcon: _RadioStudioIcon(
                      kind: isFavorite
                          ? _RadioStudioIconKind.heartFilled
                          : _RadioStudioIconKind.heart,
                      size: 19,
                      color: isFavorite
                          ? const Color(0xFFFB7185)
                          : AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Selector Rápido de Emisoras en Hoja Inferior Liquid Glass ──────────────────

class _QuickStationSwitcherSheet extends StatelessWidget {
  final List<radio_model.Radio> radios;
  final String activeId;
  final ValueChanged<radio_model.Radio> onSelect;

  const _QuickStationSwitcherSheet({
    required this.radios,
    required this.activeId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.66;

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: maxH),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                color: V5Colors.modalBg.withValues(alpha: 0.92),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(color: V5Colors.modalBorder),
              ),
              padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomSafe),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: V5Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  PivoteSheetHeader(
                    title: 'Emisoras',
                    subtitle: '${radios.length} disponibles para sintonizar',
                    icon: Icons.radio_rounded,
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const ClampingScrollPhysics(),
                      itemCount: radios.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final r = radios[index];
                        final isCurrent = r.id == activeId;
                        return ApplePressable(
                          scaleDownFactor: 0.98,
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => onSelect(r),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? V5Colors.violet500.withValues(alpha: 0.18)
                                  : V5Colors.sheetSurface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isCurrent
                                    ? V5Colors.violet400.withValues(alpha: 0.55)
                                    : V5Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: r.logoUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            cacheManager:
                                                ImageCacheHelper.logoCacheManager,
                                            imageUrl: r.logoUrl,
                                            fit: BoxFit.cover,
                                            memCacheWidth: 120,
                                            errorWidget: (_, __, ___) =>
                                                const ColoredBox(
                                              color: Color(0xFF1B1B26),
                                              child: Icon(
                                                Icons.radio_rounded,
                                                size: 18,
                                                color: V5Colors.textMuted,
                                              ),
                                            ),
                                          )
                                        : const ColoredBox(
                                            color: Color(0xFF1B1B26),
                                            child: Icon(
                                              Icons.radio_rounded,
                                              size: 18,
                                              color: V5Colors.textMuted,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: V5Typography.sans(
                                          fontSize: 14,
                                          fontWeight: isCurrent
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: V5Colors.white,
                                        ),
                                      ),
                                      if (r.frequency.trim().isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          r.frequency.trim(),
                                          style: V5Typography.mono(
                                            fontSize: 11.5,
                                            color: isCurrent
                                                ? V5Colors.violet200
                                                : V5Colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (isCurrent)
                                  const Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 19,
                                    color: V5Colors.violet300,
                                  ),
                              ],
                            ),
                          ),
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
    );
  }
}

// ── Iconografía Vectorial Geométrica Propia de Estudio de Audio ───────────────

enum _RadioStudioIconKind {
  play,
  pause,
  skipPrev,
  skipNext,
  heart,
  heartFilled,
  speakerOn,
  speakerOff,
  stationList,
  radioWave,
}

class _RadioStudioIcon extends StatelessWidget {
  final _RadioStudioIconKind kind;
  final double size;
  final Color color;

  const _RadioStudioIcon({
    super.key,
    required this.kind,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RadioStudioIconPainter(kind: kind, color: color),
      ),
    );
  }
}

class _RadioStudioIconPainter extends CustomPainter {
  final _RadioStudioIconKind kind;
  final Color color;

  const _RadioStudioIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (kind) {
      case _RadioStudioIconKind.play:
        final p = Path()
          ..moveTo(8.2 * s, 5.0 * s)
          ..lineTo(19.4 * s, 12.0 * s)
          ..lineTo(8.2 * s, 19.0 * s)
          ..close();
        canvas.drawPath(p, fillPaint);
        canvas.drawPath(
          p,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 * s
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true,
        );

      case _RadioStudioIconKind.pause:
        final r1 = RRect.fromRectAndRadius(
          Rect.fromLTWH(6.5 * s, 4.8 * s, 3.8 * s, 14.4 * s),
          Radius.circular(1.7 * s),
        );
        final r2 = RRect.fromRectAndRadius(
          Rect.fromLTWH(13.7 * s, 4.8 * s, 3.8 * s, 14.4 * s),
          Radius.circular(1.7 * s),
        );
        canvas.drawRRect(r1, fillPaint);
        canvas.drawRRect(r2, fillPaint);

      case _RadioStudioIconKind.skipPrev:
        final bar = RRect.fromRectAndRadius(
          Rect.fromLTWH(5.2 * s, 5.5 * s, 2.3 * s, 13.0 * s),
          Radius.circular(1.15 * s),
        );
        canvas.drawRRect(bar, fillPaint);
        final tri = Path()
          ..moveTo(18.4 * s, 5.8 * s)
          ..lineTo(9.4 * s, 12.0 * s)
          ..lineTo(18.4 * s, 18.2 * s)
          ..close();
        canvas.drawPath(tri, fillPaint);
        canvas.drawPath(
          tri,
          strokePaint..strokeWidth = 1.4 * s,
        );

      case _RadioStudioIconKind.skipNext:
        final bar = RRect.fromRectAndRadius(
          Rect.fromLTWH(16.5 * s, 5.5 * s, 2.3 * s, 13.0 * s),
          Radius.circular(1.15 * s),
        );
        canvas.drawRRect(bar, fillPaint);
        final tri = Path()
          ..moveTo(5.6 * s, 5.8 * s)
          ..lineTo(14.6 * s, 12.0 * s)
          ..lineTo(5.6 * s, 18.2 * s)
          ..close();
        canvas.drawPath(tri, fillPaint);
        canvas.drawPath(
          tri,
          strokePaint..strokeWidth = 1.4 * s,
        );

      case _RadioStudioIconKind.heart:
      case _RadioStudioIconKind.heartFilled:
        final heart = Path()
          ..moveTo(12.0 * s, 20.2 * s)
          ..cubicTo(12.0 * s, 20.2 * s, 3.5 * s, 14.8 * s, 3.5 * s, 8.9 * s)
          ..cubicTo(3.5 * s, 5.8 * s, 5.9 * s, 3.8 * s, 8.6 * s, 3.8 * s)
          ..cubicTo(10.3 * s, 3.8 * s, 11.4 * s, 4.7 * s, 12.0 * s, 5.9 * s)
          ..cubicTo(12.6 * s, 4.7 * s, 13.7 * s, 3.8 * s, 15.4 * s, 3.8 * s)
          ..cubicTo(18.1 * s, 3.8 * s, 20.5 * s, 5.8 * s, 20.5 * s, 8.9 * s)
          ..cubicTo(20.5 * s, 14.8 * s, 12.0 * s, 20.2 * s, 12.0 * s, 20.2 * s)
          ..close();
        if (kind == _RadioStudioIconKind.heartFilled) {
          canvas.drawPath(heart, fillPaint);
        } else {
          canvas.drawPath(heart, strokePaint);
        }

      case _RadioStudioIconKind.speakerOff:
        final spk = Path()
          ..moveTo(11 * s, 5.5 * s)
          ..lineTo(6.5 * s, 9.2 * s)
          ..lineTo(3.2 * s, 9.2 * s)
          ..lineTo(3.2 * s, 14.8 * s)
          ..lineTo(6.5 * s, 14.8 * s)
          ..lineTo(11 * s, 18.5 * s)
          ..close();
        canvas.drawPath(spk, strokePaint);
        canvas.drawLine(
          Offset(15.5 * s, 9.5 * s),
          Offset(20.5 * s, 14.5 * s),
          strokePaint,
        );
        canvas.drawLine(
          Offset(20.5 * s, 9.5 * s),
          Offset(15.5 * s, 14.5 * s),
          strokePaint,
        );

      case _RadioStudioIconKind.speakerOn:
        final spk = Path()
          ..moveTo(11 * s, 5.5 * s)
          ..lineTo(6.5 * s, 9.2 * s)
          ..lineTo(3.2 * s, 9.2 * s)
          ..lineTo(3.2 * s, 14.8 * s)
          ..lineTo(6.5 * s, 14.8 * s)
          ..lineTo(11 * s, 18.5 * s)
          ..close();
        canvas.drawPath(spk, strokePaint);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(11.5 * s, 12 * s), radius: 4.5 * s),
          -math.pi / 4,
          math.pi / 2,
          false,
          strokePaint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(11.5 * s, 12 * s), radius: 8.0 * s),
          -math.pi / 4,
          math.pi / 2,
          false,
          strokePaint,
        );

      case _RadioStudioIconKind.stationList:
        for (final y in [7.0, 12.0, 17.0]) {
          canvas.drawCircle(Offset(5.2 * s, y * s), 1.25 * s, fillPaint);
          canvas.drawLine(
            Offset(9.2 * s, y * s),
            Offset(19.5 * s, y * s),
            strokePaint,
          );
        }

      case _RadioStudioIconKind.radioWave:
        canvas.drawCircle(Offset(12 * s, 12 * s), 2.2 * s, fillPaint);
        for (final r in [5.6, 9.2]) {
          canvas.drawArc(
            Rect.fromCircle(center: Offset(12 * s, 12 * s), radius: r * s),
            -math.pi * 0.28,
            math.pi * 0.56,
            false,
            strokePaint,
          );
          canvas.drawArc(
            Rect.fromCircle(center: Offset(12 * s, 12 * s), radius: r * s),
            math.pi * 0.72,
            math.pi * 0.56,
            false,
            strokePaint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _RadioStudioIconPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
  }
}
