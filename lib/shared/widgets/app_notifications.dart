import 'package:flutter/material.dart';
import 'package:pivote/core/theme/dialog_styles.dart';
import 'package:pivote/core/theme/v5_design_system.dart';

/// Sistema global de notificaciones Toast flotantes unificado en **Pivote v5.0**.
///
/// Todas las pantallas de la app delegan en [V5Toast] para mostrar una cápsula
/// limpia en cristal oscuro, ópticamente centrada, sin barra de tiempo ni botón
/// de cierre (`X`), descartable con un toque o deslizando hacia arriba.
class AppNotifications {
  AppNotifications._();

  static void showSuccess(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    V5Toast.show(
      context,
      message,
      type: V5ToastType.success,
      duration: duration,
    );
  }

  static void showError(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3400),
  }) {
    V5Toast.show(
      context,
      message,
      type: V5ToastType.error,
      duration: duration,
    );
  }

  static void showWarning(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3100),
  }) {
    V5Toast.show(
      context,
      message,
      type: V5ToastType.warning,
      duration: duration,
    );
  }

  static void showInfo(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 2700),
  }) {
    V5Toast.show(
      context,
      message,
      type: V5ToastType.info,
      duration: duration,
    );
  }

  static void dismiss() => V5Toast.dismiss();

  static void showSnackBar({
    required BuildContext context,
    required String message,
    String? title,
    AppDialogType type = AppDialogType.info,
    Duration duration = const Duration(milliseconds: 2900),
  }) {
    final mapped = switch (type) {
      AppDialogType.success => V5ToastType.success,
      AppDialogType.error => V5ToastType.error,
      AppDialogType.warning => V5ToastType.warning,
      AppDialogType.info => V5ToastType.info,
    };
    V5Toast.show(
      context,
      message,
      type: mapped,
      duration: duration,
    );
  }
}
