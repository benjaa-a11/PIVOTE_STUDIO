import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_motion.dart';

/// Press feedback shared by interactive Pivote controls.
///
/// Uses a short implicit scale animation, avoids a manual ticker/controller,
/// and turns itself off when the system requests reduced motion.
class PivotePressScale extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double scale;

  const PivotePressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = AppMotion.pressScale,
  });

  @override
  State<PivotePressScale> createState() => _PivotePressScaleState();
}

class _PivotePressScaleState extends State<PivotePressScale> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (!mounted || _pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final active = widget.enabled && !reduceMotion;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: active ? (_) => _setPressed(true) : null,
      onPointerUp: active ? (_) => _setPressed(false) : null,
      onPointerCancel: active ? (_) => _setPressed(false) : null,
      child: AnimatedScale(
        scale: active && _pressed ? widget.scale : 1,
        duration: AppMotion.microFor(context),
        curve: AppMotion.enter,
        child: widget.child,
      ),
    );
  }
}
