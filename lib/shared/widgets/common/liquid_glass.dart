import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';

/// Sistema de materiales **Liquid Glass** (inspirado en iOS 26 `swiftui-liquid-glass`
/// y `apple-motion-feel`) adaptado a la paleta cromática oficial de **Pivote v5.0**.
///
/// Características clave:
/// - Desenfoque óptico de fondo (`BackdropFilter`) contenido en `ClipRRect`/`ClipOval`.
/// - Borde especular diagonal (`LiquidGlassRimPainter`) con reflejo en las diagonales
///   (equivalente a `conic-gradient(from 200deg, ...)` de vidrio pulido) + luz interna superior.
/// - Respuesta táctil inmediata en `pointer-down` con efecto lente (escala + iluminación
///   especular progresiva) y retorno por resorte críticamente amortiguado.
/// - Soporte nativo de accesibilidad (`MediaQuery.disableAnimations`).
class LiquidGlassRimPainter extends CustomPainter {
  final double borderRadius;
  final bool isCircle;
  final bool isDark;
  final Color? tintColor;
  final double intensity;
  final double pressProgress;
  final double strokeWidth;

  const LiquidGlassRimPainter({
    this.borderRadius = 999,
    this.isCircle = false,
    required this.isDark,
    this.tintColor,
    this.intensity = 1.0,
    this.pressProgress = 0.0,
    this.strokeWidth = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final rect = Offset.zero & size;
    final inset = strokeWidth / 2;
    final strokeRect = rect.deflate(inset);
    if (strokeRect.width <= 0 || strokeRect.height <= 0) return;

    final boost = 1.0 + (pressProgress * 0.38);
    final baseWhite = isDark ? Colors.white : Colors.white;
    final peakAlpha =
        ((isDark ? 0.50 : 0.85) * intensity * boost).clamp(0.0, 1.0);
    final midAlpha =
        ((isDark ? 0.26 : 0.55) * intensity * boost).clamp(0.0, 1.0);
    final lowAlpha =
        ((isDark ? 0.06 : 0.22) * intensity * boost).clamp(0.0, 1.0);

    final Color peakColor = tintColor != null
        ? Color.lerp(baseWhite, tintColor!, isDark ? 0.28 : 0.18)!
            .withValues(alpha: peakAlpha)
        : baseWhite.withValues(alpha: peakAlpha);
    final Color midColor = tintColor != null
        ? Color.lerp(baseWhite, tintColor!, isDark ? 0.35 : 0.22)!
            .withValues(alpha: midAlpha)
        : baseWhite.withValues(alpha: midAlpha);
    final Color lowColor = tintColor != null
        ? tintColor!.withValues(alpha: (lowAlpha * 1.4).clamp(0.0, 1.0))
        : (isDark
            ? baseWhite.withValues(alpha: lowAlpha)
            : Colors.black.withValues(alpha: 0.07 * intensity));

    // Equivalente exacto al rim light especular diagonal de iOS 26 (from 200deg)
    const startAngle = 200.0 * math.pi / 180.0;
    final rimShader = ui.Gradient.sweep(
      rect.center,
      [
        peakColor,
        lowColor,
        midColor,
        lowColor,
        peakColor,
      ],
      const [0.0, 0.22, 0.50, 0.78, 1.0],
      TileMode.clamp,
      0.0,
      math.pi * 2,
      const GradientRotation(startAngle).transform(rect).storage,
    );

    final rimPaint = Paint()
      ..shader = rimShader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;

    // Luz interna superior suave (inset 0 1px 1px rgba(255,255,255,.26))
    final topHighlightAlpha =
        ((isDark ? 0.22 : 0.62) * intensity * boost).clamp(0.0, 1.0);
    final innerRect = strokeRect.deflate(0.65);
    final topHighlightPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(rect.center.dx, rect.top),
        Offset(rect.center.dx, rect.top + math.min(size.height * 0.42, 18.0)),
        [
          Colors.white.withValues(alpha: topHighlightAlpha),
          Colors.white.withValues(alpha: 0.0),
        ],
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..isAntiAlias = true;

    if (isCircle) {
      final radius = math.min(strokeRect.width, strokeRect.height) / 2;
      canvas.drawCircle(rect.center, radius, rimPaint);
      if (radius > 2) {
        canvas.drawCircle(rect.center, radius - 0.65, topHighlightPaint);
      }
    } else {
      final effectiveR = math.min(
        borderRadius,
        math.min(strokeRect.width, strokeRect.height) / 2,
      );
      final rrect =
          RRect.fromRectAndRadius(strokeRect, Radius.circular(effectiveR));
      canvas.drawRRect(rrect, rimPaint);
      if (innerRect.width > 2 && innerRect.height > 2) {
        final innerR = math.max(0.0, effectiveR - 0.65);
        canvas.drawRRect(
          RRect.fromRectAndRadius(innerRect, Radius.circular(innerR)),
          topHighlightPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant LiquidGlassRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isCircle != isCircle ||
        oldDelegate.isDark != isDark ||
        oldDelegate.tintColor != tintColor ||
        oldDelegate.intensity != intensity ||
        oldDelegate.pressProgress != pressProgress ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Superficie contenedora **Liquid Glass** reutilizable para cápsulas, barras y paneles.
class LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final double rimIntensity;
  final List<BoxShadow>? shadows;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 999,
    this.blurSigma = 24.0,
    this.tintColor,
    this.rimIntensity = 1.0,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = tintColor ?? AppTheme.accent(context);
    final radius = BorderRadius.circular(borderRadius);

    final List<Color> fillStops = tintColor != null
        ? (isDark
            ? [
                Color.lerp(const Color(0xFF28203B), tintColor!, 0.32)!
                    .withValues(alpha: 0.56),
                Color.lerp(const Color(0xFF100D19), tintColor!, 0.16)!
                    .withValues(alpha: 0.72),
              ]
            : [
                Color.lerp(Colors.white, tintColor!, 0.14)!
                    .withValues(alpha: 0.82),
                Color.lerp(Colors.white, tintColor!, 0.08)!
                    .withValues(alpha: 0.64),
              ])
        : (isDark
            ? const [
                Color(0x7829213D), // g1 translúcido obsidiana-amatista
                Color(0xA30E0B16), // g2 profundo translúcido
              ]
            : [
                Colors.white.withValues(alpha: 0.78),
                Colors.white.withValues(alpha: 0.56),
              ]);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.52 : 0.10),
                blurRadius: 28,
                spreadRadius: -8,
                offset: const Offset(0, 12),
              ),
              if (tintColor != null)
                BoxShadow(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.10),
                  blurRadius: 20,
                  spreadRadius: -6,
                  offset: const Offset(0, 4),
                ),
            ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: CustomPaint(
            foregroundPainter: LiquidGlassRimPainter(
              borderRadius: borderRadius,
              isDark: isDark,
              tintColor: tintColor,
              intensity: rimIntensity,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: fillStops,
                ),
              ),
              child: Padding(
                padding: padding ?? EdgeInsets.zero,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón circular **Liquid Glass** (iOS 26 Toolbar / Navigation Glass Button).
///
/// Redondo (`BoxShape.circle`), con desenfoque de fondo real, borde especular
/// diagonal y física interactiva de lente al presionar.
class LiquidGlassIconButton extends StatefulWidget {
  final IconData? icon;
  final Widget? customIcon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final bool active;
  final bool danger;
  final Color? tintOverride;
  final bool forceDarkGlass;
  final String? tooltip;
  final String? heroTag;
  final double blurSigma;
  final bool enableHaptics;

  const LiquidGlassIconButton({
    super.key,
    this.icon,
    this.customIcon,
    required this.onTap,
    this.size = 42,
    this.iconSize = 19.5,
    this.active = false,
    this.danger = false,
    this.tintOverride,
    this.forceDarkGlass = false,
    this.tooltip,
    this.heroTag,
    this.blurSigma = 20.0,
    this.enableHaptics = true,
  });

  @override
  State<LiquidGlassIconButton> createState() => _LiquidGlassIconButtonState();
}

class _LiquidGlassIconButtonState extends State<LiquidGlassIconButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressCtrl;
  late final Animation<double> _pressCurved;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _pressCurved = CurvedAnimation(
      parent: _pressCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: AppAnimations.appleSpringEase,
    );
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onTap == null) return;
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!disable) {
      _pressCtrl.forward();
    }
    if (widget.enableHaptics) {
      HapticFeedback.lightImpact();
    }
  }

  void _onTapEnd() {
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disable) {
      _pressCtrl.value = 0;
    } else {
      _pressCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.forceDarkGlass || AppTheme.isDark(context);
    final Color? effectiveTint = widget.tintOverride ??
        (widget.danger
            ? (isDark ? AppColors.darkDanger : AppTheme.danger(context))
            : (widget.active
                ? (isDark ? V5Colors.violet400 : AppTheme.accent(context))
                : null));

    final Color iconColor = widget.danger
        ? (isDark ? const Color(0xFFFF6B7A) : AppTheme.danger(context))
        : widget.active
            ? (isDark ? V5Colors.violet200 : AppTheme.accent(context))
            : (widget.forceDarkGlass
                ? Colors.white
                : AppTheme.textPrimary(context));

    Widget iconWidget = widget.customIcon ??
        Icon(
          widget.icon ?? Icons.circle,
          size: widget.iconSize,
          color: iconColor,
        );

    if (widget.heroTag != null) {
      iconWidget = Hero(tag: widget.heroTag!, child: iconWidget);
    }

    final Widget interactive = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null ? _onTapDown : null,
      onTapUp: widget.onTap != null ? (_) => _onTapEnd() : null,
      onTapCancel: widget.onTap != null ? _onTapEnd : null,
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _pressCurved,
        builder: (context, child) {
          final p = _pressCurved.value;
          final scale = 1.0 - (0.075 * p);

          final List<Color> gradientColors;
          if (effectiveTint != null) {
            gradientColors = isDark
                ? [
                    effectiveTint.withValues(alpha: 0.34 + 0.12 * p),
                    effectiveTint.withValues(alpha: 0.16 + 0.08 * p),
                  ]
                : [
                    Color.lerp(Colors.white, effectiveTint, 0.18)!
                        .withValues(alpha: 0.88),
                    Color.lerp(Colors.white, effectiveTint, 0.10)!
                        .withValues(alpha: 0.72),
                  ];
          } else {
            gradientColors = isDark
                ? [
                    Color.lerp(
                      const Color(0x7A2A223E),
                      const Color(0x9E3D315B),
                      p,
                    )!,
                    Color.lerp(
                      const Color(0xA60F0C18),
                      const Color(0xB8191428),
                      p,
                    )!,
                  ]
                : [
                    Colors.white.withValues(alpha: 0.82 + 0.10 * p),
                    Colors.white.withValues(alpha: 0.58 + 0.12 * p),
                  ];
          }

          return Transform.scale(
            scale: scale,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: isDark ? 0.42 : 0.08),
                    blurRadius: 16,
                    spreadRadius: -3,
                    offset: const Offset(0, 6),
                  ),
                  if (effectiveTint != null)
                    BoxShadow(
                      color: effectiveTint
                          .withValues(alpha: (isDark ? 0.28 : 0.14) + 0.12 * p),
                      blurRadius: 16,
                      spreadRadius: -3,
                    ),
                ],
              ),
              child: ClipOval(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: widget.blurSigma,
                    sigmaY: widget.blurSigma,
                  ),
                  child: CustomPaint(
                    foregroundPainter: LiquidGlassRimPainter(
                      isCircle: true,
                      isDark: isDark,
                      tintColor: effectiveTint,
                      pressProgress: p,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: gradientColors,
                        ),
                      ),
                      child: Center(child: child),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: iconWidget,
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: interactive);
    }
    return interactive;
  }
}

/// Botón cápsula (`pill` `999px`) **Liquid Glass** para acciones rápidas,
/// controles de reproductor y píldoras interactivas.
class LiquidGlassPillButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double? height;
  final Color? tintColor;
  final bool active;
  final bool forceDarkGlass;
  final double blurSigma;
  final String? tooltip;
  final bool enableHaptics;

  const LiquidGlassPillButton({
    super.key,
    required this.child,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    this.height,
    this.tintColor,
    this.active = false,
    this.forceDarkGlass = false,
    this.blurSigma = 20.0,
    this.tooltip,
    this.enableHaptics = true,
  });

  @override
  State<LiquidGlassPillButton> createState() => _LiquidGlassPillButtonState();
}

class _LiquidGlassPillButtonState extends State<LiquidGlassPillButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressCtrl;
  late final Animation<double> _pressCurved;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _pressCurved = CurvedAnimation(
      parent: _pressCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: AppAnimations.appleSpringEase,
    );
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onTap == null) return;
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!disable) {
      _pressCtrl.forward();
    }
    if (widget.enableHaptics) {
      HapticFeedback.lightImpact();
    }
  }

  void _onTapEnd() {
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disable) {
      _pressCtrl.value = 0;
    } else {
      _pressCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.forceDarkGlass || AppTheme.isDark(context);
    final Color? effectiveTint = widget.tintColor ??
        (widget.active
            ? (isDark ? V5Colors.violet400 : AppTheme.accent(context))
            : null);
    final radius = BorderRadius.circular(999);

    final Widget pill = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null ? _onTapDown : null,
      onTapUp: widget.onTap != null ? (_) => _onTapEnd() : null,
      onTapCancel: widget.onTap != null ? _onTapEnd : null,
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _pressCurved,
        builder: (context, child) {
          final p = _pressCurved.value;
          final scale = 1.0 - (0.048 * p);

          final List<Color> gradientColors;
          if (effectiveTint != null) {
            gradientColors = isDark
                ? [
                    effectiveTint.withValues(
                      alpha: (widget.active ? 0.34 : 0.22) + 0.10 * p,
                    ),
                    effectiveTint.withValues(
                      alpha: (widget.active ? 0.16 : 0.10) + 0.08 * p,
                    ),
                  ]
                : [
                    Color.lerp(
                      Colors.white,
                      effectiveTint,
                      widget.active ? 0.20 : 0.12,
                    )!
                        .withValues(alpha: 0.88),
                    Color.lerp(
                      Colors.white,
                      effectiveTint,
                      widget.active ? 0.12 : 0.06,
                    )!
                        .withValues(alpha: 0.72),
                  ];
          } else {
            gradientColors = isDark
                ? [
                    Color.lerp(
                      const Color(0x7828203B),
                      const Color(0x9C3A2E56),
                      p,
                    )!,
                    Color.lerp(
                      const Color(0xA60E0B16),
                      const Color(0xBA181326),
                      p,
                    )!,
                  ]
                : [
                    Colors.white.withValues(alpha: 0.82 + 0.10 * p),
                    Colors.white.withValues(alpha: 0.58 + 0.10 * p),
                  ];
          }

          return Transform.scale(
            scale: scale,
            child: Container(
              height: widget.height,
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: isDark ? 0.40 : 0.07),
                    blurRadius: 16,
                    spreadRadius: -4,
                    offset: const Offset(0, 6),
                  ),
                  if (effectiveTint != null && widget.active)
                    BoxShadow(
                      color: effectiveTint
                          .withValues(alpha: (isDark ? 0.26 : 0.12) + 0.10 * p),
                      blurRadius: 16,
                      spreadRadius: -4,
                    ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: widget.blurSigma,
                    sigmaY: widget.blurSigma,
                  ),
                  child: CustomPaint(
                    foregroundPainter: LiquidGlassRimPainter(
                      borderRadius: 999,
                      isDark: isDark,
                      tintColor: effectiveTint,
                      pressProgress: p,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: gradientColors,
                        ),
                      ),
                      child: Padding(
                        padding: widget.padding,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

/// Efecto de borde de desplazamiento suave estilo iOS 26 (`.scrollEdgeEffectStyle(.soft)`).
///
/// Difumina y funde progresivamente el contenido bajo la barra de navegación
/// flotante sin interceptar toques (`IgnorePointer`).
class LiquidGlassScrollEdge extends StatelessWidget {
  final double height;

  const LiquidGlassScrollEdge({
    super.key,
    this.height = 122,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final bg = isDark ? V5Colors.canvas : AppTheme.bg(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final totalHeight = height + bottomInset;

    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          height: totalHeight,
          width: double.infinity,
          child: ShaderMask(
            shaderCallback: (bounds) {
              return const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black,
                  Color(0x99000000),
                  Colors.transparent,
                ],
                stops: [0.0, 0.42, 1.0],
              ).createShader(bounds);
            },
            blendMode: BlendMode.dstIn,
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        bg.withValues(alpha: isDark ? 0.90 : 0.88),
                        bg.withValues(alpha: isDark ? 0.45 : 0.42),
                        bg.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.48, 1.0],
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
