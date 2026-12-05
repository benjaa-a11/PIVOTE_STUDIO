import 'package:flutter/material.dart';

/// Movimiento corto y funcional. Respeta la preferencia de reducir animaciones
/// y la configuración de accesibilidad del sistema.
class AppMotion {
  AppMotion._();

  static const Duration micro = Duration(milliseconds: 120);
  static const Duration standard = Duration(milliseconds: 200);
  static const Duration panel = Duration(milliseconds: 320);

  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;

  static Duration duration(
    BuildContext context,
    Duration requested, {
    bool reduce = false,
  }) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    return disabled || reduce ? Duration.zero : requested;
  }

  static Duration microFor(BuildContext context, {bool reduce = false}) =>
      duration(context, micro, reduce: reduce);

  static Duration standardFor(BuildContext context, {bool reduce = false}) =>
      duration(context, standard, reduce: reduce);

  static Duration panelFor(BuildContext context, {bool reduce = false}) =>
      duration(context, panel, reduce: reduce);
}
