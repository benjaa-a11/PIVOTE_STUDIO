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
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Reproductor de Radio — **Pivote v5.0**.
///
/// Diseño limpio de estudio: portada única centrada con esquinas redondeadas
/// (sin marcos ni capas superpuestas), textos editoriales alineados a la
/// izquierda, sin pastillas de estado ruidosas y controles táctiles con
/// iconografía vectorial geométrica propia.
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
  String? _lastShownError;
  int _slideDirection = 1;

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
    final isDark = AppTheme.isDark(context);

    final activeRadio = radioProvider.radios.firstWhere(
      (r) => r.id == (audioManager.currentRadio?.id ?? widget.radio.id),
      orElse: () => audioManager.currentRadio ?? widget.radio,
    );

    final isPlaying = audioManager.isPlaying;
    final isLoading = audioManager.isLoading;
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
              math.max(22.0, hPad + 4),
              10,
              math.max(22.0, hPad + 4),
              22,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Barra superior minimalista v5.0 ──
                Row(
                  children: [
                    ApplePressable(
                      scaleDownFactor: 0.93,
                      borderRadius: BorderRadius.circular(13),
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xCC12121A)
                              : AppTheme.surface1(context),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.11)
                                : AppTheme.border(context),
                          ),
                        ),
                        child: V5VectorIcon(
                          kind: V5IconKind.chevronDown,
                          size: 19,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: (isDark ? V5Colors.white : Colors.black)
                            .withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(width: 42),
                  ],
                ),

                // ── Escenario principal adaptable con soporte de swipe ──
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
                            .clamp(176.0, 296.0);
                        final isCompactHeight = constraints.maxHeight < 430;

                        return Column(
                          children: [
                            const Spacer(flex: 3),

                            // ── 1. Logo limpio en el centro (Cero capas extra, esquinas redondeadas) ──
                            Center(
                              child: _CleanRadioArtwork(
                                radio: activeRadio,
                                size: logoSize,
                                isPlaying: isPlaying,
                              ),
                            ),

                            const Spacer(flex: 3),

                            // ── 2. Textos alineados a la izquierda + Acción de Favorito ──
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 240),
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
                                              0.05 * _slideDirection,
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
                                                isCompactHeight ? 21 : 24,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.65,
                                            height: 1.18,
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
                                ApplePressable(
                                  scaleDownFactor: 0.90,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  onTap: () {
                                    unawaited(HapticFeedback.lightImpact());
                                    radioProvider.toggleFavorite(activeRadio);
                                  },
                                  child: AnimatedContainer(
                                    duration: V5Motion.hover,
                                    width: 44,
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isFav
                                          ? const Color(0xFFF43F5E)
                                              .withValues(alpha: 0.15)
                                          : (isDark
                                              ? const Color(0xFF13131C)
                                              : AppTheme.surface1(context)),
                                      border: Border.all(
                                        color: isFav
                                            ? const Color(0xFFF43F5E)
                                                .withValues(alpha: 0.42)
                                            : (isDark
                                                ? V5Colors.white
                                                    .withValues(alpha: 0.10)
                                                : AppTheme.border(context)),
                                      ),
                                    ),
                                    child: _RadioStudioIcon(
                                      kind: isFav
                                          ? _RadioStudioIconKind.heartFilled
                                          : _RadioStudioIconKind.heart,
                                      size: 19,
                                      color: isFav
                                          ? const Color(0xFFFB7185)
                                          : AppTheme.textSecondary(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            SizedBox(height: isCompactHeight ? 20 : 28),

                            // ── 3. Botonera de Transporte Ejecutiva v5.0 ──
                            _V5RadioTransportBar(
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

                            SizedBox(height: isCompactHeight ? 18 : 26),

                            // ── 4. Control Deslizante Fino de Volumen ──
                            _V5VolumeBar(audioManager: audioManager),

                            const Spacer(flex: 1),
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

// ── Portada Única sin Capas Extra y con Esquinas Redondeadas ──────────────────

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
    final cornerRadius = (size * 0.115).clamp(22.0, 32.0);

    Widget fallbackArtwork() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF13131C) : AppTheme.surface2(context),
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
      scale: isPlaying ? 1.0 : 0.94,
      duration: const Duration(milliseconds: 340),
      curve: V5Motion.springOut,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(cornerRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.62 : 0.14),
              blurRadius: 38,
              spreadRadius: -6,
              offset: const Offset(0, 20),
            ),
            if (isPlaying && isDark)
              BoxShadow(
                color: V5Colors.violet500.withValues(alpha: 0.20),
                blurRadius: 34,
                spreadRadius: -8,
                offset: const Offset(0, 8),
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
    );
  }
}

// ── Controles de Transporte de Estudio (Pivote v5.0) ──────────────────────────

class _V5RadioTransportBar extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool canSkip;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToggle;

  const _V5RadioTransportBar({
    required this.isPlaying,
    required this.isLoading,
    required this.canSkip,
    required this.onPrev,
    required this.onNext,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final primaryBg = isDark ? V5Colors.white : AppTheme.accent(context);
    final primaryFg = isDark ? V5Colors.ctaText : Colors.white;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _V5SecondaryTransportButton(
          iconKind: _RadioStudioIconKind.skipPrev,
          enabled: canSkip,
          tooltip: 'Emisora anterior',
          onTap: onPrev,
        ),
        const SizedBox(width: 28),
        ApplePressable(
          scaleDownFactor: 0.92,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: isLoading ? null : onToggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 74,
            height: 74,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primaryBg,
              boxShadow: [
                BoxShadow(
                  color: (isDark ? V5Colors.violet500 : primaryBg)
                      .withValues(alpha: isPlaying ? 0.30 : 0.14),
                  blurRadius: 26,
                  spreadRadius: -4,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: Tween<double>(begin: 0.80, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: isLoading
                  ? V5Spinner(
                      key: const ValueKey('loading'),
                      size: 24,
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
        const SizedBox(width: 28),
        _V5SecondaryTransportButton(
          iconKind: _RadioStudioIconKind.skipNext,
          enabled: canSkip,
          tooltip: 'Siguiente emisora',
          onTap: onNext,
        ),
      ],
    );
  }
}

class _V5SecondaryTransportButton extends StatelessWidget {
  final _RadioStudioIconKind iconKind;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;

  const _V5SecondaryTransportButton({
    required this.iconKind,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.34,
        child: ApplePressable(
          scaleDownFactor: 0.91,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: enabled ? onTap : null,
          child: Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? const Color(0xFF13131C)
                  : AppTheme.surface1(context),
              border: Border.all(
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.11)
                    : AppTheme.border(context),
              ),
            ),
            child: _RadioStudioIcon(
              kind: iconKind,
              size: 21,
              color: AppTheme.textPrimary(context),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Control Fino de Volumen con Iconografía Vectorial ─────────────────────────

class _V5VolumeBar extends StatelessWidget {
  final AudioManager audioManager;

  const _V5VolumeBar({required this.audioManager});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final vol = audioManager.volume.clamp(0.0, 1.0);
    final activeTrack = isDark ? V5Colors.white : AppTheme.accent(context);
    final inactiveTrack = isDark
        ? V5Colors.white.withValues(alpha: 0.14)
        : AppTheme.border(context);

    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            unawaited(audioManager.setVolume(0.0));
          },
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: _RadioStudioIcon(
              kind: vol <= 0.01
                  ? _RadioStudioIconKind.volumeMute
                  : _RadioStudioIconKind.volumeLow,
              size: 17,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4.0,
              activeTrackColor: activeTrack,
              inactiveTrackColor: inactiveTrack,
              thumbColor: activeTrack,
              overlayColor: activeTrack.withValues(alpha: 0.14),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14.0),
            ),
            child: Slider(
              value: vol,
              onChanged: (v) => unawaited(audioManager.setVolume(v)),
            ),
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            unawaited(audioManager.setVolume(1.0));
          },
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: _RadioStudioIcon(
              kind: _RadioStudioIconKind.volumeHigh,
              size: 17,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ),
      ],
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
  volumeMute,
  volumeLow,
  volumeHigh,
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
        // Triángulo ópticamente centrado con vértices suavizados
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
          ..cubicTo(
            12.0 * s,
            20.2 * s,
            3.5 * s,
            14.8 * s,
            3.5 * s,
            8.9 * s,
          )
          ..cubicTo(
            3.5 * s,
            5.8 * s,
            5.9 * s,
            3.8 * s,
            8.6 * s,
            3.8 * s,
          )
          ..cubicTo(
            10.3 * s,
            3.8 * s,
            11.4 * s,
            4.7 * s,
            12.0 * s,
            5.9 * s,
          )
          ..cubicTo(
            12.6 * s,
            4.7 * s,
            13.7 * s,
            3.8 * s,
            15.4 * s,
            3.8 * s,
          )
          ..cubicTo(
            18.1 * s,
            3.8 * s,
            20.5 * s,
            5.8 * s,
            20.5 * s,
            8.9 * s,
          )
          ..cubicTo(
            20.5 * s,
            14.8 * s,
            12.0 * s,
            20.2 * s,
            12.0 * s,
            20.2 * s,
          )
          ..close();
        if (kind == _RadioStudioIconKind.heartFilled) {
          canvas.drawPath(heart, fillPaint);
        } else {
          canvas.drawPath(heart, strokePaint);
        }

      case _RadioStudioIconKind.volumeMute:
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

      case _RadioStudioIconKind.volumeLow:
        final spk = Path()
          ..moveTo(11.5 * s, 5.5 * s)
          ..lineTo(7.0 * s, 9.2 * s)
          ..lineTo(3.8 * s, 9.2 * s)
          ..lineTo(3.8 * s, 14.8 * s)
          ..lineTo(7.0 * s, 14.8 * s)
          ..lineTo(11.5 * s, 18.5 * s)
          ..close();
        canvas.drawPath(spk, strokePaint);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(12 * s, 12 * s), radius: 4.5 * s),
          -math.pi / 4,
          math.pi / 2,
          false,
          strokePaint,
        );

      case _RadioStudioIconKind.volumeHigh:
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
          Rect.fromCircle(center: Offset(11.5 * s, 12 * s), radius: 8.2 * s),
          -math.pi / 4,
          math.pi / 2,
          false,
          strokePaint,
        );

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
