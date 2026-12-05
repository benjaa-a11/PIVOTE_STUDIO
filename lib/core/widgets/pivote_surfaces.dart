import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_radius.dart';
import 'package:pivote/core/theme/app_spacing.dart';
import 'package:pivote/core/widgets/pivote_press_scale.dart';

/// Quiet, bordered surface for general content. This component is intentionally
/// separate from ChannelCard and MatchCard: those product surfaces keep their
/// current visual treatment.
class PivoteCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  const PivoteCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = AppRadius.md,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: borderColor ?? colors.outlineVariant,
        width: AppMetrics.borderWidth,
      ),
    );

    final surface = Material(
      color: color ?? colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              customBorder: shape,
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );

    return PivotePressScale(
      enabled: onTap != null,
      child: surface,
    );
  }
}

/// Neutral metadata label. Accent colors are opt-in for exceptional emphasis.
class PivoteLabel extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const PivoteLabel({
    super.key,
    required this.text,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: AppMetrics.smallIconSize,
                color: foregroundColor ?? colors.onSurfaceVariant),
            const SizedBox(width: AppSpacing.xxs),
          ],
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foregroundColor ?? colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Standard list row with Material focus, ripple and semantic tap behaviour.
class PivoteListItem extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  const PivoteListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final shape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
    );

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      minLeadingWidth: AppMetrics.iconSize,
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      shape: shape,
      minVerticalPadding: AppSpacing.xs,
    );
  }
}
