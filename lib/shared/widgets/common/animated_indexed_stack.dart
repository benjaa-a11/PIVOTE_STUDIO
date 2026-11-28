import 'package:flutter/material.dart';
import 'package:pivote/core/theme/v5_design_system.dart';

/// [IndexedStack] animado de alto rendimiento para navegación entre pestañas (Pivote v5.0).
///
/// Conserva el estado y posición de scroll de todas las pestañas mientras ejecuta
/// una transición espacial direccional suave (fade + micro-deslizamiento + escala).
class AnimatedIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;
  final Curve curve;

  const AnimatedIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 260),
    this.curve = V5Motion.springOut,
  });

  @override
  State<AnimatedIndexedStack> createState() => _AnimatedIndexedStackState();
}

class _AnimatedIndexedStackState extends State<AnimatedIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _curved;
  int _currentIndex = 0;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.index;
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _curved = CurvedAnimation(parent: _controller, curve: widget.curve);
  }

  @override
  void didUpdateWidget(AnimatedIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != _currentIndex) {
      _direction = widget.index > _currentIndex ? 1.0 : -1.0;
      _currentIndex = widget.index;
      final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (disable) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curved,
      builder: (context, child) {
        final t = _curved.value.clamp(0.0, 1.0);
        final dx = (1.0 - t) * 10.0 * _direction;
        final scale = 0.99 + (0.01 * t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
      child: IndexedStack(
        index: _currentIndex,
        children: widget.children,
      ),
    );
  }
}
