import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_motion.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_radius.dart';
import 'package:pivote/core/theme/app_spacing.dart';

/// Modal sheet with safe-area, keyboard-inset and scrolling support.
class PivoteModalSheet {
  PivoteModalSheet._();

  static Future<T?> show<T>({
    required BuildContext context,
    required Widget child,
    bool isScrollControlled = true,
    bool scrollable = true,
    bool showDragHandle = true,
    bool useSafeArea = true,
  }) {
    final shape = const ContinuousRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    );

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      backgroundColor: Colors.transparent,
      barrierColor: AppTheme.barrierColor(context),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) {
        final content = Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: scrollable
              ? SingleChildScrollView(child: child)
              : child,
        );

        return AnimatedPadding(
          duration: AppMotion.standardFor(sheetContext),
          curve: AppMotion.enter,
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppMetrics.sheetMaxWidth),
              child: Material(
                color: Theme.of(sheetContext).colorScheme.surface,
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: SafeArea(
                  top: false,
                  child: content,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Standard dialog shell. Use [show] to get consistent width and theme shape.
class PivoteDialog extends StatelessWidget {
  final Widget child;

  const PivoteDialog({
    super.key,
    required this.child,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (dialogContext) => PivoteDialog(
        child: builder(dialogContext),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppMetrics.dialogMaxWidth,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: child,
        ),
      ),
    );
  }
}
