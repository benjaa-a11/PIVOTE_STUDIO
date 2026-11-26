import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';

/// Menú contextual de selección de texto de Pivote (100% en español, cristal
/// esmerilado adaptativo, respuesta háptica y posicionamiento inteligente).
class PivoteContextMenu {
  PivoteContextMenu._();

  /// Constructor para `TextField` y `TextFormField`.
  static Widget editableTextBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    final items = editableTextState.contextMenuButtonItems;
    if (items.isEmpty) return const SizedBox.shrink();

    return _PivoteSelectionToolbar(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  /// Constructor para `SelectionArea` / `SelectableText`.
  static Widget selectableRegionBuilder(
    BuildContext context,
    SelectableRegionState selectableRegionState,
  ) {
    final items = selectableRegionState.contextMenuButtonItems;
    if (items.isEmpty) return const SizedBox.shrink();

    return _PivoteSelectionToolbar(
      anchors: selectableRegionState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  static String _spanishLabelFor(ContextMenuButtonItem item) {
    switch (item.type) {
      case ContextMenuButtonType.cut:
        return 'Cortar';
      case ContextMenuButtonType.copy:
        return 'Copiar';
      case ContextMenuButtonType.paste:
        return 'Pegar';
      case ContextMenuButtonType.selectAll:
        return 'Seleccionar todo';
      case ContextMenuButtonType.delete:
        return 'Eliminar';
      case ContextMenuButtonType.lookUp:
        return 'Consultar';
      case ContextMenuButtonType.searchWeb:
        return 'Buscar';
      case ContextMenuButtonType.share:
        return 'Compartir';
      case ContextMenuButtonType.liveTextInput:
        return 'Escanear texto';
      case ContextMenuButtonType.custom:
        final raw = (item.label ?? '').trim();
        if (raw.isEmpty) return 'Acción';
        switch (raw.toLowerCase()) {
          case 'cut':
            return 'Cortar';
          case 'copy':
            return 'Copiar';
          case 'paste':
            return 'Pegar';
          case 'select all':
            return 'Seleccionar todo';
          case 'share':
          case 'share...':
            return 'Compartir';
          case 'delete':
            return 'Eliminar';
          default:
            return raw;
        }
    }
  }

  static IconData? _iconFor(ContextMenuButtonType type) {
    switch (type) {
      case ContextMenuButtonType.cut:
        return Icons.content_cut_rounded;
      case ContextMenuButtonType.copy:
        return Icons.content_copy_rounded;
      case ContextMenuButtonType.paste:
        return Icons.content_paste_rounded;
      case ContextMenuButtonType.selectAll:
        return Icons.select_all_rounded;
      case ContextMenuButtonType.delete:
        return Icons.backspace_outlined;
      case ContextMenuButtonType.share:
        return Icons.ios_share_rounded;
      case ContextMenuButtonType.searchWeb:
      case ContextMenuButtonType.lookUp:
        return Icons.search_rounded;
      case ContextMenuButtonType.liveTextInput:
        return Icons.document_scanner_outlined;
      case ContextMenuButtonType.custom:
        return null;
    }
  }
}

class _PivoteSelectionToolbar extends StatelessWidget {
  final TextSelectionToolbarAnchors anchors;
  final List<ContextMenuButtonItem> buttonItems;

  const _PivoteSelectionToolbar({
    required this.anchors,
    required this.buttonItems,
  });

  @override
  Widget build(BuildContext context) {
    final paddingAbove = MediaQuery.paddingOf(context).top + 12.0;

    return CustomSingleChildLayout(
      delegate: TextSelectionToolbarLayoutDelegate(
        anchorAbove: anchors.primaryAnchor - const Offset(0, 10),
        anchorBelow:
            (anchors.secondaryAnchor ?? anchors.primaryAnchor) +
                const Offset(0, 14),
        fitsAbove: anchors.primaryAnchor.dy >= paddingAbove + 52.0,
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 170),
        curve: AppAnimations.appleSpringEase,
        builder: (context, value, child) {
          return Opacity(
            opacity: value.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.92 + (0.08 * value),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          );
        },
        child: _ToolbarGlassBar(buttonItems: buttonItems),
      ),
    );
  }
}

class _ToolbarGlassBar extends StatelessWidget {
  final List<ContextMenuButtonItem> buttonItems;

  const _ToolbarGlassBar({required this.buttonItems});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final borderRadius = BorderRadius.circular(14);
    final maxWidth = (MediaQuery.sizeOf(context).width - 24).clamp(180.0, 440.0);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.56 : 0.14),
              blurRadius: 24,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: accent.withValues(alpha: isDark ? 0.12 : 0.06),
              blurRadius: 16,
              spreadRadius: -4,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Material(
              color: isDark
                  ? AppColors.darkBg2.withValues(alpha: 0.94)
                  : AppColors.lightBg1.withValues(alpha: 0.96),
              shape: RoundedRectangleBorder(
                borderRadius: borderRadius,
                side: BorderSide(
                  color: isDark
                      ? AppColors.darkBorder2
                      : AppColors.lightBorder2,
                  width: 1.0,
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: IntrinsicHeight(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < buttonItems.length; i++) ...[
                        if (i > 0)
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            indent: 7,
                            endIndent: 7,
                            color: AppTheme.border(context),
                          ),
                        _ToolbarActionChip(item: buttonItems[i]),
                      ],
                    ],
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

class _ToolbarActionChip extends StatefulWidget {
  final ContextMenuButtonItem item;

  const _ToolbarActionChip({required this.item});

  @override
  State<_ToolbarActionChip> createState() => _ToolbarActionChipState();
}

class _ToolbarActionChipState extends State<_ToolbarActionChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final label = PivoteContextMenu._spanishLabelFor(widget.item);
    final icon = PivoteContextMenu._iconFor(widget.item.type);
    final accent = AppTheme.accent(context);
    final isPrimaryPaste = widget.item.type == ContextMenuButtonType.paste;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.item.onPressed?.call();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: _pressed
              ? AppTheme.accentDim(context)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14.5,
                color: _pressed || isPrimaryPaste
                    ? accent
                    : AppTheme.textSecondary(context),
              ),
              const SizedBox(width: 5.5),
            ],
            Text(
              label,
              style: AppFont.primary(
                fontSize: 12.8,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: _pressed
                    ? accent
                    : AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
