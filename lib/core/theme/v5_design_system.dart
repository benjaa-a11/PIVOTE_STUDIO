import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Sistema de Diseño Escalable — **Pivote v5.0**.
///
/// Base cromática, tipográfica (`Inter` + `JetBrains Mono`), atmosférica,
/// iconográfica, coreografía de entrada y notificaciones flotantes diseñada
/// para escalar a todas las pantallas de la versión 5.0 con rendimiento de 120 fps.
class V5Colors {
  V5Colors._();

  // ── Lienzos y superficies oscuras (Obsidiana pura) ─────────────────────────
  static const Color canvas = Color(0xFF000000);
  static const Color obsidian = Color(0xFF050505);
  static const Color modalBg = Color(0xFF0C0C10);
  static const Color sheetSurface = Color(0xFF121217);
  static const Color sheetElevated = Color(0xFF17171E);
  static const Color toastBg = Color(0xF2141419); // ~95%
  static const Color fieldBg = Color(0xFF111115);
  static const Color fieldHover = Color(0xFF16161B);
  static const Color fieldFocus = Color(0xFF14141A);
  static const Color checkboxHoverBg = Color(0xFF18181F);

  // ── Bordes translúcidos de precisión ───────────────────────────────────────
  static const Color fieldBorder = Color(0x18FFFFFF); // ~9.5%
  static const Color fieldBorderHover = Color(0x29FFFFFF); // ~16%
  static const Color modalBorder = Color(0x22FFFFFF); // ~13.5%
  static const Color subtleDivider = Color(0x14FFFFFF); // ~8%
  static const Color gradientLine = Color(0x26FFFFFF); // ~15%
  static const Color checkboxBorder = Color(0x33FFFFFF); // ~20%

  // ── Jerarquía tipográfica sobre oscuro ─────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color textLabel = Color(0xF2FFFFFF); // white/95
  static const Color textSubtitle = Color(0xBAFFFFFF); // white/73
  static const Color textModalBody = Color(0xFFB8B8C3);
  static const Color textCheckbox = Color(0xFFA5A5B0);
  static const Color textMuted = Color(0xFF8E8E98);
  static const Color placeholder = Color(0xFF63636E);
  static const Color placeholderMono = Color(0xFF5A5A68);
  static const Color dotInactive = Color(0xFF52525B);

  // ── Atmósfera y acento violeta característico de v5.0 ──────────────────────
  static const Color violet200 = Color(0xFFE9D5FF);
  static const Color violet300 = Color(0xFFD8B4FE);
  static const Color violet400 = Color(0xFFC084FC);
  static const Color violet500 = Color(0xFFA855F7);
  static const Color violet600 = Color(0xFF9333EA);
  static const Color violet700 = Color(0xFF7E22CE);
  static const Color violet800 = Color(0xFF6B21A8);
  static const Color violet900 = Color(0xFF4C1D95);
  static const Color violet950 = Color(0xFF2E1065);

  static const Color focusBorder = Color(0xCCA855F7); // ~80%
  static const Color focusRing = Color(0x36A855F7); // ~21%

  // ── Estados semánticos (Esmeralda, Coral, Ámbar) ───────────────────────────
  static const Color emerald300 = Color(0xFF6EE7B7);
  static const Color emerald400 = Color(0xFF34D399);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color validBorder = Color(0x8C34D399); // ~55%
  static const Color validRing = Color(0x2110B981); // ~13%
  static const Color validBadgeBg = Color(0x2610B981); // emerald-500/15
  static const Color validBadgeBorder = Color(0x4D34D399); // emerald-400/30

  static const Color error400 = Color(0xFFF87171);
  static const Color error500 = Color(0xFFEF4444);
  static const Color errorBorder = Color(0xC7F87171); // ~78%
  static const Color errorRing = Color(0x29EF4444); // ~16%

  static const Color amber400 = Color(0xFFFBBF24);

  // ── Botón primario CTA de alto contraste ───────────────────────────────────
  static const Color ctaBg = Color(0xFFFFFFFF);
  static const Color ctaBgHover = Color(0xFFEAEAEF);
  static const Color ctaText = Color(0xFF050507);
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

/// Curvas físicas y duraciones calibradas de Pivote v5.0.
class V5Motion {
  V5Motion._();

  static const Curve springOut = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve sheetSpring = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Duration hover = Duration(milliseconds: 170);
  static const Duration modalIn = Duration(milliseconds: 320);
  static const Duration toastIn = Duration(milliseconds: 260);
  static const Duration shake = Duration(milliseconds: 260);
  static const Duration viewSwitch = Duration(milliseconds: 340);
  static const Duration entrance = Duration(milliseconds: 520);
}

/// Elemento con entrada escalonada suave (fade + desplazamiento vertical sutil + micro-escala).
class V5StaggeredEntrance extends StatelessWidget {
  final Animation<double> animation;
  final double start;
  final double end;
  final double dy;
  final Widget child;

  const V5StaggeredEntrance({
    super.key,
    required this.animation,
    required this.start,
    required this.end,
    this.dy = 12.0,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disable) return child;

    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(
        start.clamp(0.0, 1.0),
        end.clamp(0.0, 1.0),
        curve: V5Motion.springOut,
      ),
    );

    return AnimatedBuilder(
      animation: curved,
      builder: (context, inner) {
        final t = curved.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, dy * (1.0 - t)),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }
}

/// Fondo atmosférico negro puro con el resplandor violeta extendido de Pivote v5.0.
///
/// Envuelto en [RepaintBoundary] para aislar el renderizado de shaders elípticos
/// de las interacciones del teclado y de las animaciones de los campos (120 fps).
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
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _V5AtmospherePainter(
              primaryGlowOverride: primaryGlowOverride,
            ),
          ),
        ),
        child,
      ],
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

    // 1. Manto atmosférico profundo extendido (~68% de la altura de pantalla)
    _drawEllipticalRadialGradient(
      canvas: canvas,
      bounds: rect,
      center: Offset(size.width * 0.50, -size.height * 0.05),
      rx: size.width * 1.15,
      ry: math.max(size.height * 0.68, 490.0),
      colors: basePrimary != null
          ? [
              basePrimary.withValues(alpha: 0.64),
              basePrimary.withValues(alpha: 0.36),
              basePrimary.withValues(alpha: 0.16),
              basePrimary.withValues(alpha: 0.05),
              const Color(0x00000000),
            ]
          : const [
              Color(0xCCA855F7), // 0.80 — corona intensa superior
              Color(0x857E22CE), // 0.52 — difusión media rica
              Color(0x42581C87), // 0.26 — caída envolvente sobre el formulario
              Color(0x172E1065), // 0.09 — transición sedosa hacia obsidiana
              Color(0x00000000),
            ],
      stops: const [0.0, 0.28, 0.56, 0.80, 1.0],
    );

    // 2. Núcleo luminoso central superior (~36% de altura) para dar brillo cristalino al logo
    _drawEllipticalRadialGradient(
      canvas: canvas,
      bounds: rect,
      center: Offset(size.width * 0.50, -size.height * 0.03),
      rx: size.width * 0.68,
      ry: math.max(size.height * 0.36, 250.0),
      colors: basePrimary != null
          ? [
              basePrimary.withValues(alpha: 0.44),
              basePrimary.withValues(alpha: 0.14),
              const Color(0x00000000),
            ]
          : const [
              Color(0x8AC084FC), // rgba(192, 132, 252, 0.54)
              Color(0x2E9333EA), // rgba(147, 51, 234, 0.18)
              Color(0x007E22CE),
            ],
      stops: const [0.0, 0.48, 0.88],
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
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x85A855F7),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const CustomPaint(
            size: Size(28, 28),
            painter: _PivoteRingLogoPainter(),
          ),
        ),
        const SizedBox(width: 10.5),
        Text(
          'Pivote',
          style: V5Typography.sans(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.55,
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
  mail,
  mailCheck,
  user,
  key,
  devices,
  shield,
  fileText,
  arrowRight,
  trophy,
  soccerBall,
  bell,
  bellOff,
  globe,
  star,
  sliders,
  search,
  calendar,
  tv,
  play,
  plus,
  trash,
  chevronRight,
  chevronLeft,
  chevronDown,
}

/// Iconos vectoriales dibujados por trazado geométrico limpio (`stroke-linecap: round`,
/// `stroke-linejoin: round`) para máxima nitidez en cualquier densidad de píxeles.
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

      case V5IconKind.mail:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(2.5 * s, 4.8 * s, 19 * s, 14.4 * s),
          Radius.circular(2.6 * s),
        );
        canvas.drawRRect(rect, p);
        final flap = Path()
          ..moveTo(3.2 * s, 6.2 * s)
          ..lineTo(12 * s, 12.6 * s)
          ..lineTo(20.8 * s, 6.2 * s);
        canvas.drawPath(flap, p);

      case V5IconKind.mailCheck:
        final env = Path()
          ..moveTo(21.5 * s, 11.5 * s)
          ..lineTo(21.5 * s, 7.2 * s)
          ..arcToPoint(
            Offset(19.1 * s, 4.8 * s),
            radius: Radius.circular(2.4 * s),
            clockwise: false,
          )
          ..lineTo(4.9 * s, 4.8 * s)
          ..arcToPoint(
            Offset(2.5 * s, 7.2 * s),
            radius: Radius.circular(2.4 * s),
            clockwise: false,
          )
          ..lineTo(2.5 * s, 16.8 * s)
          ..arcToPoint(
            Offset(4.9 * s, 19.2 * s),
            radius: Radius.circular(2.4 * s),
            clockwise: false,
          )
          ..lineTo(12.2 * s, 19.2 * s);
        canvas.drawPath(env, p);
        final flap = Path()
          ..moveTo(3.2 * s, 6.2 * s)
          ..lineTo(12 * s, 12.4 * s)
          ..lineTo(20.8 * s, 6.2 * s);
        canvas.drawPath(flap, p);
        final chk = Path()
          ..moveTo(15.2 * s, 17.2 * s)
          ..lineTo(17.6 * s, 19.6 * s)
          ..lineTo(22.0 * s, 14.8 * s);
        canvas.drawPath(chk, p);

      case V5IconKind.user:
        canvas.drawCircle(Offset(12 * s, 8 * s), 3.8 * s, p);
        final shoulders = Path()
          ..moveTo(5 * s, 19.8 * s)
          ..cubicTo(5.6 * s, 15.8 * s, 8.4 * s, 14.2 * s, 12 * s, 14.2 * s)
          ..cubicTo(15.6 * s, 14.2 * s, 18.4 * s, 15.8 * s, 19 * s, 19.8 * s);
        canvas.drawPath(shoulders, p);

      case V5IconKind.key:
        canvas.drawCircle(Offset(8.2 * s, 15.2 * s), 4.4 * s, p);
        final stem = Path()
          ..moveTo(11.4 * s, 12.0 * s)
          ..lineTo(20.5 * s, 3.5 * s)
          ..moveTo(17.2 * s, 6.6 * s)
          ..lineTo(19.8 * s, 9.2 * s)
          ..moveTo(20.0 * s, 4.0 * s)
          ..lineTo(21.8 * s, 5.8 * s);
        canvas.drawPath(stem, p);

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

      case V5IconKind.fileText:
        final doc = Path()
          ..moveTo(14 * s, 2.5 * s)
          ..lineTo(6.5 * s, 2.5 * s)
          ..arcToPoint(
            Offset(4.5 * s, 4.5 * s),
            radius: Radius.circular(2 * s),
            clockwise: false,
          )
          ..lineTo(4.5 * s, 19.5 * s)
          ..arcToPoint(
            Offset(6.5 * s, 21.5 * s),
            radius: Radius.circular(2 * s),
            clockwise: false,
          )
          ..lineTo(17.5 * s, 21.5 * s)
          ..arcToPoint(
            Offset(19.5 * s, 19.5 * s),
            radius: Radius.circular(2 * s),
            clockwise: false,
          )
          ..lineTo(19.5 * s, 8 * s)
          ..close();
        canvas.drawPath(doc, p);
        final fold = Path()
          ..moveTo(14 * s, 2.5 * s)
          ..lineTo(14 * s, 8 * s)
          ..lineTo(19.5 * s, 8 * s);
        canvas.drawPath(fold, p);
        canvas.drawLine(Offset(8.5 * s, 13 * s), Offset(15.5 * s, 13 * s), p);
        canvas.drawLine(Offset(8.5 * s, 17 * s), Offset(13.5 * s, 17 * s), p);

      case V5IconKind.arrowRight:
        canvas.drawLine(Offset(5 * s, 12 * s), Offset(19 * s, 12 * s), p);
        final head = Path()
          ..moveTo(13 * s, 6 * s)
          ..lineTo(19 * s, 12 * s)
          ..lineTo(13 * s, 18 * s);
        canvas.drawPath(head, p);

      case V5IconKind.trophy:
        final cup = Path()
          ..moveTo(7 * s, 4 * s)
          ..lineTo(17 * s, 4 * s)
          ..lineTo(17 * s, 9.5 * s)
          ..cubicTo(17 * s, 13 * s, 14.8 * s, 15 * s, 12 * s, 15 * s)
          ..cubicTo(9.2 * s, 15 * s, 7 * s, 13 * s, 7 * s, 9.5 * s)
          ..close();
        canvas.drawPath(cup, p);
        final leftEar = Path()
          ..moveTo(7 * s, 6 * s)
          ..lineTo(4.5 * s, 6 * s)
          ..cubicTo(3.5 * s, 6 * s, 3.5 * s, 10.5 * s, 7 * s, 11 * s);
        canvas.drawPath(leftEar, p);
        final rightEar = Path()
          ..moveTo(17 * s, 6 * s)
          ..lineTo(19.5 * s, 6 * s)
          ..cubicTo(20.5 * s, 6 * s, 20.5 * s, 10.5 * s, 17 * s, 11 * s);
        canvas.drawPath(rightEar, p);
        canvas.drawLine(Offset(12 * s, 15 * s), Offset(12 * s, 19.5 * s), p);
        canvas.drawLine(Offset(8.2 * s, 19.5 * s), Offset(15.8 * s, 19.5 * s), p);

      case V5IconKind.soccerBall:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9.4 * s, p);
        final pent = Path();
        for (int i = 0; i < 5; i++) {
          final a = -math.pi / 2 + (i * 2 * math.pi / 5);
          final pt = Offset(
            (12 + 3.6 * math.cos(a)) * s,
            (12 + 3.6 * math.sin(a)) * s,
          );
          if (i == 0) {
            pent.moveTo(pt.dx, pt.dy);
          } else {
            pent.lineTo(pt.dx, pt.dy);
          }
          final outer = Offset(
            (12 + 9.1 * math.cos(a)) * s,
            (12 + 9.1 * math.sin(a)) * s,
          );
          canvas.drawLine(pt, outer, p);
        }
        pent.close();
        canvas.drawPath(pent, p);

      case V5IconKind.bell:
        final body = Path()
          ..moveTo(6 * s, 9.5 * s)
          ..cubicTo(6 * s, 6 * s, 8.7 * s, 3.5 * s, 12 * s, 3.5 * s)
          ..cubicTo(15.3 * s, 3.5 * s, 18 * s, 6 * s, 18 * s, 9.5 * s)
          ..cubicTo(18 * s, 14.5 * s, 20 * s, 16.5 * s, 20 * s, 16.5 * s)
          ..lineTo(4 * s, 16.5 * s)
          ..cubicTo(4 * s, 16.5 * s, 6 * s, 14.5 * s, 6 * s, 9.5 * s);
        canvas.drawPath(body, p);
        final clapper = Path()
          ..moveTo(10 * s, 19.2 * s)
          ..cubicTo(10.6 * s, 20.6 * s, 13.4 * s, 20.6 * s, 14 * s, 19.2 * s);
        canvas.drawPath(clapper, p);

      case V5IconKind.bellOff:
        final body = Path()
          ..moveTo(8.5 * s, 4.3 * s)
          ..cubicTo(9.5 * s, 3.8 * s, 10.7 * s, 3.5 * s, 12 * s, 3.5 * s)
          ..cubicTo(15.3 * s, 3.5 * s, 18 * s, 6 * s, 18 * s, 9.5 * s)
          ..cubicTo(18 * s, 11.8 * s, 18.6 * s, 13.6 * s, 19.2 * s, 14.8 * s);
        canvas.drawPath(body, p);
        final lower = Path()
          ..moveTo(6 * s, 9.5 * s)
          ..cubicTo(6 * s, 14.5 * s, 4 * s, 16.5 * s, 4 * s, 16.5 * s)
          ..lineTo(16.5 * s, 16.5 * s);
        canvas.drawPath(lower, p);
        final clapper = Path()
          ..moveTo(10 * s, 19.2 * s)
          ..cubicTo(10.6 * s, 20.6 * s, 13.4 * s, 20.6 * s, 14 * s, 19.2 * s);
        canvas.drawPath(clapper, p);
        canvas.drawLine(Offset(3 * s, 3 * s), Offset(21 * s, 21 * s), p);

      case V5IconKind.globe:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9.4 * s, p);
        canvas.drawLine(Offset(2.8 * s, 12 * s), Offset(21.2 * s, 12 * s), p);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(12 * s, 12 * s),
            width: 8.6 * s,
            height: 18.8 * s,
          ),
          p,
        );

      case V5IconKind.star:
        final star = Path();
        for (int i = 0; i < 10; i++) {
          final r = i.isEven ? 9.4 : 4.2;
          final a = -math.pi / 2 + (i * math.pi / 5);
          final pt = Offset(
            (12 + r * math.cos(a)) * s,
            (12 + r * math.sin(a)) * s,
          );
          if (i == 0) {
            star.moveTo(pt.dx, pt.dy);
          } else {
            star.lineTo(pt.dx, pt.dy);
          }
        }
        star.close();
        canvas.drawPath(star, p);

      case V5IconKind.sliders:
        canvas.drawLine(Offset(4 * s, 6.5 * s), Offset(10 * s, 6.5 * s), p);
        canvas.drawLine(Offset(14 * s, 6.5 * s), Offset(20 * s, 6.5 * s), p);
        canvas.drawCircle(Offset(12 * s, 6.5 * s), 2.1 * s, p);

        canvas.drawLine(Offset(4 * s, 12 * s), Offset(13 * s, 12 * s), p);
        canvas.drawLine(Offset(17 * s, 12 * s), Offset(20 * s, 12 * s), p);
        canvas.drawCircle(Offset(15 * s, 12 * s), 2.1 * s, p);

        canvas.drawLine(Offset(4 * s, 17.5 * s), Offset(7 * s, 17.5 * s), p);
        canvas.drawLine(Offset(11 * s, 17.5 * s), Offset(20 * s, 17.5 * s), p);
        canvas.drawCircle(Offset(9 * s, 17.5 * s), 2.1 * s, p);

      case V5IconKind.search:
        canvas.drawCircle(Offset(11 * s, 11 * s), 7.2 * s, p);
        canvas.drawLine(Offset(16.3 * s, 16.3 * s), Offset(20.6 * s, 20.6 * s), p);

      case V5IconKind.calendar:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(3.5 * s, 5 * s, 17 * s, 15.5 * s),
          Radius.circular(2.8 * s),
        );
        canvas.drawRRect(rect, p);
        canvas.drawLine(Offset(8 * s, 3 * s), Offset(8 * s, 6.8 * s), p);
        canvas.drawLine(Offset(16 * s, 3 * s), Offset(16 * s, 6.8 * s), p);
        canvas.drawLine(Offset(3.5 * s, 9.8 * s), Offset(20.5 * s, 9.8 * s), p);

      case V5IconKind.tv:
        final screen = RRect.fromRectAndRadius(
          Rect.fromLTWH(3 * s, 5 * s, 18 * s, 12.5 * s),
          Radius.circular(2.6 * s),
        );
        canvas.drawRRect(screen, p);
        canvas.drawLine(Offset(8.5 * s, 20.5 * s), Offset(15.5 * s, 20.5 * s), p);
        canvas.drawLine(Offset(12 * s, 17.5 * s), Offset(12 * s, 20.5 * s), p);

      case V5IconKind.play:
        final tri = Path()
          ..moveTo(7.5 * s, 5.2 * s)
          ..lineTo(18.8 * s, 12 * s)
          ..lineTo(7.5 * s, 18.8 * s)
          ..close();
        canvas.drawPath(tri, p);

      case V5IconKind.plus:
        canvas.drawLine(Offset(12 * s, 5 * s), Offset(12 * s, 19 * s), p);
        canvas.drawLine(Offset(5 * s, 12 * s), Offset(19 * s, 12 * s), p);

      case V5IconKind.trash:
        canvas.drawLine(Offset(4 * s, 6.5 * s), Offset(20 * s, 6.5 * s), p);
        final handle = Path()
          ..moveTo(9 * s, 6.5 * s)
          ..lineTo(9 * s, 4.2 * s)
          ..arcToPoint(Offset(10.5 * s, 3 * s), radius: Radius.circular(1.3 * s))
          ..lineTo(13.5 * s, 3 * s)
          ..arcToPoint(Offset(15 * s, 4.2 * s), radius: Radius.circular(1.3 * s))
          ..lineTo(15 * s, 6.5 * s);
        canvas.drawPath(handle, p);
        final bin = Path()
          ..moveTo(6.2 * s, 6.5 * s)
          ..lineTo(7.2 * s, 19.2 * s)
          ..arcToPoint(
            Offset(9.2 * s, 21 * s),
            radius: Radius.circular(2 * s),
            clockwise: false,
          )
          ..lineTo(14.8 * s, 21 * s)
          ..arcToPoint(
            Offset(16.8 * s, 19.2 * s),
            radius: Radius.circular(2 * s),
            clockwise: false,
          )
          ..lineTo(17.8 * s, 6.5 * s);
        canvas.drawPath(bin, p);
        canvas.drawLine(Offset(10.2 * s, 10.5 * s), Offset(10.2 * s, 16.8 * s), p);
        canvas.drawLine(Offset(13.8 * s, 10.5 * s), Offset(13.8 * s, 16.8 * s), p);

      case V5IconKind.chevronRight:
        final chev = Path()
          ..moveTo(9 * s, 6 * s)
          ..lineTo(15 * s, 12 * s)
          ..lineTo(9 * s, 18 * s);
        canvas.drawPath(chev, p);

      case V5IconKind.chevronLeft:
        final chev = Path()
          ..moveTo(15 * s, 6 * s)
          ..lineTo(9 * s, 12 * s)
          ..lineTo(15 * s, 18 * s);
        canvas.drawPath(chev, p);

      case V5IconKind.chevronDown:
        final chev = Path()
          ..moveTo(6 * s, 9 * s)
          ..lineTo(12 * s, 15 * s)
          ..lineTo(18 * s, 9 * s);
        canvas.drawPath(chev, p);
    }
  }

  @override
  bool shouldRepaint(covariant _V5VectorIconPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Emblema vectorial ejecutivo de país / selección nacional (CERO emojis).
///
/// Renderiza una insignia geométrica obsidiana con franja cromática oficial de 3
/// segmentos y código ISO en `JetBrains Mono` nítido e idéntico en iOS, Android,
/// Windows y Web.
class V5CountryBadge extends StatelessWidget {
  final String? code;
  final double size;
  final bool highlighted;

  const V5CountryBadge({
    super.key,
    required this.code,
    this.size = 38,
    this.highlighted = false,
  });

  static List<Color> _nationalPalette(String iso) {
    switch (iso.toUpperCase()) {
      case 'AR':
        return const [Color(0xFF74ACDF), Color(0xFFFFFFFF), Color(0xFF74ACDF)];
      case 'BR':
        return const [Color(0xFF009B3A), Color(0xFFFEDF00), Color(0xFF002776)];
      case 'UY':
        return const [Color(0xFF0038A8), Color(0xFFFFFFFF), Color(0xFFFCD116)];
      case 'CL':
        return const [Color(0xFF0039A6), Color(0xFFFFFFFF), Color(0xFFD52B1E)];
      case 'CO':
      case 'EC':
      case 'VE':
        return const [Color(0xFFFCD116), Color(0xFF003893), Color(0xFFCE1126)];
      case 'PY':
        return const [Color(0xFFD52B1E), Color(0xFFFFFFFF), Color(0xFF0038A8)];
      case 'PE':
      case 'CA':
      case 'AT':
        return const [Color(0xFFD91023), Color(0xFFFFFFFF), Color(0xFFD91023)];
      case 'BO':
      case 'GH':
      case 'SN':
      case 'CM':
        return const [Color(0xFFD52B1E), Color(0xFFF9E300), Color(0xFF007934)];
      case 'MX':
      case 'IT':
        return const [Color(0xFF006847), Color(0xFFFFFFFF), Color(0xFFCE1126)];
      case 'US':
      case 'FR':
      case 'NL':
      case 'HR':
      case 'GB':
      case 'CR':
      case 'PA':
        return const [Color(0xFF002654), Color(0xFFFFFFFF), Color(0xFFED2939)];
      case 'ES':
        return const [Color(0xFFAA151B), Color(0xFFF1BF00), Color(0xFFAA151B)];
      case 'PT':
        return const [Color(0xFF006600), Color(0xFFFF0000), Color(0xFFFFCC00)];
      case 'DE':
      case 'BE':
        return const [Color(0xFF27272A), Color(0xFFDD0000), Color(0xFFFFCE00)];
      case 'ENG':
        return const [Color(0xFFFFFFFF), Color(0xFFCE1124), Color(0xFFFFFFFF)];
      case 'SCT':
        return const [Color(0xFF005EB8), Color(0xFFFFFFFF), Color(0xFF005EB8)];
      case 'WLS':
        return const [Color(0xFFFFFFFF), Color(0xFFD30731), Color(0xFF00AB39)];
      case 'JP':
        return const [Color(0xFFFFFFFF), Color(0xFFBC002D), Color(0xFFFFFFFF)];
      case 'MA':
      case 'TR':
      case 'CH':
      case 'DK':
        return const [Color(0xFFC1272D), Color(0xFFFFFFFF), Color(0xFFC1272D)];
      case 'SE':
      case 'UA':
        return const [Color(0xFF006AA7), Color(0xFFFECC02), Color(0xFF006AA7)];
      default:
        return const [Color(0xFFA855F7), Color(0xFFE9D5FF), Color(0xFF7E22CE)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final clean = (code ?? '').trim().toUpperCase();
    final hasCode = clean.isNotEmpty;
    final radius = (size * 0.28).clamp(7.0, 13.0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF14141D),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: highlighted
              ? V5Colors.violet400.withValues(alpha: 0.60)
              : V5Colors.white.withValues(alpha: 0.12),
          width: highlighted ? 1.2 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasCode
          ? Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: (size * 0.12).clamp(3.0, 5.0),
                  child: Row(
                    children: _nationalPalette(clean)
                        .map((c) => Expanded(child: ColoredBox(color: c)))
                        .toList(),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(top: size * 0.08),
                  child: Text(
                    clean.length > 3 ? clean.substring(0, 3) : clean,
                    style: V5Typography.mono(
                      fontSize: clean.length >= 3 ? size * 0.28 : size * 0.32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: highlighted
                          ? V5Colors.violet200
                          : V5Colors.white.withValues(alpha: 0.94),
                    ),
                  ),
                ),
              ],
            )
          : Center(
              child: V5VectorIcon(
                kind: V5IconKind.globe,
                size: size * 0.48,
                color: highlighted ? V5Colors.violet300 : V5Colors.textMuted,
              ),
            ),
    );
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
      duration: const Duration(milliseconds: 760),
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
    return RepaintBoundary(
      child: SizedBox(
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

// ─── Sistema de Notificaciones Toast Flotantes (Pivote v5.0 — Limpio y Centrado) ─

enum V5ToastType { success, error, warning, info }

/// Toast flotante minimalista con cristal oscuro (`#13131A/95` + `blur`),
/// centrado ópticamente al milímetro, sin barra de tiempo ni botón de cierre,
/// descartable con toque o deslizamiento hacia arriba.
class V5Toast {
  V5Toast._();

  static OverlayEntry? _activeEntry;

  static void show(
    BuildContext context,
    String message, {
    V5ToastType type = V5ToastType.info,
    Duration duration = const Duration(milliseconds: 3000),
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
      case V5ToastType.warning:
        unawaited(HapticFeedback.mediumImpact());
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
  double _dragY = 0.0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: V5Motion.toastIn,
      reverseDuration: const Duration(milliseconds: 180),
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
    final topInset = media.padding.top;

    final (V5IconKind iconKind, Color iconColor) = switch (widget.type) {
      V5ToastType.success => (V5IconKind.check, V5Colors.emerald400),
      V5ToastType.error => (V5IconKind.alertCircle, V5Colors.error400),
      V5ToastType.warning => (V5IconKind.alertCircle, V5Colors.amber400),
      V5ToastType.info => (V5IconKind.infoCircle, V5Colors.violet300),
    };

    final curved = CurvedAnimation(
      parent: _anim,
      curve: V5Motion.springOut,
      reverseCurve: Curves.easeInCubic,
    );

    return Positioned(
      top: topInset + 14,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, child) {
              final t = curved.value.clamp(0.0, 1.0);
              return Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, (-12.0 * (1.0 - t)) + _dragY),
                  child: Transform.scale(
                    scale: 0.95 + (0.05 * t),
                    child: child,
                  ),
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeGracefully,
              onVerticalDragUpdate: (details) {
                setState(() {
                  _dragY = (_dragY + details.delta.dy).clamp(-48.0, 8.0);
                });
              },
              onVerticalDragEnd: (details) {
                if (_dragY < -14 || (details.primaryVelocity ?? 0) < -140) {
                  unawaited(_closeGracefully());
                } else {
                  setState(() => _dragY = 0.0);
                }
              },
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      const BoxShadow(
                        color: Color(0xB8000000),
                        blurRadius: 36,
                        spreadRadius: -4,
                        offset: Offset(0, 14),
                      ),
                      BoxShadow(
                        color: iconColor.withValues(alpha: 0.14),
                        blurRadius: 20,
                        spreadRadius: -4,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xF2121218),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: V5Colors.white.withValues(alpha: 0.13),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: iconColor.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: iconColor.withValues(alpha: 0.32),
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: V5VectorIcon(
                                kind: iconKind,
                                size: 13.5,
                                color: iconColor,
                                strokeWidth:
                                    widget.type == V5ToastType.success ? 2.7 : 2.2,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                widget.message,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: V5Typography.sans(
                                  fontSize: 13.3,
                                  fontWeight: FontWeight.w500,
                                  height: 1.32,
                                  letterSpacing: -0.1,
                                  color: V5Colors.white,
                                ),
                              ),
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
    );
  }
}
