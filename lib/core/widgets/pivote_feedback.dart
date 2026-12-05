import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_radius.dart';
import 'package:pivote/core/theme/app_spacing.dart';
import 'package:pivote/core/widgets/pivote_buttons.dart';

/// Static skeleton block. It avoids unnecessary animation and is automatically
/// excluded from screen-reader traversal.
class PivoteSkeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final bool circular;

  const PivoteSkeleton({
    super.key,
    this.width,
    this.height = AppMetrics.skeletonLineHeight,
    this.radius = AppRadius.xs,
    this.circular = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;

    return Semantics(
      container: true,
      excludeSemantics: true,
      child: SizedBox(
        width: circular ? height : width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            shape: circular ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circular ? null : BorderRadius.circular(radius),
          ),
        ),
      ),
    );
  }
}

/// Builder-based skeleton list, backed by ListView.builder for large lists.
class PivoteSkeletonList extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;
  final double separatorHeight;

  const PivoteSkeletonList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
    this.separatorHeight = AppSpacing.md,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: padding,
      itemCount: itemCount,
      itemBuilder: itemBuilder,
      separatorBuilder: (_, __) => SizedBox(height: separatorHeight),
    );
  }
}

/// Empty content state with a neutral illustration and optional primary action.
class PivoteEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const PivoteEmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return _PivoteStateContent(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

/// Error state with a retry action. The caller owns the retry operation.
class PivoteErrorState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onRetry;

  const PivoteErrorState({
    super.key,
    this.icon = Icons.error_outline_rounded,
    required this.title,
    required this.message,
    this.actionLabel = 'Reintentar',
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return _PivoteStateContent(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onRetry,
      isError: true,
    );
  }
}

class _PivoteStateContent extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  const _PivoteStateContent({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = isError ? colors.error : colors.onSurfaceVariant;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xxl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppMetrics.stateContentMaxWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: AppMetrics.stateIconContainer,
                height: AppMetrics.stateIconContainer,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: AppMetrics.stateIconSize,
                  color: foreground,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              if (onAction != null && actionLabel != null) ...[
                const SizedBox(height: AppSpacing.lg),
                PivotePrimaryButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
