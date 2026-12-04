import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';

/// Tipo de micro-animación al activar cada pestaña en el dock Liquid Glass.
enum NavTabPopKind {
  hop,
  roll,
  wiggle,
}

/// Barra inferior flotante **Liquid Glass** de **Pivote v5.0** (inspirada en iOS 26
/// `swiftui-liquid-glass` y `liquid-glass-motion`).
///
/// Implementa:
/// - Cápsula de vidrio esmerilado (`border-radius: 999px`) con borde especular diagonal
///   (`LiquidGlassRimPainter`) y luz radial que sigue al dedo o cursor.
/// - Lente indicadora tintada con los colores oficiales de Pivote (`#A855F7` / `#7E22CE`),
///   estiramiento orgánico con resorte físico amortiguado ($\zeta = 0.72$, $\omega = 15$),
///   barrido de brillo diagonal (`shine`) y desvanecimiento limpio al saltar >1 pestaña.
/// - Interacción táctil continua: presionar agranda e ilumina la lente, arrastrar el
///   dedo desliza la selección entre pestañas con respuesta háptica sutil y soltar confirma.
class FloatingBottomBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<FloatingBottomBarItem> items;

  FloatingBottomBar({
    super.key,
    int? currentIndex,
    int? selectedIndex,
    ValueChanged<int>? onTap,
    ValueChanged<int>? onDestinationSelected,
    List<FloatingBottomBarItem>? items,
    List<FloatingBottomBarItem>? destinations,
  })  : currentIndex = selectedIndex ?? currentIndex ?? 0,
        onTap = onDestinationSelected ?? onTap ?? ((_) {}),
        items = destinations ?? items ?? const [];

  @override
  State<FloatingBottomBar> createState() => _FloatingBottomBarState();
}

class _FloatingBottomBarState extends State<FloatingBottomBar>
    with TickerProviderStateMixin {
  static const double _dockPad = 5.0;
  static const double _tabHeight = 48.0;

  // Resorte físico exacto equivalente a spring(zeta: 0.72, omega: 15):
  // k = omega^2 = 225, c = 2 * zeta * omega = 21.6
  static const SpringDescription _pillSpring = SpringDescription(
    mass: 1.0,
    stiffness: 225.0,
    damping: 21.6,
  );

  late final AnimationController _entranceCtrl;
  late final AnimationController _moveCtrl;
  late final AnimationController _jumpCtrl;
  late final AnimationController _pressCtrl;
  late final AnimationController _shineCtrl;
  late final AnimationController _popCtrl;

  int _pillIndex = 0;
  double _fromIndex = 0.0;
  double _toIndex = 0.0;
  double _stretchAmount = 0.0;
  bool _isMultiJump = false;
  int _pendingJumpTarget = 0;

  bool _isPressed = false;
  bool _isHovering = false;
  int _dragHoverIndex = 0;
  double? _pointerX;
  int? _activePointerId;
  Offset? _downPosition;
  bool _didDragAcrossTabs = false;

  int _poppingTabIndex = -1;

  @override
  void initState() {
    super.initState();
    final initial = _clampIdx(widget.currentIndex);
    _pillIndex = initial;
    _fromIndex = initial.toDouble();
    _toIndex = initial.toDouble();
    _dragHoverIndex = initial;

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    _moveCtrl = AnimationController.unbounded(vsync: this, value: 1.0);
    _jumpCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1.0,
    );
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
    _popCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_reduceMotion) {
        _entranceCtrl.value = 1.0;
      } else {
        _entranceCtrl.forward();
      }
    });
  }

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  int _clampIdx(int idx) {
    final count = widget.items.isEmpty ? 1 : widget.items.length;
    return idx.clamp(0, count - 1);
  }

  @override
  void didUpdateWidget(covariant FloatingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _clampIdx(widget.currentIndex);
    if (next != _pillIndex && !_isPressed) {
      _movePillTo(next, triggerPop: true);
    } else if (oldWidget.currentIndex != widget.currentIndex &&
        next == _pillIndex &&
        oldWidget.currentIndex != next) {
      _triggerTabPop(next);
    }
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _moveCtrl.dispose();
    _jumpCtrl.dispose();
    _pressCtrl.dispose();
    _shineCtrl.dispose();
    _popCtrl.dispose();
    super.dispose();
  }

  double get _currentVisualIndex {
    if (_isMultiJump) {
      return _toIndex;
    }
    final t = _moveCtrl.value;
    return _fromIndex + (_toIndex - _fromIndex) * t;
  }

  void _snapPill(int index) {
    _moveCtrl.stop();
    _jumpCtrl.stop();
    setState(() {
      _isMultiJump = false;
      _pillIndex = index;
      _fromIndex = index.toDouble();
      _toIndex = index.toDouble();
      _stretchAmount = 0.0;
      _moveCtrl.value = 1.0;
      _jumpCtrl.value = 1.0;
    });
  }

  void _triggerShine() {
    if (_reduceMotion) return;
    _shineCtrl.forward(from: 0.0);
  }

  void _triggerTabPop(int index) {
    if (_reduceMotion) return;
    setState(() => _poppingTabIndex = index);
    _popCtrl.forward(from: 0.0);
  }

  void _movePillTo(int target, {bool triggerPop = false}) {
    final safeTarget = _clampIdx(target);
    if (safeTarget == _pillIndex) {
      if (triggerPop) _triggerTabPop(safeTarget);
      return;
    }

    if (_reduceMotion) {
      _snapPill(safeTarget);
      return;
    }

    final distance = (safeTarget - _pillIndex).abs();
    _moveCtrl.stop();
    _jumpCtrl.stop();

    // Salto de más de un lugar: se desvanece en el origen y aparece con resorte en el destino
    if (distance > 1 && !_isPressed) {
      final origin = _currentVisualIndex;
      _pillIndex = safeTarget;
      _pendingJumpTarget = safeTarget;
      setState(() {
        _isMultiJump = true;
        _fromIndex = origin;
        _toIndex = origin;
        _stretchAmount = 0.0;
      });
      _jumpCtrl.duration = const Duration(milliseconds: 130);
      _jumpCtrl.reverse(from: 1.0).then((_) {
        if (!mounted || !_isMultiJump || _pendingJumpTarget != safeTarget) {
          return;
        }
        setState(() {
          _fromIndex = safeTarget.toDouble();
          _toIndex = safeTarget.toDouble();
        });
        _jumpCtrl.duration = const Duration(milliseconds: 420);
        _jumpCtrl.forward(from: 0.0);
        _triggerShine();
      });
      if (triggerPop) _triggerTabPop(safeTarget);
      return;
    }

    // Desplazamiento contiguo o arrastre: lente con resorte físico y ligero estiramiento
    final startVisual = _currentVisualIndex;
    final span = (safeTarget - startVisual).abs();
    setState(() {
      _isMultiJump = false;
      _jumpCtrl.value = 1.0;
      _fromIndex = startVisual;
      _toIndex = safeTarget.toDouble();
      _pillIndex = safeTarget;
      _stretchAmount = (0.16 + span * 0.07).clamp(0.14, 0.42);
    });

    final sim = SpringSimulation(_pillSpring, 0.0, 1.0, 0.0);
    unawaited(_moveCtrl.animateWith(sim));
    _triggerShine();
    if (triggerPop) _triggerTabPop(safeTarget);
  }

  int _indexAtLocalX(double localX, double dockWidth) {
    final count = widget.items.isEmpty ? 1 : widget.items.length;
    final innerW = math.max(1.0, dockWidth - (_dockPad * 2));
    final tabW = innerW / count;
    final raw = ((localX - _dockPad) / tabW).floor();
    return raw.clamp(0, count - 1);
  }

  void _commitSelection(int index) {
    final safeTarget = _clampIdx(index);
    final changed = safeTarget != _clampIdx(widget.currentIndex);
    _movePillTo(safeTarget, triggerPop: changed);
    if (changed) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onTap(safeTarget);
  }

  void _handlePointerDown(PointerDownEvent event, double dockWidth) {
    if (_activePointerId != null) return;
    _activePointerId = event.pointer;
    _downPosition = event.localPosition;
    _didDragAcrossTabs = false;

    final idx = _indexAtLocalX(event.localPosition.dx, dockWidth);
    setState(() {
      _isPressed = true;
      _dragHoverIndex = idx;
      _pointerX = event.localPosition.dx;
    });
    if (!_reduceMotion) {
      _pressCtrl.forward();
    }
  }

  void _handlePointerMove(PointerMoveEvent event, double dockWidth) {
    if (event.pointer != _activePointerId) return;
    final localX = event.localPosition.dx;
    final idx = _indexAtLocalX(localX, dockWidth);

    if (_pointerX == null || (_pointerX! - localX).abs() > 2.5) {
      setState(() {
        _pointerX = localX;
      });
    }

    if (_downPosition != null &&
        (event.localPosition - _downPosition!).distance > 8.0) {
      _didDragAcrossTabs = true;
    }

    if (idx != _dragHoverIndex && _didDragAcrossTabs) {
      _dragHoverIndex = idx;
      _movePillTo(idx);
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _handlePointerUp(PointerUpEvent event, double dockWidth) {
    if (event.pointer != _activePointerId) return;
    _activePointerId = null;

    final targetIdx = _didDragAcrossTabs
        ? _dragHoverIndex
        : _indexAtLocalX(event.localPosition.dx, dockWidth);

    setState(() {
      _isPressed = false;
    });
    if (_reduceMotion) {
      _pressCtrl.value = 0.0;
    } else {
      _pressCtrl.reverse();
    }

    // Verificar que el dedo se haya soltado razonablemente cerca del dock
    final local = event.localPosition;
    final insideVertically = local.dy >= -36 && local.dy <= 94;
    if (insideVertically) {
      _commitSelection(targetIdx);
    } else {
      _movePillTo(_clampIdx(widget.currentIndex));
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointerId) return;
    _activePointerId = null;
    setState(() {
      _isPressed = false;
    });
    if (_reduceMotion) {
      _pressCtrl.value = 0.0;
    } else {
      _pressCtrl.reverse();
    }
    _movePillTo(_clampIdx(widget.currentIndex));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final screenW = MediaQuery.sizeOf(context).width;
    final count = widget.items.isEmpty ? 1 : widget.items.length;
    final selectedIdx = _clampIdx(widget.currentIndex);

    // width: min(calc(100% - 28px), 344px) del diseño Liquid Glass
    final dockWidth = math.min(math.max(220.0, screenW - 28.0), 344.0);
    const dockHeight = _tabHeight + (_dockPad * 2);

    // Colores del vidrio de Pivote (Obsidiana + Violeta Eléctrico en oscuro; Porcelana + Amatista en claro)
    final dockGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x7D2A2040), // --g1 translúcido con matiz amatista de Pivote
              Color(0xAB0C0915), // --g2 obsidiana profunda translúcida
            ],
          )
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.74),
              Colors.white.withValues(alpha: 0.48),
            ],
          );

    const entranceCurve = Cubic(0.2, 1.05, 0.3, 1.0);

    return RepaintBoundary(
      child: Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: bottomInset > 0 ? bottomInset + 10 : 14,
        ),
        child: AnimatedBuilder(
          animation: _entranceCtrl,
          builder: (context, dockChild) {
            if (_reduceMotion || _entranceCtrl.value >= 0.999) {
              return dockChild!;
            }
            final t = entranceCurve.transform(_entranceCtrl.value);
            final opacity = t.clamp(0.0, 1.0);
            final dy = (1.0 - t) * 42.0;
            final scale = 0.92 + (0.08 * t);
            return Opacity(
              opacity: opacity,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: scale,
                  child: dockChild,
                ),
              ),
            );
          },
          child: GestureDetector(
            // Absorbe el arrastre horizontal para que ningún gesto superior compita con la lente
            onHorizontalDragStart: (_) {},
            onHorizontalDragUpdate: (_) {},
            child: MouseRegion(
              onEnter: (_) => setState(() => _isHovering = true),
              onExit: (_) => setState(() => _isHovering = false),
              onHover: (e) {
                if (_pointerX == null ||
                    (_pointerX! - e.localPosition.dx).abs() > 3.0) {
                  setState(() => _pointerX = e.localPosition.dx);
                }
              },
              child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _handlePointerDown(e, dockWidth),
              onPointerMove: (e) => _handlePointerMove(e, dockWidth),
              onPointerUp: (e) => _handlePointerUp(e, dockWidth),
              onPointerCancel: _handlePointerCancel,
              child: Container(
                width: dockWidth,
                height: dockHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.62 : 0.14),
                      blurRadius: 42,
                      spreadRadius: -12,
                      offset: const Offset(0, 20),
                    ),
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                      blurRadius: 14,
                      spreadRadius: -6,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.14 : 0.05),
                      blurRadius: 26,
                      spreadRadius: -8,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                    child: CustomPaint(
                      foregroundPainter: LiquidGlassRimPainter(
                        borderRadius: 999,
                        isDark: isDark,
                        intensity: 1.05,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: dockGradient,
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Luz interna superior/ambiental sutil del dock
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    gradient: RadialGradient(
                                      center: Alignment.center,
                                      radius: 1.2,
                                      colors: [
                                        accent.withValues(
                                          alpha: isDark ? 0.07 : 0.03,
                                        ),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Luz radial que sigue al dedo o cursor (.dock::after)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity:
                                      (_isPressed || _isHovering) ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 240),
                                  child: CustomPaint(
                                    painter: _PointerGlowPainter(
                                      pointerX: _pointerX ?? (dockWidth / 2),
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Lente indicadora Liquid Glass con tinte de marca (.pill)
                            Padding(
                              padding: const EdgeInsets.all(_dockPad),
                              child: LayoutBuilder(
                                builder: (context, innerConstraints) {
                                  final tabW = innerConstraints.maxWidth / count;

                                  return Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      AnimatedBuilder(
                                        animation: Listenable.merge([
                                          _moveCtrl,
                                          _jumpCtrl,
                                          _pressCtrl,
                                          _shineCtrl,
                                        ]),
                                        builder: (context, _) {
                                          final pressT = Curves.easeOutCubic
                                              .transform(_pressCtrl.value);

                                          double left;
                                          double width;
                                          double opacity = 1.0;
                                          double jumpScale = 1.0;

                                          if (_isMultiJump) {
                                            final jumpCurve = _jumpCtrl
                                                        .status ==
                                                    AnimationStatus.reverse
                                                ? Curves.easeIn
                                                : const Cubic(
                                                    0.34,
                                                    1.45,
                                                    0.5,
                                                    1.0,
                                                  );
                                            final jt = jumpCurve
                                                .transform(_jumpCtrl.value);
                                            left = _toIndex * tabW;
                                            width = tabW;
                                            opacity = jt.clamp(0.0, 1.0);
                                            jumpScale = 0.88 + (0.12 * jt);
                                          } else {
                                            final mt = _moveCtrl.value;
                                            final clampedMt =
                                                mt.clamp(0.0, 1.0);
                                            // Curva campana suave que estira la lente a mitad de vuelo (offset ~0.4)
                                            final stretchEnvelope = math.sin(
                                              clampedMt * math.pi,
                                            );
                                            final extraW = tabW *
                                                _stretchAmount *
                                                stretchEnvelope;
                                            final rawLeft = (_fromIndex +
                                                    (_toIndex - _fromIndex) *
                                                        mt) *
                                                tabW;
                                            width = tabW + extraW;
                                            left = (rawLeft - extraW * 0.5)
                                                .clamp(
                                              0.0,
                                              math.max(
                                                0.0,
                                                innerConstraints.maxWidth -
                                                    width,
                                              ),
                                            );
                                          }

                                          // Al presionar, la lente se agranda y se ilumina (.dock.press .pill)
                                          final pressScale =
                                              1.0 + (0.075 * pressT);
                                          final effectiveScale =
                                              jumpScale * pressScale;

                                          return Positioned(
                                            left: left,
                                            top: 0,
                                            bottom: 0,
                                            width: width,
                                            child: IgnorePointer(
                                              child: Opacity(
                                                opacity: opacity,
                                                child: Transform.scale(
                                                  scale: effectiveScale,
                                                  child: _LiquidPillIndicator(
                                                    isDark: isDark,
                                                    accent: accent,
                                                    pressProgress: pressT,
                                                    shineProgress: _shineCtrl
                                                            .isAnimating
                                                        ? Curves.easeOut.transform(
                                                            _shineCtrl.value,
                                                          )
                                                        : -1.0,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),

                                      // Pestañas con iconos propios de Pivote y micro-animaciones
                                      Row(
                                        children: List.generate(
                                          widget.items.length,
                                          (index) {
                                            final item = widget.items[index];
                                            final activeVisual = _isPressed &&
                                                    _didDragAcrossTabs
                                                ? index == _dragHoverIndex
                                                : index == selectedIdx;

                                            return Expanded(
                                              child: _LiquidDockTab(
                                                item: item,
                                                index: index,
                                                isSelected: activeVisual,
                                                popAnimation:
                                                    _poppingTabIndex == index
                                                        ? _popCtrl
                                                        : null,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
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
            ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _LiquidPillIndicator extends StatelessWidget {
  final bool isDark;
  final Color accent;
  final double pressProgress;
  final double shineProgress;

  const _LiquidPillIndicator({
    required this.isDark,
    required this.accent,
    required this.pressProgress,
    required this.shineProgress,
  });

  @override
  Widget build(BuildContext context) {
    final tint = isDark ? V5Colors.violet500 : accent;
    final topAlpha =
        ((isDark ? 0.40 : 0.22) + (0.12 * pressProgress)).clamp(0.0, 0.72);
    final bottomAlpha =
        ((isDark ? 0.17 : 0.10) + (0.08 * pressProgress)).clamp(0.0, 0.48);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tint.withValues(alpha: topAlpha),
            tint.withValues(alpha: bottomAlpha),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: tint.withValues(
              alpha: (isDark ? 0.38 : 0.20) + (0.14 * pressProgress),
            ),
            blurRadius: 24,
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: CustomPaint(
          foregroundPainter: LiquidGlassRimPainter(
            borderRadius: 999,
            isDark: isDark,
            tintColor: isDark ? V5Colors.violet300 : accent,
            intensity: 1.15,
            pressProgress: pressProgress,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Reflejo interno inferior tintado (inset 0 -10px 18px rgb(var(--tint)/.22))
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      tint.withValues(alpha: isDark ? 0.22 : 0.10),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55],
                  ),
                ),
              ),

              // Barrido diagonal especular (.pill.shine::after)
              if (shineProgress >= 0.0 && shineProgress <= 1.0)
                CustomPaint(
                  painter: _PillShinePainter(progress: shineProgress),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PointerGlowPainter extends CustomPainter {
  final double pointerX;
  final bool isDark;

  const _PointerGlowPainter({
    required this.pointerX,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const rx = 140.0;
    const ry = 76.0;

    canvas.save();
    canvas.translate(pointerX.clamp(0.0, size.width), 0.0);
    canvas.scale(rx, ry);

    final shader = ui.Gradient.radial(
      Offset.zero,
      1.0,
      [
        Colors.white.withValues(alpha: isDark ? 0.18 : 0.42),
        Colors.white.withValues(alpha: 0.0),
      ],
      const [0.0, 0.72],
    );

    canvas.drawRect(
      const Rect.fromLTRB(-1.5, -1.0, 1.5, 1.5),
      Paint()..shader = shader,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PointerGlowPainter oldDelegate) {
    return oldDelegate.pointerX != pointerX || oldDelegate.isDark != isDark;
  }
}

class _PillShinePainter extends CustomPainter {
  final double progress;

  const _PillShinePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final fadeOut = (1.0 - progress).clamp(0.0, 1.0);
    final centerFrac = 1.30 - (1.60 * progress); // 130% -> -30%
    final cx = size.width * centerFrac;

    final shader = ui.Gradient.linear(
      Offset(cx - size.width * 0.45, -size.height * 0.2),
      Offset(cx + size.width * 0.45, size.height * 1.2),
      [
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: 0.36 * fadeOut),
        Colors.white.withValues(alpha: 0.0),
      ],
      const [0.25, 0.50, 0.75],
    );

    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _PillShinePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class FloatingBottomBarItem {
  final Widget icon;
  final Widget? activeIcon;
  final String label;
  final NavTabPopKind? popKind;

  FloatingBottomBarItem({
    required dynamic icon,
    dynamic activeIcon,
    required this.label,
    this.popKind,
  })  : icon = icon is IconData ? Icon(icon) : (icon as Widget),
        activeIcon = activeIcon == null
            ? null
            : (activeIcon is IconData
                ? Icon(activeIcon)
                : (activeIcon as Widget));
}

class _LiquidDockTab extends StatelessWidget {
  final FloatingBottomBarItem item;
  final int index;
  final bool isSelected;
  final Animation<double>? popAnimation;

  const _LiquidDockTab({
    required this.item,
    required this.index,
    required this.isSelected,
    this.popAnimation,
  });

  NavTabPopKind get _effectivePopKind {
    if (item.popKind != null) return item.popKind!;
    switch (index) {
      case 1:
        return NavTabPopKind.roll;
      case 2:
        return NavTabPopKind.wiggle;
      default:
        return NavTabPopKind.hop;
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget iconChild = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: KeyedSubtree(
        key: ValueKey<bool>(isSelected),
        child: isSelected && item.activeIcon != null
            ? item.activeIcon!
            : item.icon,
      ),
    );

    if (popAnimation != null) {
      iconChild = AnimatedBuilder(
        animation: popAnimation!,
        builder: (context, child) {
          final t = popAnimation!.value.clamp(0.0, 1.0);
          switch (_effectivePopKind) {
            case NavTabPopKind.hop:
              // 35% { transform: translateY(-5.5px) scale(1.12) }
              double hopEnv;
              if (t < 0.35) {
                hopEnv = Curves.easeOutCubic.transform(t / 0.35);
              } else {
                hopEnv = 1.0 -
                    const Cubic(0.34, 1.45, 0.5, 1.0)
                        .transform((t - 0.35) / 0.65)
                        .clamp(0.0, 1.15);
              }
              return Transform.translate(
                offset: Offset(0, -5.5 * hopEnv),
                child: Transform.scale(
                  scale: 1.0 + (0.12 * hopEnv),
                  child: child,
                ),
              );

            case NavTabPopKind.roll:
              // from { transform: rotate(-200deg) scale(.85) }
              final eased =
                  const Cubic(0.2, 1.18, 0.3, 1.0).transform(t);
              final angle = (-200.0 * math.pi / 180.0) * (1.0 - eased);
              final scale = 0.86 + (0.14 * eased);
              return Transform.rotate(
                angle: angle,
                child: Transform.scale(scale: scale, child: child),
              );

            case NavTabPopKind.wiggle:
              // 25% { -14deg } 50% { 10deg } 75% { -5deg } 100% { 0 }
              final decay = 1.0 - Curves.easeOut.transform(t);
              final angle =
                  math.sin(t * math.pi * 3.0) * (-14.0 * math.pi / 180.0) * decay;
              return Transform.rotate(angle: angle, child: child);
          }
        },
        child: iconChild,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      child: Tooltip(
        message: item.label,
        waitDuration: const Duration(milliseconds: 550),
        child: SizedBox(
          height: 48,
          child: Center(
            child: SizedBox(
              width: 30,
              height: 30,
              child: Center(child: iconChild),
            ),
          ),
        ),
      ),
    );
  }
}
