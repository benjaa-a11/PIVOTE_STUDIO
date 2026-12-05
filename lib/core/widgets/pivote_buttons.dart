import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_motion.dart';
import 'package:pivote/core/theme/app_radius.dart';
import 'package:pivote/core/theme/app_spacing.dart';
import 'package:pivote/core/widgets/pivote_press_scale.dart';

/// Primary action. Loading and disabled states share the native Material
/// button semantics and focus handling.
class PivotePrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expand;

  const PivotePrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final indicatorColor = Theme.of(context).filledButtonTheme.style?.foregroundColor?.resolve(const <WidgetState>{}) ?? Theme.of(context).colorScheme.onPrimary;
    final button = FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, AppMetrics.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        animationDuration: AppMotion.micro,
        shape: const ContinuousRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
      ),
      child: _PivoteButtonContent(
        label: label,
        icon: icon,
        loading: loading,
        indicatorColor: indicatorColor,
      ),
    );

    return PivotePressScale(
      enabled: onPressed != null && !loading,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

/// Secondary action with a quiet outline, suitable for non-primary choices.
class PivoteSecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expand;

  const PivoteSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final indicatorColor = Theme.of(context).outlinedButtonTheme.style?.foregroundColor?.resolve(const <WidgetState>{}) ?? Theme.of(context).colorScheme.onSurface;
    final button = OutlinedButton(
      onPressed: loading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, AppMetrics.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        animationDuration: AppMotion.micro,
        shape: const ContinuousRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
      ),
      child: _PivoteButtonContent(
        label: label,
        icon: icon,
        loading: loading,
        indicatorColor: indicatorColor,
      ),
    );

    return PivotePressScale(
      enabled: onPressed != null && !loading,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

/// Tertiary text action for low-emphasis actions and inline actions.
class PivoteTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  const PivoteTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final indicatorColor = Theme.of(context).textButtonTheme.style?.foregroundColor?.resolve(const <WidgetState>{}) ?? Theme.of(context).colorScheme.primary;
    return PivotePressScale(
      enabled: onPressed != null && !loading,
      child: TextButton(
        onPressed: loading ? null : onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(AppMetrics.minimumTouchTarget, AppMetrics.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          animationDuration: AppMotion.micro,
          shape: const ContinuousRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm)),
          ),
        ),
        child: _PivoteButtonContent(
          label: label,
          icon: icon,
          loading: loading,
          compact: true,
          indicatorColor: indicatorColor,
        ),
      ),
    );
  }
}

/// Circular icon action with a 48px target and an explicit accessible tooltip.
class PivoteCircularIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final bool destructive;

  const PivoteCircularIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = destructive ? colors.error : colors.onSurface;

    return PivotePressScale(
      enabled: onPressed != null,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: AppMetrics.iconSize),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppMetrics.circularIconButtonSize),
          fixedSize: const Size.square(AppMetrics.circularIconButtonSize),
          padding: EdgeInsets.zero,
          foregroundColor: selected ? colors.onPrimaryContainer : foreground,
          backgroundColor: selected
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          disabledForegroundColor: colors.onSurface.withValues(alpha: 0.38),
          shape: const CircleBorder(),
        ),
      ),
    );
  }
}

class _PivoteButtonContent extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool loading;
  final bool compact;
  final Color indicatorColor;

  const _PivoteButtonContent({
    required this.label,
    required this.icon,
    required this.loading,
    this.compact = false,
    required this.indicatorColor,
  });

  @override
  Widget build(BuildContext context) {
    final gap = compact ? AppSpacing.xxs : AppSpacing.xs;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: AppMetrics.progressIndicatorSize,
            height: AppMetrics.progressIndicatorSize,
            child: CircularProgressIndicator(
              strokeWidth: AppMetrics.progressStrokeWidth,
              color: indicatorColor,
            ),
          )
        else if (icon != null)
          Icon(icon, size: AppMetrics.iconSize),
        if (loading || icon != null) SizedBox(width: gap),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
