import 'package:flutter/material.dart';

/// [IndexedStack] animado de alto rendimiento para navegación entre pestañas (Pivote v5.0).
///
/// Conserva el estado y posición de scroll de todas las pestañas mientras ejecuta
/// una transición espacial suave estilo iOS 26 (`cubic-bezier(.2, .8, .2, 1)`:
/// entrada vertical sutil + fade + micro-escala).
class AnimatedIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;
  final Curve curve;

  const AnimatedIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 165),
    this.curve = const Cubic(0.2, 0.8, 0.2, 1.0),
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
    final isolatedChildren = List<Widget>.generate(
      widget.children.length,
      (i) => TickerMode(
        enabled: i == _currentIndex,
        child: RepaintBoundary(child: widget.children[i]),
      ),
      growable: false,
    );

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, child) {
        final t = _curved.value.clamp(0.0, 1.0);
        if (t >= 0.999) {
          return child!;
        }
        final dx = (1.0 - t) * 5.0 * _direction;
        final opacity = (0.86 + (0.14 * t)).clamp(0.0, 1.0);
        return FadeTransition(
          opacity: AlwaysStoppedAnimation<double>(opacity),
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: child,
          ),
        );
      },
      child: IndexedStack(
        index: _currentIndex,
        children: isolatedChildren,
      ),
    );
  }
}
