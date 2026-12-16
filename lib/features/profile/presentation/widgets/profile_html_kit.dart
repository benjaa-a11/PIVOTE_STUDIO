import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';

/// Curvas y radios exactos del prototipo HTML "Mi perfil".
const Curve kPvRise = Cubic(0.2, 0.8, 0.2, 1);
const Curve kPvSpring = Cubic(0.3, 1.4, 0.5, 1);
const double kPvBig = 31;
const double kPvSmall = 8;

/// Tipografía Figtree del prototipo HTML.
TextStyle pvFont({
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? letterSpacing,
  double? height,
  TextDecoration? decoration,
  Color? decorationColor,
  List<FontFeature>? fontFeatures,
}) {
  return GoogleFonts.figtree(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    decoration: decoration,
    decorationColor: decorationColor,
    fontFeatures: fontFeatures,
  );
}

/// Paleta exacta del HTML (`--bg`, `--bg1..4`, `--ink`, `--ink-2`, `--ink-3`, `--line`, `--acc`, `--on`).
/// No incluye colores de acento personalizados: `--acc` es `--ink` y `--on` es `--bg1`.
class PvPalette {
  const PvPalette({
    required this.isDark,
    required this.isOled,
    required this.bg,
    required this.bg1,
    required this.bg2,
    required this.bg3,
    required this.bg4,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.danger,
    required this.dangerDim,
  });

  final bool isDark;
  final bool isOled;
  final Color bg;
  final Color bg1;
  final Color bg2;
  final Color bg3;
  final Color bg4;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color line;
  final Color danger;
  final Color dangerDim;

  Color get acc => ink;
  Color get on => bg1;

  factory PvPalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    bool isOled = false;
    try {
      isOled = context.select<ThemeProvider, bool>((p) => p.oledBlack);
    } catch (_) {}

    if (!isDark) {
      return const PvPalette(
        isDark: false,
        isOled: false,
        bg: Color(0xFFF4F5F8),
        bg1: Color(0xFFFFFFFF),
        bg2: Color(0xFFF1F2F6),
        bg3: Color(0xFFE9EBF1),
        bg4: Color(0xFFD9DCE6),
        ink: Color(0xFF0A0C10),
        ink2: Color(0xA80A0C10), // rgba(10,12,16,.66)
        ink3: Color(0x850A0C10), // rgba(10,12,16,.52)
        line: Color(0x1A0A0C10), // rgba(10,12,16,.1)
        danger: AppColors.lightDanger,
        dangerDim: AppTheme.lightDangerDim,
      );
    }

    if (isOled) {
      return const PvPalette(
        isDark: true,
        isOled: true,
        bg: Color(0xFF000000),
        bg1: Color(0xFF000000),
        bg2: Color(0xFF0A0A0A),
        bg3: Color(0xFF161616),
        bg4: Color(0xFF202020),
        ink: Color(0xFFFFFFFF),
        ink2: Color(0x9EFFFFFF), // rgba(255,255,255,.62)
        ink3: Color(0x75FFFFFF), // rgba(255,255,255,.46)
        line: Color(0x14FFFFFF), // rgba(255,255,255,.08)
        danger: AppColors.darkDanger,
        dangerDim: AppTheme.darkDangerDim,
      );
    }

    return const PvPalette(
      isDark: true,
      isOled: false,
      bg: Color(0xFF0A0C10),
      bg1: Color(0xFF11141C),
      bg2: Color(0xFF171B26),
      bg3: Color(0xFF1F2433),
      bg4: Color(0xFF282F42),
      ink: Color(0xFFFFFFFF),
      ink2: Color(0x9EFFFFFF), // rgba(255,255,255,.62)
      ink3: Color(0x75FFFFFF), // rgba(255,255,255,.46)
      line: Color(0x14FFFFFF), // rgba(255,255,255,.08)
      danger: AppColors.darkDanger,
      dangerDim: AppTheme.darkDangerDim,
    );
  }
}

BorderRadius pvRadiusFor(int index, int count) {
  if (count == 1) return BorderRadius.circular(kPvBig);
  final top = index == 0 ? kPvBig : kPvSmall;
  final bottom = index == count - 1 ? kPvBig : kPvSmall;
  return BorderRadius.vertical(
    top: Radius.circular(top),
    bottom: Radius.circular(bottom),
  );
}

BorderRadius pvHorizontalRadiusFor(int index, int count) {
  if (count == 1) return BorderRadius.circular(kPvBig);
  return BorderRadius.horizontal(
    left: Radius.circular(index == 0 ? kPvBig : kPvSmall),
    right: Radius.circular(index == count - 1 ? kPvBig : kPvSmall),
  );
}

bool pvReduceMotion(BuildContext context) {
  bool calm = false;
  try {
    calm = context.select<ThemeProvider, bool>((p) => p.reduceAnimations);
  } catch (_) {}
  final osCalm = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  return calm || osCalm;
}

/// Transición horizontal del HTML (`inF` / `inB`: 34px + fade con `cubic-bezier(.2,.8,.2,1)`).
Route<T> pvRoute<T>(Widget page, {BuildContext? context}) {
  final calm = context != null ? pvReduceMotion(context) : false;
  return PageRouteBuilder<T>(
    transitionDuration: calm ? Duration.zero : const Duration(milliseconds: 380),
    reverseTransitionDuration:
        calm ? Duration.zero : const Duration(milliseconds: 320),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (pvReduceMotion(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: kPvRise,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: AnimatedBuilder(
          animation: curved,
          child: child,
          builder: (context, child) {
            final dx = 34.0 * (1.0 - curved.value);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
        ),
      );
    },
  );
}

/// Entrada escalonada `.stg>*` del HTML: fade + subida de 14px, 40ms de delay por ítem.
class PvRise extends StatefulWidget {
  const PvRise({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<PvRise> createState() => _PvRiseState();
}

class _PvRiseState extends State<PvRise> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 12) * 40;
    final total = 500 + delay;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1, curve: kPvRise),
    );
    bool calm = false;
    try {
      calm = context.read<ThemeProvider>().reduceAnimations;
    } catch (_) {}
    if (calm) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (pvReduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        if (t >= 1) return child!;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Punto pulsante `.badge i` del HTML (`2s infinite`, opacidad 1 -> 0.35 -> 1).
class PvPulseDot extends StatefulWidget {
  const PvPulseDot({super.key, this.size = 8, this.color});

  final double size;
  final Color? color;

  @override
  State<PvPulseDot> createState() => _PvPulseDotState();
}

class _PvPulseDotState extends State<PvPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final color = widget.color ?? p.acc;
    final calm = pvReduceMotion(context);
    if (calm) {
      if (_controller.isAnimating) _controller.stop();
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }

    return FadeTransition(
      opacity: Tween<double>(begin: 1.0, end: 0.35).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

/// Toast flotante inferior `.toast` del HTML (píldora invertida con acción opcional).
OverlayEntry? _activePvToast;

void showPvToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  double bottomMargin = 24,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  try {
    _activePvToast?.remove();
  } catch (_) {}
  _activePvToast = null;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _PvToastOverlay(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      bottomMargin: bottomMargin,
      duration: Duration(milliseconds: actionLabel != null ? 5000 : 2400),
      onDone: () {
        if (_activePvToast == entry) {
          _activePvToast = null;
        }
        try {
          entry.remove();
        } catch (_) {}
      },
    ),
  );
  _activePvToast = entry;
  overlay.insert(entry);
}

class _PvToastOverlay extends StatefulWidget {
  const _PvToastOverlay({
    required this.message,
    required this.duration,
    required this.bottomMargin,
    required this.onDone,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final double bottomMargin;
  final VoidCallback onDone;

  @override
  State<_PvToastOverlay> createState() => _PvToastOverlayState();
}

class _PvToastOverlayState extends State<_PvToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    _timer?.cancel();
    if (!mounted) return;
    await _anim.reverse();
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: kPvRise));

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomInset + widget.bottomMargin,
      child: IgnorePointer(
        ignoring: false,
        child: Center(
          child: FadeTransition(
            opacity: _anim,
            child: SlideTransition(
              position: slide,
              child: Material(
                color: p.ink,
                borderRadius: BorderRadius.circular(26),
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 13,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          widget.message,
                          style: pvFont(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: p.bg1,
                          ),
                        ),
                      ),
                      if (widget.actionLabel != null &&
                          widget.onAction != null) ...[
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () {
                            widget.onAction!();
                            _dismiss();
                          },
                          child: Text(
                            widget.actionLabel!,
                            style: pvFont(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: p.bg1,
                              decoration: TextDecoration.underline,
                              decorationColor: p.bg1,
                            ),
                          ),
                        ),
                      ],
                    ],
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

/// Barra superior fija con difuminación suave (`BackdropFilter`) al hacer scroll.
/// Mantiene el título y el botón Atrás siempre visibles y accesibles.
class PvStickyTopBar extends StatelessWidget {
  const PvStickyTopBar({
    super.key,
    required this.title,
    required this.topInset,
    required this.progress,
    this.showBack = false,
    this.centerTitle = true,
    this.onBack,
    this.trailing,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final double topInset;

  /// Progreso 0..1 del colapso/desplazamiento (0 = arriba del todo, 1 = scrolleado).
  final double progress;
  final bool showBack;
  final bool centerTitle;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final t = progress.clamp(0.0, 1.0);
    final blurSigma = 18.0 * t;
    final barHeight = topInset + 72.0;

    return SizedBox(
      height: barHeight,
      child: Stack(
        children: [
          if (t > 0.01)
            Positioned.fill(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: blurSigma,
                    sigmaY: blurSigma,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          p.bg1.withValues(alpha: 0.90 * t),
                          p.bg1.withValues(alpha: 0.72 * t),
                        ],
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: p.line.withValues(alpha: t),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 20,
            right: 20,
            top: topInset + 14,
            height: 46,
            child: Row(
              children: [
                if (showBack)
                  PvIconButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 26,
                    tooltip: 'Volver',
                    surfaceColor: t > 0.45 ? p.bg3 : p.bg1,
                    onTap: onBack ?? () => Navigator.maybePop(context),
                  )
                else if (centerTitle && trailing != null)
                  const SizedBox(width: 46),
                if (showBack && !centerTitle) const SizedBox(width: 12),
                Expanded(
                  child: IgnorePointer(
                    ignoring: t < 0.25,
                    child: Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 6 * (1 - t)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: centerTitle
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: centerTitle
                                  ? TextAlign.center
                                  : TextAlign.left,
                              style: pvFont(
                                fontSize: 18.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: p.ink,
                              ),
                            ),
                            if (subtitle != null && subtitle!.isNotEmpty)
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: centerTitle
                                    ? TextAlign.center
                                    : TextAlign.left,
                                style: pvFont(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: p.ink2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (trailing != null)
                  trailing!
                else if (showBack && centerTitle)
                  const SizedBox(width: 46),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Página principal de Perfil / Subpantallas siguiendo fielmente el layout del HTML,
/// con cabecera fija con difuminación suave y botón de retroceso siempre accesible.
class PvPage extends StatefulWidget {
  const PvPage({
    super.key,
    required this.title,
    required this.children,
    this.isHub = false,
    this.subtitle,
    this.headerOverlay,
    this.trailing,
    this.bottomExtra = 0,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// `true` para la pantalla principal "Mi perfil" (título a la izquierda, sin botón atrás).
  final bool isHub;

  /// Bloque opcional que se superpone sobre la parte superior de la hoja (ej. `.who` en Hub).
  final Widget? headerOverlay;

  /// Botón o acción fija opcional en la esquina superior derecha.
  final Widget? trailing;

  /// Espacio extra inferior (ej. para despejar la FloatingBottomBar en el tab Perfil).
  final double bottomExtra;

  @override
  State<PvPage> createState() => _PvPageState();
}

class _PvPageState extends State<PvPage> {
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);

  @override
  void dispose() {
    _scrollY.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical) {
      final y = n.metrics.pixels.clamp(0.0, 200.0);
      if ((y - _scrollY.value).abs() > 0.5) {
        _scrollY.value = y;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final mq = MediaQuery.of(context);
    final pad = mq.padding;
    final canPop = !widget.isHub && Navigator.of(context).canPop();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: p.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: p.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.bg1,
        systemNavigationBarIconBrightness:
            p.isDark ? Brightness.light : Brightness.dark,
      ),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          backgroundColor: p.bg,
          resizeToAvoidBottomInset: true,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isCardMode = width >= 600;
              final cardRadius = isCardMode ? 54.0 : 0.0;
              final sheetRadius =
                  isCardMode ? 54.0 : (width <= 420 ? 46.0 : 54.0);
              final outerPad = isCardMode ? (width >= 760 ? 28.0 : 20.0) : 0.0;
              final topInset = isCardMode ? 0.0 : pad.top;
              final bottomInset = isCardMode ? 0.0 : pad.bottom;

              final heroHeight = topInset + (widget.isHub ? 190.0 : 206.0);
              const overlap = 56.0;
              final sheetTop = heroHeight - overlap;
              final minCardHeight = math.max(
                0.0,
                constraints.maxHeight - outerPad * 2,
              );

              final items = <Widget>[
                if (widget.subtitle != null) PvLead(widget.subtitle!),
                ...widget.children,
              ];

              final sheetBody = Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  widget.headerOverlay != null ? 0 : 28,
                  24,
                  34 + bottomInset + widget.bottomExtra,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.headerOverlay != null) widget.headerOverlay!,
                    for (var i = 0; i < items.length; i++)
                      PvRise(
                        index: widget.headerOverlay != null ? i + 1 : i,
                        child: items[i],
                      ),
                  ],
                ),
              );

              final scrollable = NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: SingleChildScrollView(
                  primary: widget.isHub,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: isCardMode
                          ? math.min(900.0, minCardHeight)
                          : minCardHeight,
                    ),
                    child: ColoredBox(
                      color: p.bg1,
                      child: Stack(
                        children: [
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: ValueListenableBuilder<double>(
                              valueListenable: _scrollY,
                              builder: (context, y, _) {
                                final fade =
                                    ((y - 12) / 68).clamp(0.0, 1.0);
                                return PvHero(
                                  height: heroHeight,
                                  title: widget.title,
                                  isHub: widget.isHub,
                                  topInset: topInset,
                                  compactTitle: width <= 420,
                                  titleOpacity: 1.0 - fade,
                                );
                              },
                            ),
                          ),
                          Positioned.fill(
                            top: sheetTop,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.bg1,
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(sheetRadius),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.only(
                              top: widget.headerOverlay != null
                                  ? sheetTop - 32
                                  : sheetTop,
                            ),
                            child: sheetBody,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              final viewport = Stack(
                children: [
                  scrollable,
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _scrollY,
                      builder: (context, y, _) {
                        final t = ((y - 16) / 76).clamp(0.0, 1.0);
                        return PvStickyTopBar(
                          title: widget.title,
                          topInset: topInset,
                          progress: t,
                          showBack: canPop,
                          centerTitle: !widget.isHub,
                          trailing: widget.trailing,
                        );
                      },
                    ),
                  ),
                ],
              );

              if (isCardMode) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: outerPad,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: width >= 760 ? 520 : 440,
                        maxHeight: 920,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.bg1,
                          borderRadius: BorderRadius.circular(cardRadius),
                          border: Border.all(color: p.line, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: p.isDark ? 0.55 : 0.08),
                              blurRadius: 40,
                              offset: const Offset(0, 16),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: viewport,
                      ),
                    ),
                  ),
                );
              }

              return viewport;
            },
          ),
        ),
      ),
    );
  }
}

class PvHero extends StatelessWidget {
  const PvHero({
    super.key,
    required this.height,
    required this.title,
    this.isHub = false,
    this.showBack = false,
    this.topInset = 0,
    this.compactTitle = false,
    this.titleOpacity = 1.0,
  });

  final double height;
  final String title;
  final bool isHub;
  final bool showBack;
  final double topInset;
  final bool compactTitle;
  final double titleOpacity;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final titleSize = isHub ? 32.0 : (compactTitle ? 26.0 : 28.0);

    return SizedBox(
      height: height,
      child: ClipRect(
        child: ColoredBox(
          color: p.bg4,
          child: Stack(
            children: [
              // .hero::before
              Positioned(
                left: -84,
                top: topInset + 70,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    color: p.bg3,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              // .hero::after
              Positioned(
                right: -70,
                top: topInset + 100,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    color: p.line,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              if (showBack)
                Positioned(
                  left: 20,
                  top: topInset + 22,
                  child: PvIconButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 26,
                    tooltip: 'Volver',
                    onTap: () => Navigator.maybePop(context),
                  ),
                ),
              Positioned(
                left: isHub ? 28 : 24,
                right: isHub ? 28 : 24,
                top: topInset + (isHub ? 50 : 84),
                child: Opacity(
                  opacity: titleOpacity.clamp(0.0, 1.0),
                  child: Text(
                    title,
                    textAlign: isHub ? TextAlign.left : TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(
                      fontSize: titleSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.01 * titleSize,
                      height: 1.15,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Feedback de presión `:active` del HTML (`scale(0.92)` / `scale(0.985)`).
class PvPress extends StatefulWidget {
  const PvPress({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.92,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PvPress> createState() => _PvPressState();
}

class _PvPressState extends State<PvPress> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final calm = pvReduceMotion(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: (_down && !calm) ? widget.scale : 1,
        duration: calm ? Duration.zero : const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class PvIconButton extends StatelessWidget {
  const PvIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.iconSize = 22,
    this.surfaceColor,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double iconSize;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final button = PvPress(
      onTap: onTap,
      scale: 0.92,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: surfaceColor ?? p.bg1,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: iconSize, color: p.ink),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class PvIconBox extends StatelessWidget {
  const PvIconBox({super.key, required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.bg1,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 20, color: color ?? p.ink),
    );
  }
}

class PvCard extends StatelessWidget {
  const PvCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(kPvBig)),
    this.padding = EdgeInsets.zero,
    this.onTap,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Material(
      color: p.bg3,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        hoverColor: p.bg4,
        highlightColor: p.bg4,
        splashFactory: NoSplash.splashFactory,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class PvLead extends StatelessWidget {
  const PvLead(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 22),
      child: Text(
        text,
        style: pvFont(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          height: 1.55,
          color: p.ink2,
        ),
      ),
    );
  }
}

class PvSectionTitle extends StatelessWidget {
  const PvSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        text,
        style: pvFont(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: p.ink2,
        ),
      ),
    );
  }
}

class PvItem {
  const PvItem({
    required this.title,
    this.icon,
    this.leading,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.switchValue,
    this.onSwitch,
    this.danger = false,
    this.disabled = false,
  });

  final String title;
  final IconData? icon;
  final Widget? leading;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;
  final bool danger;
  final bool disabled;
}

class PvGroup extends StatelessWidget {
  const PvGroup({
    super.key,
    this.title,
    required this.items,
    this.bottom = 24,
  });

  final String? title;
  final List<PvItem> items;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) PvSectionTitle(title!),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: _PvRowShell(
                item: items[i],
                radius: pvRadiusFor(i, items.length),
              ),
            ),
        ],
      ),
    );
  }
}

class _PvRowShell extends StatelessWidget {
  const _PvRowShell({required this.item, required this.radius});

  final PvItem item;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final onSwitch = item.onSwitch;
    final switchValue = item.switchValue;
    VoidCallback? tap = item.onTap;
    if (tap == null && onSwitch != null && switchValue != null) {
      tap = () => onSwitch(!switchValue);
    }
    if (item.disabled) tap = null;

    final hasLead = item.leading != null || item.icon != null;

    final row = Opacity(
      opacity: item.disabled ? 0.4 : 1,
      child: Material(
        color: p.bg3,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          borderRadius: radius,
          hoverColor: p.bg4,
          highlightColor: p.bg4,
          splashFactory: NoSplash.splashFactory,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 20, 10),
              child: Row(
                children: [
                  if (item.leading != null)
                    item.leading!
                  else if (item.icon != null)
                    PvIconBox(icon: item.icon!),
                  if (hasLead) const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: pvFont(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            color: item.danger ? p.danger : p.ink,
                          ),
                        ),
                        if (item.subtitle != null &&
                            item.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            item.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: pvFont(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              height: 1.35,
                              color: p.ink3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (item.value != null && item.value!.isNotEmpty)
                    Flexible(
                      flex: 0,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Text(
                          item.value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pvFont(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: p.ink3,
                          ),
                        ),
                      ),
                    ),
                  if (item.trailing != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: item.trailing!,
                    ),
                  if (switchValue != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: PvSwitch(value: switchValue),
                    ),
                  if (item.chevron)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: p.ink3,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (tap == null) return row;
    return PvPress(scale: 0.985, onTap: tap, child: IgnorePointer(child: row));
  }
}

/// Switch exacto del HTML: pista 52x30, perilla 22x22 con curva `cubic-bezier(.3, 1.4, .5, 1)`.
class PvSwitch extends StatelessWidget {
  const PvSwitch({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);
    return AnimatedContainer(
      duration: calm ? Duration.zero : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 52,
      height: 30,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: value ? p.acc : p.bg1,
        borderRadius: BorderRadius.circular(15),
      ),
      child: AnimatedAlign(
        duration: calm ? Duration.zero : const Duration(milliseconds: 220),
        curve: kPvSpring,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: value ? p.on : p.ink3,
          ),
        ),
      ),
    );
  }
}

enum PvTone { primary, ghost, danger }

/// Botón `.btn` del HTML (`height: 68`, `border-radius: 34`, `fontSize: 17`, `w700`).
class PvButton extends StatelessWidget {
  const PvButton({
    super.key,
    required this.label,
    this.onTap,
    this.tone = PvTone.primary,
    this.icon,
    this.loading = false,
    this.marginTop = 20,
  });

  final String label;
  final VoidCallback? onTap;
  final PvTone tone;
  final IconData? icon;
  final bool loading;
  final double marginTop;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final enabled = onTap != null && !loading;
    final (bg, fg) = switch (tone) {
      PvTone.primary => (p.acc, p.on),
      PvTone.ghost => (p.bg3, p.ink),
      PvTone.danger => (p.bg3, p.danger),
    };

    return Padding(
      padding: EdgeInsets.only(top: marginTop),
      child: Opacity(
        opacity: onTap == null && !loading ? 0.35 : 1,
        child: PvPress(
          onTap: enabled ? onTap : null,
          scale: 0.985,
          child: Container(
            width: double.infinity,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(34),
            ),
            child: loading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: fg,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 21, color: fg),
                        const SizedBox(width: 12),
                      ],
                      Text(
                        label,
                        style: pvFont(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: fg,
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

/// Píldora `.pill` del HTML (`height: 38`, `border-radius: 19`).
class PvPill extends StatelessWidget {
  const PvPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.surface3 = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool surface3;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPress(
      onTap: onTap,
      scale: 0.95,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: surface3 ? p.bg3 : p.bg1,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: p.ink),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: pvFont(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila clave-valor `.kv` del HTML (`minHeight: 58`, radios `31/8` .. `8/31`, `gap: 4`).
class PvKvList extends StatelessWidget {
  const PvKvList({super.key, required this.rows, this.bottom = 0});

  final List<PvKvRow> rows;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Container(
                constraints: const BoxConstraints(minHeight: 58),
                padding: const EdgeInsets.fromLTRB(22, 12, 18, 12),
                decoration: BoxDecoration(
                  color: p.bg3,
                  borderRadius: pvRadiusFor(i, rows.length),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      rows[i].label,
                      style: pvFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: p.ink3,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: rows[i].trailing ??
                          Text(
                            rows[i].value ?? '',
                            textAlign: TextAlign.right,
                            style: pvFont(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: p.ink,
                            ),
                          ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class PvKvRow {
  const PvKvRow({required this.label, this.value, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;
}

class PvAvatar extends StatelessWidget {
  const PvAvatar({
    super.key,
    this.size = 112,
    this.avatarBytes,
    this.imagePath,
    this.photoUrl,
    required this.fallbackInitial,
    this.onTap,
  });

  final double size;
  final Uint8List? avatarBytes;
  final String? imagePath;
  final String? photoUrl;
  final String fallbackInitial;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    ImageProvider<Object>? imageProvider;
    if (avatarBytes != null && avatarBytes!.isNotEmpty) {
      imageProvider = MemoryImage(avatarBytes!);
    } else if (!kIsWeb && imagePath != null && imagePath!.isNotEmpty) {
      final f = File(imagePath!);
      if (f.existsSync()) imageProvider = FileImage(f);
    } else if (photoUrl != null && photoUrl!.isNotEmpty) {
      imageProvider = NetworkImage(photoUrl!);
    }

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.ink,
        image: imageProvider != null
            ? DecorationImage(image: imageProvider, fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: imageProvider == null
          ? Text(
              fallbackInitial,
              style: pvFont(
                fontSize: size * 0.32,
                fontWeight: FontWeight.w700,
                color: p.bg1,
              ),
            )
          : null,
    );

    if (onTap == null) return avatar;
    return PvPress(scale: 0.95, onTap: onTap, child: avatar);
  }
}

/// Campo de texto `.field` del HTML (`height: 62`, `borderRadius: 31`, foco con anillo `2px solid ink`).
class PvField extends StatefulWidget {
  const PvField({
    super.key,
    required this.controller,
    required this.hint,
    this.focusNode,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.readOnly = false,
    this.invalid = false,
    this.autofocus = false,
    this.onTap,
    this.onSubmitted,
    this.onChanged,
    this.prefix,
    this.suffix,
    this.borderRadius = const BorderRadius.all(Radius.circular(kPvBig)),
  });

  final TextEditingController controller;
  final String hint;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool readOnly;
  final bool invalid;
  final bool autofocus;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Widget? prefix;
  final Widget? suffix;
  final BorderRadius borderRadius;

  @override
  State<PvField> createState() => _PvFieldState();
}

class _PvFieldState extends State<PvField> {
  FocusNode? _internalNode;
  bool _focused = false;

  FocusNode get _node => widget.focusNode ?? (_internalNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
    _focused = _node.hasFocus;
  }

  @override
  void didUpdateWidget(covariant PvField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalNode)?.removeListener(_onFocusChange);
      _node.addListener(_onFocusChange);
      _focused = _node.hasFocus;
    }
  }

  void _onFocusChange() {
    if (mounted && _focused != _node.hasFocus) {
      setState(() => _focused = _node.hasFocus);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    _internalNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final ringColor = widget.invalid
        ? p.ink2
        : (_focused && !widget.readOnly ? p.ink : Colors.transparent);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 62,
      padding: EdgeInsets.only(
        left: widget.prefix != null ? 18 : 24,
        right: widget.suffix != null ? 14 : 24,
      ),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: p.bg3,
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: ringColor,
          width: ringColor == Colors.transparent ? 0 : 2,
        ),
      ),
      child: Row(
        children: [
          if (widget.prefix != null) ...[
            widget.prefix!,
            const SizedBox(width: 12),
          ],
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _node,
              readOnly: widget.readOnly,
              enabled: !widget.readOnly,
              autofocus: widget.autofocus,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              obscureText: widget.obscureText,
              onTap: widget.onTap,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              cursorColor: p.ink,
              style: pvFont(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                color: widget.readOnly ? p.ink3 : p.ink,
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: pvFont(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: p.ink3,
                ),
                isCollapsed: true,
                filled: false,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
              ),
            ),
          ),
          if (widget.suffix != null) ...[
            const SizedBox(width: 8),
            widget.suffix!,
          ],
        ],
      ),
    );
  }
}
