import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Sistema de Diseño Escalable — **Pivote v5.0**.
///
/// Base cromática, tipográfica (`Inter` + `JetBrains Mono`), atmosférica,
/// iconográfica y de notificaciones flotantes diseñada para escalar a todas
/// las pantallas de la versión 5.0 manteniendo precisión visual absoluta.
class V5Colors {
  V5Colors._();

  // ── Lienzos y superficies oscuras (Obsidiana pura) ─────────────────────────
  static const Color canvas = Color(0xFF000000);
  static const Color obsidian = Color(0xFF050505);
  static const Color modalBg = Color(0xFF0E0E12);
  static const Color toastBg = Color(0xF2141419); // ~95%
  static const Color fieldBg = Color(0xFF121215);
  static const Color fieldHover = Color(0xFF16161A);
  static const Color fieldFocus = Color(0xFF141419);
  static const Color checkboxHoverBg = Color(0xFF18181F);

  // ── Bordes translúcidos de precisión ───────────────────────────────────────
  static const Color fieldBorder = Color(0x17FFFFFF); // rgba(255,255,255,0.09)
  static const Color fieldBorderHover = Color(0x26FFFFFF); // rgba(255,255,255,0.15)
  static const Color modalBorder = Color(0x1FFFFFFF); // rgba(255,255,255,0.12)
  static const Color subtleDivider = Color(0x14FFFFFF); // rgba(255,255,255,0.08)
  static const Color gradientLine = Color(0x24FFFFFF); // rgba(255,255,255,0.14)
  static const Color checkboxBorder = Color(0x33FFFFFF); // rgba(255,255,255,0.20)

  // ── Jerarquía tipográfica sobre oscuro ─────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color textLabel = Color(0xF2FFFFFF); // white/95
  static const Color textSubtitle = Color(0xB8FFFFFF); // white/72
  static const Color textModalBody = Color(0xFFB4B4BE);
  static const Color textCheckbox = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF8E8E93);
  static const Color placeholder = Color(0xFF63636E);
  static const Color placeholderMono = Color(0xFF5A5A68);
  static const Color dotInactive = Color(0xFF52525B);

  // ── Atmósfera y acento violeta característico de v5.0 ──────────────────────
  static const Color violet300 = Color(0xFFD8B4FE);
  static const Color violet200 = Color(0xFFE9D5FF);
  static const Color violet400 = Color(0xFFC084FC);
  static const Color violet500 = Color(0xFFA855F7);
  static const Color violet600 = Color(0xFF9333EA);
  static const Color violet700 = Color(0xFF7E22CE);
  static const Color violet900 = Color(0xFF4C1D95);

  static const Color focusBorder = Color(0xC7A855F7); // rgba(168,85,247,0.78)
  static const Color focusRing = Color(0x33A855F7); // rgba(168,85,247,0.20)

  // ── Estados semánticos (Esmeralda, Coral, Ámbar) ───────────────────────────
  static const Color emerald300 = Color(0xFF6EE7B7);
  static const Color emerald400 = Color(0xFF34D399);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color validBorder = Color(0x8C34D399); // rgba(52,211,153,0.55)
  static const Color validRing = Color(0x2110B981); // rgba(16,185,129,0.13)
  static const Color validBadgeBg = Color(0x2610B981); // emerald-500/15
  static const Color validBadgeBorder = Color(0x4D34D399); // emerald-400/30

  static const Color error400 = Color(0xFFF87171);
  static const Color error500 = Color(0xFFEF4444);
  static const Color errorBorder = Color(0xC7F87171); // rgba(248,113,113,0.78)
  static const Color errorRing = Color(0x29EF4444); // rgba(239,68,68,0.16)

  static const Color amber400 = Color(0xFFFBBF24);

  // ── Botón primario CTA de alto contraste ───────────────────────────────────
  static const Color ctaBg = Color(0xFFFFFFFF);
  static const Color ctaBgHover = Color(0xFFE5E5E5);
  static const Color ctaText = Color(0xFF000000);
}

/// Tipografías oficiales de Pivote v5.0:
/// - `Inter` para interfaz, formularios, títulos y textos legales.
/// - `JetBrains Mono` para códigos de acceso e identificadores técnicos.
class V5Typography {
  V5Typography._();

  static TextStyle sans({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color color = V5Colors.white,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    Color? decorationColor,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      decoration: decoration,
      decorationColor: decorationColor,
    );
  }

  static TextStyle mono({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    Color color = V5Colors.white,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
  }
}

/// Curvas y duraciones calibradas de Pivote v5.0 (`cubic-bezier(0.16, 1, 0.3, 1)`).
class V5Motion {
  V5Motion._();

  static const Curve springOut = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Duration hover = Duration(milliseconds: 180);
  static const Duration modalIn = Duration(milliseconds: 220);
  static const Duration toastIn = Duration(milliseconds: 240);
  static const Duration shake = Duration(milliseconds: 260);
  static const Duration viewEnter = Duration(milliseconds: 280);
}

/// Fondo atmosférico negro puro con el doble resplandor elíptico violeta superior.
///
/// Reproduce con fidelidad matemática los dos `radial-gradient(ellipse ...)` del
/// diseño base y se adapta a cualquier resolución móvil, tablet o escritorio.
class V5AtmosphereBackdrop extends StatelessWidget {
  final Widget child;
  final Color? primaryGlowOverride;

  const V5AtmosphereBackdrop({
    super.key,
    required this.child,
    this.primaryGlowOverride,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _V5AtmospherePainter(
        primaryGlowOverride: primaryGlowOverride,
      ),
      child: child,
    );
  }
}

class _V5AtmospherePainter extends CustomPainter {
  final Color? primaryGlowOverride;

  const _V5AtmospherePainter({this.primaryGlowOverride});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = V5Colors.canvas);

    if (size.width <= 0 || size.height <= 0) return;

    final basePrimary = primaryGlowOverride;

    // 1. Elipse principal: 85% ancho x 44% alto centrada en (50%, -10%)
    _drawEllipticalRadialGradient(
      canvas: canvas,
      bounds: rect,
      center: Offset(size.width * 0.50, -size.height * 0.10),
      rx: size.width * 0.85,
      ry: math.max(size.height * 0.44, 280.0),
      colors: basePrimary != null
          ? [
              basePrimary.withValues(alpha: 0.58),
              basePrimary.withValues(alpha: 0.28),
              basePrimary.withValues(alpha: 0.10),
              const Color(0x00000000),
            ]
          : const [
              Color(0xB8A855F7), // rgba(168, 85, 247, 0.72)
              Color(0x6B7E22CE), // rgba(126, 34, 206, 0.42)
              Color(0x294C1D95), // rgba(76, 29, 149, 0.16)
              Color(0x00000000),
            ],
      stops: const [0.0, 0.32, 0.58, 0.82],
    );

    // 2. Elipse núcleo luminoso: 50% ancho x 24% alto centrada en (50%, -6%)
    _drawEllipticalRadialGradient(
      canvas: canvas,
      bounds: rect,
      center: Offset(size.width * 0.50, -size.height * 0.06),
      rx: size.width * 0.50,
      ry: math.max(size.height * 0.24, 160.0),
      colors: basePrimary != null
          ? [
              basePrimary.withValues(alpha: 0.38),
              const Color(0x00000000),
            ]
          : const [
              Color(0x73C084FC), // rgba(192, 132, 252, 0.45)
              Color(0x007E22CE), // rgba(126, 34, 206, 0.0)
            ],
      stops: const [0.0, 0.70],
    );
  }

  void _drawEllipticalRadialGradient({
    required Canvas canvas,
    required Rect bounds,
    required Offset center,
    required double rx,
    required double ry,
    required List<Color> colors,
    required List<double> stops,
  }) {
    if (rx <= 0 || ry <= 0) return;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(rx, ry);

    final unitRect = Rect.fromLTRB(
      (bounds.left - center.dx) / rx,
      (bounds.top - center.dy) / ry,
      (bounds.right - center.dx) / rx,
      (bounds.bottom - center.dy) / ry,
    );

    final shader = ui.Gradient.radial(
      Offset.zero,
      1.0,
      colors,
      stops,
      TileMode.clamp,
    );

    canvas.drawRect(unitRect, Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _V5AtmospherePainter oldDelegate) {
    return oldDelegate.primaryGlowOverride != primaryGlowOverride;
  }
}

/// Logotipo minimalista de **Pivote v5.0** con halo violeta difuso.
class V5BrandHeader extends StatelessWidget {
  const V5BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x73A855F7), // rgba(168,85,247,0.45)
                blurRadius: 16,
                spreadRadius: 0,
              ),
            ],
          ),
          child: const CustomPaint(
            size: Size(26, 26),
            painter: _PivoteRingLogoPainter(),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Pivote',
          style: V5Typography.sans(
            fontSize: 21,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.525, // -0.025em
            color: V5Colors.white,
          ),
        ),
      ],
    );
  }
}

class _PivoteRingLogoPainter extends CustomPainter {
  const _PivoteRingLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final paint = Paint()
      ..color = V5Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4 * scale
      ..isAntiAlias = true;

    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      8.2 * scale,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Iconografía Vectorial Fina de Pivote v5.0 ───────────────────────────────

enum V5IconKind {
  eye,
  eyeOff,
  check,
  close,
  alertCircle,
  infoCircle,
  clock,
  lock,
  devices,
  shield,
  arrowRight,
}

/// Iconos vectoriales dibujados por trazado geométrico limpio (`stroke-linecap: round`,
/// `stroke-linejoin: round`) para igualar la estética de línea fina moderna.
class V5VectorIcon extends StatelessWidget {
  final V5IconKind kind;
  final double size;
  final Color color;
  final double strokeWidth;

  const V5VectorIcon({
    super.key,
    required this.kind,
    this.size = 18,
    this.color = V5Colors.white,
    this.strokeWidth = 1.8,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _V5VectorIconPainter(
          kind: kind,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _V5VectorIconPainter extends CustomPainter {
  final V5IconKind kind;
  final Color color;
  final double strokeWidth;

  const _V5VectorIconPainter({
    required this.kind,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (kind) {
      case V5IconKind.eye:
        final path = Path()
          ..moveTo(1.5 * s, 12 * s)
          ..cubicTo(4.8 * s, 5.5 * s, 19.2 * s, 5.5 * s, 22.5 * s, 12 * s)
          ..cubicTo(19.2 * s, 18.5 * s, 4.8 * s, 18.5 * s, 1.5 * s, 12 * s)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawCircle(Offset(12 * s, 12 * s), 3.0 * s, p);

      case V5IconKind.eyeOff:
        final upper = Path()
          ..moveTo(9.9 * s, 4.24 * s)
          ..cubicTo(10.6 * s, 4.08 * s, 11.3 * s, 4.0 * s, 12.0 * s, 4.0 * s)
          ..cubicTo(18.5 * s, 4.0 * s, 22.5 * s, 12.0 * s, 22.5 * s, 12.0 * s)
          ..cubicTo(21.8 * s, 13.3 * s, 20.9 * s, 14.5 * s, 19.8 * s, 15.5 * s);
        canvas.drawPath(upper, p);

        final lower = Path()
          ..moveTo(17.94 * s, 17.94 * s)
          ..cubicTo(16.2 * s, 19.3 * s, 14.1 * s, 20.0 * s, 12.0 * s, 20.0 * s)
          ..cubicTo(5.5 * s, 20.0 * s, 1.5 * s, 12.0 * s, 1.5 * s, 12.0 * s)
          ..cubicTo(2.7 * s, 9.7 * s, 4.4 * s, 7.6 * s, 6.5 * s, 6.2 * s);
        canvas.drawPath(lower, p);

        final pupil = Path()
          ..addArc(
            Rect.fromCircle(center: Offset(12 * s, 12 * s), radius: 3.0 * s),
            math.pi * 0.25,
            math.pi,
          );
        canvas.drawPath(pupil, p);

        canvas.drawLine(
          Offset(2.0 * s, 2.0 * s),
          Offset(22.0 * s, 22.0 * s),
          p,
        );

      case V5IconKind.check:
        final path = Path()
          ..moveTo(20 * s, 6 * s)
          ..lineTo(9 * s, 17 * s)
          ..lineTo(4 * s, 12 * s);
        canvas.drawPath(path, p);

      case V5IconKind.close:
        canvas.drawLine(Offset(18 * s, 6 * s), Offset(6 * s, 18 * s), p);
        canvas.drawLine(Offset(6 * s, 6 * s), Offset(18 * s, 18 * s), p);

      case V5IconKind.alertCircle:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9.6 * s, p);
        canvas.drawLine(Offset(12 * s, 8 * s), Offset(12 * s, 12.2 * s), p);
        canvas.drawCircle(
          Offset(12 * s, 16 * s),
          0.9 * s,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );

      case V5IconKind.infoCircle:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9.6 * s, p);
        canvas.drawLine(Offset(12 * s, 16 * s), Offset(12 * s, 11.5 * s), p);
        canvas.drawCircle(
          Offset(12 * s, 8 * s),
          0.9 * s,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );

      case V5IconKind.clock:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9.5 * s, p);
        final hand = Path()
          ..moveTo(12 * s, 6.8 * s)
          ..lineTo(12 * s, 12 * s)
          ..lineTo(15.6 * s, 14.2 * s);
        canvas.drawPath(hand, p);

      case V5IconKind.lock:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(4.5 * s, 11 * s, 15 * s, 10 * s),
          Radius.circular(2.6 * s),
        );
        canvas.drawRRect(rect, p);
        final shackle = Path()
          ..moveTo(7.5 * s, 11 * s)
          ..lineTo(7.5 * s, 7.5 * s)
          ..arcToPoint(
            Offset(16.5 * s, 7.5 * s),
            radius: Radius.circular(4.5 * s),
          )
          ..lineTo(16.5 * s, 11 * s);
        canvas.drawPath(shackle, p);

      case V5IconKind.devices:
        final phone = RRect.fromRectAndRadius(
          Rect.fromLTWH(5 * s, 3 * s, 11 * s, 18 * s),
          Radius.circular(2.4 * s),
        );
        canvas.drawRRect(phone, p);
        canvas.drawLine(Offset(9.5 * s, 17.8 * s), Offset(11.5 * s, 17.8 * s), p);
        final second = Path()
          ..moveTo(16 * s, 7 * s)
          ..lineTo(18.5 * s, 7 * s)
          ..arcToPoint(
            Offset(20.5 * s, 9 * s),
            radius: Radius.circular(2 * s),
          )
          ..lineTo(20.5 * s, 19 * s)
          ..arcToPoint(
            Offset(18.5 * s, 21 * s),
            radius: Radius.circular(2 * s),
          )
          ..lineTo(14 * s, 21 * s);
        canvas.drawPath(second, p);

      case V5IconKind.shield:
        final shield = Path()
          ..moveTo(12 * s, 2.5 * s)
          ..lineTo(19.5 * s, 5.8 * s)
          ..lineTo(19.5 * s, 11.8 * s)
          ..cubicTo(19.5 * s, 16.8 * s, 16.2 * s, 20.1 * s, 12 * s, 21.6 * s)
          ..cubicTo(7.8 * s, 20.1 * s, 4.5 * s, 16.8 * s, 4.5 * s, 11.8 * s)
          ..lineTo(4.5 * s, 5.8 * s)
          ..close();
        canvas.drawPath(shield, p);

      case V5IconKind.arrowRight:
        canvas.drawLine(Offset(5 * s, 12 * s), Offset(19 * s, 12 * s), p);
        final head = Path()
          ..moveTo(13 * s, 6 * s)
          ..lineTo(19 * s, 12 * s)
          ..lineTo(13 * s, 18 * s);
        canvas.drawPath(head, p);
    }
  }

  @override
  bool shouldRepaint(covariant _V5VectorIconPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Spinner circular minimalista de trazo limpio para botones de Pivote v5.0.
class V5Spinner extends StatefulWidget {
  final double size;
  final Color color;
  final double strokeWidth;

  const V5Spinner({
    super.key,
    this.size = 16,
    this.color = V5Colors.ctaText,
    this.strokeWidth = 2.2,
  });

  @override
  State<V5Spinner> createState() => _V5SpinnerState();
}

class _V5SpinnerState extends State<V5Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disable) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          return Transform.rotate(
            angle: _ctrl.value * math.pi * 2,
            child: CustomPaint(
              painter: _V5SpinnerPainter(
                color: widget.color,
                strokeWidth: widget.strokeWidth,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _V5SpinnerPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  const _V5SpinnerPainter({
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 0.65,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _V5SpinnerPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}

// ─── Sistema de Notificaciones Toast Flotantes (Pivote v5.0) ─────────────────

enum V5ToastType { success, error, info }

/// Toast flotante con cristal oscuro (`#141419/95` + `blur`), centrado arriba
/// en móvil y alineado arriba a la derecha en pantallas anchas (`>= 640px`).
class V5Toast {
  V5Toast._();

  static OverlayEntry? _activeEntry;

  static void show(
    BuildContext context,
    String message, {
    V5ToastType type = V5ToastType.info,
    Duration duration = const Duration(milliseconds: 4000),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message), duration: duration),
      );
      return;
    }

    dismiss();

    switch (type) {
      case V5ToastType.success:
        unawaited(HapticFeedback.lightImpact());
      case V5ToastType.error:
        unawaited(HapticFeedback.heavyImpact());
      case V5ToastType.info:
        unawaited(HapticFeedback.selectionClick());
    }

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _V5FloatingToastWidget(
        message: message,
        type: type,
        duration: duration,
        onClose: () {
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

  static void dismiss() {
    try {
      _activeEntry?.remove();
    } catch (_) {}
    _activeEntry = null;
  }
}

class _V5FloatingToastWidget extends StatefulWidget {
  final String message;
  final V5ToastType type;
  final Duration duration;
  final VoidCallback onClose;

  const _V5FloatingToastWidget({
    required this.message,
    required this.type,
    required this.duration,
    required this.onClose,
  });

  @override
  State<_V5FloatingToastWidget> createState() => _V5FloatingToastWidgetState();
}

class _V5FloatingToastWidgetState extends State<_V5FloatingToastWidget>
    with TickerProviderStateMixin {
  late final AnimationController _anim;
  late final AnimationController _lifeCtrl;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: V5Motion.toastIn,
      reverseDuration: const Duration(milliseconds: 170),
    )..forward();

    _lifeCtrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          unawaited(_closeGracefully());
        }
      });
    _lifeCtrl.forward();
  }

  Future<void> _closeGracefully() async {
    if (_closing || !mounted) return;
    _closing = true;
    _lifeCtrl.stop();
    await _anim.reverse();
    if (mounted) widget.onClose();
  }

  @override
  void dispose() {
    _lifeCtrl.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isWide = media.size.width >= 640;
    final topInset = media.padding.top;

    final (V5IconKind iconKind, Color iconColor) = switch (widget.type) {
      V5ToastType.success => (V5IconKind.check, V5Colors.emerald400),
      V5ToastType.error => (V5IconKind.alertCircle, V5Colors.error400),
      V5ToastType.info => (V5IconKind.infoCircle, V5Colors.violet400),
    };

    final curved = CurvedAnimation(
      parent: _anim,
      curve: V5Motion.springOut,
      reverseCurve: Curves.easeInCubic,
    );

    return Positioned(
      top: topInset + (isWide ? 24 : 16),
      left: isWide ? null : 16,
      right: isWide ? 24 : 16,
      child: Align(
        alignment: isWide ? Alignment.topRight : Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, child) {
              final t = curved.value;
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -10.0 * (1.0 - t)),
                  child: Transform.scale(
                    scale: 0.97 + (0.03 * t),
                    child: child,
                  ),
                ),
              );
            },
            child: GestureDetector(
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < -120) {
                  unawaited(_closeGracefully());
                }
              },
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xA6000000), // rgba(0,0,0,0.65)
                        blurRadius: 50,
                        offset: Offset(0, 20),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: V5Colors.toastBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: V5Colors.modalBorder,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1.5),
                              child: V5VectorIcon(
                                kind: iconKind,
                                size: 17,
                                color: iconColor,
                                strokeWidth:
                                    widget.type == V5ToastType.success ? 2.5 : 2.2,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                widget.message,
                                style: V5Typography.sans(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.38,
                                  color: V5Colors.textLabel,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _V5ToastCloseButton(onTap: _closeGracefully),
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
    );
  }
}

class _V5ToastCloseButton extends StatefulWidget {
  final VoidCallback onTap;

  const _V5ToastCloseButton({required this.onTap});

  @override
  State<_V5ToastCloseButton> createState() => _V5ToastCloseButtonState();
}

class _V5ToastCloseButtonState extends State<_V5ToastCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _hovered
                ? V5Colors.white.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: V5VectorIcon(
            kind: V5IconKind.close,
            size: 14,
            strokeWidth: 2.2,
            color: _hovered
                ? V5Colors.white
                : V5Colors.white.withValues(alpha: 0.50),
          ),
        ),
      ),
    );
  }
}
