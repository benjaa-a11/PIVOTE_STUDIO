import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';

/// Barra contextual de selección de texto **Pivote v5.0** (100% en español,
/// cristal obsidiana esmerilado, respuesta háptica, hover sutil y posicionamiento
/// inteligente sobre/debajo de la selección).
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
    final paddingAbove = MediaQuery.paddingOf(context).top + 14.0;
    final fitsAbove = anchors.primaryAnchor.dy >= paddingAbove + 54.0;

    return CustomSingleChildLayout(
      delegate: TextSelectionToolbarLayoutDelegate(
        anchorAbove: anchors.primaryAnchor - const Offset(0, 12),
        anchorBelow:
            (anchors.secondaryAnchor ?? anchors.primaryAnchor) +
                const Offset(0, 16),
        fitsAbove: fitsAbove,
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 180),
        curve: V5Motion.springOut,
        builder: (context, value, child) {
          final t = value.clamp(0.0, 1.0);
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (fitsAbove ? 6.0 : -6.0) * (1.0 - t)),
              child: Transform.scale(
                scale: 0.94 + (0.06 * t),
                alignment:
                    fitsAbove ? Alignment.bottomCenter : Alignment.topCenter,
                child: child,
              ),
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
    final borderRadius = BorderRadius.circular(16);
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 24).clamp(180.0, 460.0);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.68 : 0.16),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: V5Colors.violet500.withValues(alpha: isDark ? 0.16 : 0.08),
              blurRadius: 18,
              spreadRadius: -4,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Material(
              color: isDark
                  ? const Color(0xF2111118)
                  : AppColors.lightBg1.withValues(alpha: 0.97),
              shape: RoundedRectangleBorder(
                borderRadius: borderRadius,
                side: BorderSide(
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.14)
                      : AppColors.lightBorder2,
                  width: 1.0,
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4.5),
                child: IntrinsicHeight(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < buttonItems.length; i++) ...[
                        if (i > 0)
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            indent: 6,
                            endIndent: 6,
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.09)
                                : AppColors.lightBorder,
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
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final label = PivoteContextMenu._spanishLabelFor(widget.item);
    final icon = PivoteContextMenu._iconFor(widget.item.type);
    final isPaste = widget.item.type == ContextMenuButtonType.paste;
    final active = _pressed || _hovered;

    final Color chipBg;
    final Color iconCol;
    final Color textCol;

    if (isDark) {
      chipBg = _pressed
          ? V5Colors.violet500.withValues(alpha: 0.24)
          : (_hovered
              ? V5Colors.white.withValues(alpha: 0.08)
              : Colors.transparent);
      iconCol = active || isPaste ? V5Colors.violet300 : V5Colors.textModalBody;
      textCol = _pressed ? V5Colors.violet200 : V5Colors.white;
    } else {
      final accent = AppTheme.accent(context);
      chipBg = _pressed
          ? accent.withValues(alpha: 0.14)
          : (_hovered
              ? Colors.black.withValues(alpha: 0.04)
              : Colors.transparent);
      iconCol = active || isPaste ? accent : AppTheme.textSecondary(context);
      textCol = _pressed ? accent : AppTheme.textPrimary(context);
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.item.onPressed?.call();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 7.5),
          decoration: BoxDecoration(
            color: chipBg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: iconCol,
                ),
                const SizedBox(width: 5.5),
              ],
              Text(
                label,
                textHeightBehavior: const TextHeightBehavior(
                  applyHeightToFirstAscent: false,
                  applyHeightToLastDescent: false,
                ),
                style: AppFont.primary(
                  fontSize: 12.6,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: textCol,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
