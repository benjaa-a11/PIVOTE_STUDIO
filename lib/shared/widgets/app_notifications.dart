import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/dialog_styles.dart';

/// Sistema de notificaciones Toast flotantes de Pivote.
///
/// Diseño editorial en cristal esmerilado anclado en el borde superior seguro:
/// - Entrada/salida con resorte suave (slide + scale + fade)
/// - Barra de progreso animada sincronizada con el tiempo restante (se pausa al mantener presionado)
/// - Deslizamiento vertical fluido con seguimiento del dedo para descartar
/// - Respuesta háptica diferenciada según severidad
class AppNotifications {
  static OverlayEntry? _activeEntry;

  static void showSuccess(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    showSnackBar(
      context: context,
      message: message,
      title: title,
      type: AppDialogType.success,
      duration: duration,
    );
  }

  static void showError(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3600),
  }) {
    showSnackBar(
      context: context,
      message: message,
      title: title,
      type: AppDialogType.error,
      duration: duration,
    );
  }

  static void showWarning(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3200),
  }) {
    showSnackBar(
      context: context,
      message: message,
      title: title,
      type: AppDialogType.warning,
      duration: duration,
    );
  }

  static void showInfo(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 2600),
  }) {
    showSnackBar(
      context: context,
      message: message,
      title: title,
      type: AppDialogType.info,
      duration: duration,
    );
  }

  static void dismiss() {
    try {
      _activeEntry?.remove();
    } catch (_) {}
    _activeEntry = null;
  }

  static void _triggerHaptic(AppDialogType type) {
    switch (type) {
      case AppDialogType.success:
        unawaited(HapticFeedback.lightImpact());
        break;
      case AppDialogType.error:
        unawaited(HapticFeedback.heavyImpact());
        break;
      case AppDialogType.warning:
        unawaited(HapticFeedback.mediumImpact());
        break;
      case AppDialogType.info:
        unawaited(HapticFeedback.selectionClick());
        break;
    }
  }

  static String _defaultBadgeLabel(AppDialogType type) {
    switch (type) {
      case AppDialogType.success:
        return 'LISTO';
      case AppDialogType.error:
        return 'ERROR';
      case AppDialogType.warning:
        return 'AVISO';
      case AppDialogType.info:
        return 'INFO';
    }
  }

  static void showSnackBar({
    required BuildContext context,
    required String message,
    String? title,
    AppDialogType type = AppDialogType.info,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      // Fallback seguro si no existe Overlay (ej. tests aislados).
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message), duration: duration),
      );
      return;
    }

    dismiss();
    _triggerHaptic(type);

    final isDark = AppTheme.isDark(context);
    final accentColor = DialogStyles.getIconColor(type, isDark);
    final iconData = DialogStyles.getIcon(type);
    final badgeLabel = (title != null && title.trim().isNotEmpty)
        ? title.trim().toUpperCase()
        : _defaultBadgeLabel(type);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) => _FloatingGlassToast(
        message: message,
        badgeLabel: badgeLabel,
        accentColor: accentColor,
        icon: iconData,
        duration: duration,
        onDismissed: () {
          if (_activeEntry == entry) {
            dismiss();
          } else {
            try {
              entry.remove();
            } catch (_) {}
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _FloatingGlassToast extends StatefulWidget {
  final String message;
  final String badgeLabel;
  final Color accentColor;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDismissed;

  const _FloatingGlassToast({
    required this.message,
    required this.badgeLabel,
    required this.accentColor,
    required this.icon,
    required this.duration,
    required this.onDismissed,
  });

  @override
  State<_FloatingGlassToast> createState() => _FloatingGlassToastState();
}

class _FloatingGlassToastState extends State<_FloatingGlassToast>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _progressController;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<double> _iconPop;

  double _dragOffsetY = 0.0;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 210),
    );

    _slide = Tween<Offset>(
      begin: const Offset(0, -0.55),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    ));

    _fade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );

    _scale = Tween<double>(begin: 0.92, end: 1.0).animate(CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _iconPop = Tween<double>(begin: 0.65, end: 1.0).animate(CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.15, 0.95, curve: Curves.easeOutBack),
    ));

    _progressController = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          unawaited(_dismiss());
        }
      });

    _entryController.forward();
    _progressController.forward();
  }

  Future<void> _dismiss() async {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _progressController.stop();
    await _entryController.reverse();
    if (mounted) widget.onDismissed();
  }

  void _pauseTimer() {
    if (!_dismissing && _progressController.isAnimating) {
      _progressController.stop();
    }
  }

  void _resumeTimer() {
    if (!_dismissing &&
        !_progressController.isAnimating &&
        _progressController.value < 1.0) {
      _progressController.forward();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final hPad = AppResponsive.horizontalPadding(context);

    return Positioned(
      top: topPad + 10,
      left: hPad,
      right: hPad,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: AnimatedContainer(
                  duration: _dragOffsetY == 0
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(0, _dragOffsetY, 0),
                  child: GestureDetector(
                    onTapDown: (_) => _pauseTimer(),
                    onTapUp: (_) => _resumeTimer(),
                    onTapCancel: _resumeTimer,
                    onTap: _dismiss,
                    onVerticalDragStart: (_) => _pauseTimer(),
                    onVerticalDragUpdate: (details) {
                      setState(() {
                        _dragOffsetY =
                            (_dragOffsetY + details.delta.dy).clamp(-64.0, 12.0);
                      });
                    },
                    onVerticalDragEnd: (details) {
                      final vy = details.primaryVelocity ?? 0;
                      if (_dragOffsetY < -18 || vy < -240) {
                        unawaited(_dismiss());
                      } else {
                        setState(() => _dragOffsetY = 0);
                        _resumeTimer();
                      }
                    },
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.54 : 0.14),
                              blurRadius: 30,
                              spreadRadius: -6,
                              offset: const Offset(0, 14),
                            ),
                            BoxShadow(
                              color: widget.accentColor
                                  .withValues(alpha: isDark ? 0.18 : 0.10),
                              blurRadius: 22,
                              spreadRadius: -4,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkBg1.withValues(alpha: 0.92)
                                    : AppColors.lightBg1.withValues(alpha: 0.96),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                border: Border.all(
                                  color: widget.accentColor
                                      .withValues(alpha: isDark ? 0.34 : 0.26),
                                  width: 1.0,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  // Difuminación radial izquierda sutil
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: RadialGradient(
                                            center: const Alignment(-0.92, 0.0),
                                            radius: 1.15,
                                            colors: [
                                              widget.accentColor.withValues(
                                                alpha: isDark ? 0.20 : 0.11,
                                              ),
                                              widget.accentColor
                                                  .withValues(alpha: 0.0),
                                            ],
                                            stops: const [0.0, 0.72],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          13,
                                          11,
                                          12,
                                          11,
                                        ),
                                        child: Row(
                                          children: [
                                            ScaleTransition(
                                              scale: _iconPop,
                                              child: Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                  color: widget.accentColor
                                                      .withValues(alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    AppRadius.sm,
                                                  ),
                                                  border: Border.all(
                                                    color: widget.accentColor
                                                        .withValues(alpha: 0.32),
                                                  ),
                                                ),
                                                alignment: Alignment.center,
                                                child: Icon(
                                                  widget.icon,
                                                  color: widget.accentColor,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    widget.badgeLabel,
                                                    style: AppFont.mono(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.9,
                                                      color: widget.accentColor,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 1.5),
                                                  Text(
                                                    widget.message,
                                                    maxLines: 3,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppFont.primary(
                                                      fontSize: 13.4,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          AppTheme.textPrimary(
                                                        context,
                                                      ),
                                                      height: 1.3,
                                                      letterSpacing: -0.15,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                color: AppTheme.surface2(context)
                                                    .withValues(alpha: 0.7),
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: Icon(
                                                Icons.close_rounded,
                                                size: 14,
                                                color: AppTheme.textTertiary(
                                                  context,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      // Barra fina de cuenta regresiva
                                      AnimatedBuilder(
                                        animation: _progressController,
                                        builder: (context, _) {
                                          final remaining =
                                              (1.0 - _progressController.value)
                                                  .clamp(0.0, 1.0);
                                          return Align(
                                            alignment: Alignment.centerLeft,
                                            child: FractionallySizedBox(
                                              widthFactor: remaining,
                                              child: Container(
                                                height: 2.2,
                                                color: widget.accentColor
                                                    .withValues(alpha: 0.75),
                                              ),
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
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
