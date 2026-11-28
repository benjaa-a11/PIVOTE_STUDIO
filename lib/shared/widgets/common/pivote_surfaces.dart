import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

/// Fondo ambiental **Pivote v5.0** con descenso elíptico violeta desde la parte superior.
///
/// En modo oscuro utiliza el shader elíptico de alta precisión de [V5AtmosphereBackdrop]
/// aislado en `RepaintBoundary` (0 costo durante el scroll). En modo claro aplica
/// una bruma amatista sutil sobre porcelana.
class PivoteAmbientBackdrop extends StatelessWidget {
  final Widget child;
  final Color? accentColor;
  final double intensity;

  const PivoteAmbientBackdrop({
    super.key,
    required this.child,
    this.accentColor,
    this.intensity = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    if (isDark) {
      return V5AtmosphereBackdrop(
        primaryGlowOverride: accentColor,
        child: child,
      );
    }

    final accent = accentColor ?? AppTheme.accent(context);
    final bg = AppTheme.bg(context);
    final primaryAlpha = (0.09 * intensity).clamp(0.0, 0.25);

    return ColoredBox(
      color: bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -140,
            left: -60,
            right: -60,
            height: 380,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.0, -0.55),
                      radius: 1.05,
                      colors: [
                        accent.withValues(alpha: primaryAlpha),
                        accent.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.78],
                    ),
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Tarjeta insignia de Pivote con superficie obsidiana, borde hairline de 1px
/// y difuminación radial superior suave.
class PivoteDiffusedCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? glowColor;
  final Color? secondaryGlowColor;
  final Alignment glowAlignment;
  final Alignment secondaryGlowAlignment;
  final double glowRadius;
  final double glowOpacity;
  final bool highlighted;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final bool showGlow;

  const PivoteDiffusedCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = AppRadius.lg,
    this.glowColor,
    this.secondaryGlowColor,
    this.glowAlignment = const Alignment(-0.85, -0.75),
    this.secondaryGlowAlignment = const Alignment(0.85, 0.75),
    this.glowRadius = 1.05,
    this.glowOpacity = 1.0,
    this.highlighted = false,
    this.borderColor,
    this.backgroundColor,
    this.onTap,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final effectiveGlow = glowColor ?? accent;
    final radius = BorderRadius.circular(borderRadius);

    final baseAlpha = (isDark ? 0.13 : 0.08) * glowOpacity;
    final secondAlpha = (isDark ? 0.11 : 0.07) * glowOpacity;

    final effectiveBorderColor = borderColor ??
        (highlighted
            ? effectiveGlow.withValues(alpha: isDark ? 0.45 : 0.36)
            : AppTheme.border(context));

    Widget card = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppTheme.surface1(context),
        borderRadius: radius,
        border: Border.all(
          color: effectiveBorderColor,
          width: highlighted ? 1.25 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: highlighted
                ? effectiveGlow.withValues(alpha: isDark ? 0.18 : 0.10)
                : Colors.black.withValues(alpha: isDark ? 0.44 : 0.055),
            blurRadius: highlighted ? 22 : 18,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 0.5),
        child: Stack(
          children: [
            if (showGlow)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: glowAlignment,
                        radius: glowRadius,
                        colors: [
                          effectiveGlow.withValues(
                            alpha: baseAlpha.clamp(0.0, 0.34),
                          ),
                          effectiveGlow.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.74],
                      ),
                    ),
                  ),
                ),
              ),
            if (showGlow && secondaryGlowColor != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: secondaryGlowAlignment,
                        radius: glowRadius,
                        colors: [
                          secondaryGlowColor!.withValues(
                            alpha: secondAlpha.clamp(0.0, 0.34),
                          ),
                          secondaryGlowColor!.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.74],
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: padding ?? EdgeInsets.zero,
              child: child,
            ),
          ],
        ),
      ),
    );

    if (onTap != null) {
      return ApplePressable(
        scaleDownFactor: 0.972,
        borderRadius: radius,
        onTap: onTap,
        child: card,
      );
    }

    return card;
  }
}

/// Superficie de cristal esmerilado v5.0 con difuminación ambiental.
class PivoteGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final double? opacity;
  final Color? glowColor;
  final bool showBorder;

  const PivoteGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma = AppMaterials.blurRegular,
    this.tintColor,
    this.opacity,
    this.glowColor,
    this.showBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final radius = borderRadius ?? BorderRadius.circular(AppRadius.xl);
    final baseColor = tintColor ?? AppTheme.surface1(context);
    final alpha = opacity ?? (isDark ? 0.88 : 0.92);
    final glow = glowColor ?? AppTheme.accent(context);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.58 : 0.10),
            blurRadius: 30,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            decoration: BoxDecoration(
              color: baseColor.withValues(alpha: alpha),
              borderRadius: radius,
              border: showBorder
                  ? Border.all(
                      color: isDark
                          ? AppColors.darkBorder2
                          : AppColors.lightBorder,
                      width: 1.0,
                    )
                  : null,
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.0, -1.1),
                          radius: 1.15,
                          colors: [
                            glow.withValues(alpha: isDark ? 0.12 : 0.06),
                            glow.withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.72],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Encabezado de sección unificado en toda la app (Pivote v5.0).
class PivoteSectionHeader extends StatelessWidget {
  final String title;
  final String? badgeText;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final Widget? trailing;
  final bool isLive;
  final EdgeInsetsGeometry padding;

  const PivoteSectionHeader({
    super.key,
    required this.title,
    this.badgeText,
    this.actionLabel,
    this.onActionTap,
    this.trailing,
    this.isLive = false,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = isLive ? AppTheme.danger(context) : AppTheme.accent(context);
    final actionColor = isDark ? V5Colors.violet300 : accent;

    return Padding(
      padding: padding,
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 17,
            decoration: BoxDecoration(
              color: isLive
                  ? accent
                  : (isDark ? V5Colors.violet400 : accent),
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                if (isDark || isLive)
                  BoxShadow(
                    color: accent.withValues(alpha: 0.48),
                    blurRadius: 8,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.35,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
                if (badgeText != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: isLive
                          ? AppTheme.dangerDim(context)
                          : (isDark
                              ? V5Colors.white.withValues(alpha: 0.07)
                              : AppTheme.surface2(context)),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: isLive
                            ? accent.withValues(alpha: 0.32)
                            : (isDark
                                ? V5Colors.white.withValues(alpha: 0.10)
                                : AppTheme.border(context)),
                      ),
                    ),
                    child: Text(
                      badgeText!,
                      style: AppFont.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isLive
                            ? accent
                            : (isDark
                                ? V5Colors.violet200
                                : AppTheme.textTertiary(context)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (actionLabel != null && onActionTap != null)
            ApplePressable(
              scaleDownFactor: 0.94,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: onActionTap,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.06)
                      : AppTheme.surface2(context),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: isDark
                        ? V5Colors.white.withValues(alpha: 0.11)
                        : AppTheme.border(context),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: AppFont.primary(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: actionColor,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: actionColor,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Botón de icono cuadrado-redondeado unificado (Pivote v5.0 Glass Squircle).
class PivoteIconButton extends StatelessWidget {
  final IconData icon;
  final Widget? customIcon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final bool active;
  final bool danger;
  final String? tooltip;
  final String? heroTag;

  const PivoteIconButton({
    super.key,
    required this.icon,
    this.customIcon,
    required this.onTap,
    this.size = 41,
    this.iconSize = 19.5,
    this.active = false,
    this.danger = false,
    this.tooltip,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = danger ? AppTheme.danger(context) : AppTheme.accent(context);
    final bg = danger
        ? AppTheme.dangerDim(context)
        : active
            ? AppTheme.accentDim(context)
            : (isDark
                ? const Color(0xCC13131A)
                : AppTheme.surface1(context));
    final borderCol = danger
        ? accent.withValues(alpha: 0.38)
        : active
            ? accent.withValues(alpha: 0.45)
            : (isDark
                ? V5Colors.white.withValues(alpha: 0.11)
                : AppTheme.border(context));
    final iconCol = danger
        ? accent
        : active
            ? (isDark ? V5Colors.violet300 : accent)
            : AppTheme.textPrimary(context);

    Widget iconWidget =
        customIcon ?? Icon(icon, size: iconSize, color: iconCol);
    if (heroTag != null) {
      iconWidget = Hero(tag: heroTag!, child: iconWidget);
    }

    final btn = ApplePressable(
      scaleDownFactor: 0.92,
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: borderCol, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: iconWidget,
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// Píldora de filtro/categoría **Pivote v5.0** para Home, Search, Radio y Fútbol.
///
/// En modo oscuro, el filtro activo destaca en blanco puro de alto contraste
/// (`#FFFFFF` con texto `#050507` y sutil halo violeta) sobre las cápsulas
/// translúcidas obsidiana (`#121218`), logrando jerarquía inmediata bajo la
/// atmósfera violeta superior.
class PivoteFilterPill extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  final bool liveIcon;

  const PivoteFilterPill({
    super.key,
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
    this.count,
    this.liveIcon = false,
  });

  @override
  State<PivoteFilterPill> createState() => _PivoteFilterPillState();
}

class _PivoteFilterPillState extends State<PivoteFilterPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final selected = widget.selected;

    final Color bg;
    final Color border;
    final Color fg;
    final List<BoxShadow>? shadows;

    if (isDark) {
      if (selected) {
        bg = V5Colors.white;
        border = V5Colors.white;
        fg = V5Colors.ctaText;
        shadows = const [
          BoxShadow(
            color: Color(0x42A855F7),
            blurRadius: 16,
            spreadRadius: -3,
            offset: Offset(0, 5),
          ),
        ];
      } else {
        bg = _hovered
            ? const Color(0xEB1A1A24)
            : const Color(0xD6121219);
        border = V5Colors.white.withValues(alpha: _hovered ? 0.18 : 0.10);
        fg = _hovered ? V5Colors.white : const Color(0xFFB4B4C2);
        shadows = null;
      }
    } else {
      final accent = AppTheme.accent(context);
      final onAccent = AppTheme.onAccent(context);
      bg = selected ? accent : AppTheme.surface1(context);
      border = selected ? accent : AppTheme.border(context);
      fg = selected ? onAccent : AppTheme.textSecondary(context);
      shadows = selected
          ? [
              BoxShadow(
                color: accent.withValues(alpha: 0.22),
                blurRadius: 14,
                spreadRadius: -3,
                offset: const Offset(0, 4),
              ),
            ]
          : null;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ApplePressable(
        scaleDownFactor: 0.95,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () {
          if (!selected) HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: V5Motion.springOut,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: border, width: 1.0),
            boxShadow: shadows,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 14.5,
                  color: selected
                      ? fg
                      : (widget.liveIcon
                          ? AppTheme.danger(context)
                          : AppTheme.textTertiary(context)),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                widget.label,
                style: AppFont.primary(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  letterSpacing: -0.15,
                  color: fg,
                ),
              ),
              if (widget.count != null && widget.count! > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? fg.withValues(alpha: 0.12)
                        : (isDark
                            ? V5Colors.white.withValues(alpha: 0.08)
                            : AppTheme.surface2(context)),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '${widget.count}',
                    style: AppFont.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? fg : AppTheme.textTertiary(context),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Control segmentado moderno (Pivote v5.0) con indicador deslizante suave.
class PivoteSegmentedBar extends StatelessWidget {
  final List<PivoteSegmentItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const PivoteSegmentedBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF121218) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.09)
              : AppTheme.border(context),
        ),
      ),
      child: Row(
        children: List.generate(items.length, (i) {
          final item = items[i];
          final selected = i == selectedIndex;
          final activeBg = isDark ? V5Colors.white : accent;
          final activeFg = isDark ? V5Colors.ctaText : onAccent;

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: V5Motion.springOut,
                padding:
                    const EdgeInsets.symmetric(vertical: 9.5, horizontal: 6),
                decoration: BoxDecoration(
                  color: selected ? activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.icon != null) ...[
                      Icon(
                        item.icon,
                        size: 13.5,
                        color: selected
                            ? activeFg
                            : AppTheme.textTertiary(context),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 12.8,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? activeFg
                              : AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class PivoteSegmentItem {
  final String label;
  final IconData? icon;

  const PivoteSegmentItem({required this.label, this.icon});
}

/// Encabezado estándar para pantallas secundarias empujadas en el stack.
class PivoteSubHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBackButton;

  const PivoteSubHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 16),
      child: Row(
        children: [
          if (showBackButton)
            PivoteIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              iconSize: 17,
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
            )
          else
            const SizedBox(width: 41, height: 41),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.35,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing ?? const SizedBox(width: 41, height: 41),
        ],
      ),
    );
  }
}

/// Encabezado estándar para el interior de un Bottom Sheet (`AppDialogs.showModal`).
class PivoteSheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool isDanger;
  final Widget? trailing;

  const PivoteSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.isDanger = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final accent =
        isDanger ? AppTheme.danger(context) : AppTheme.accent(context);
    final badgeBg =
        isDanger ? AppTheme.dangerDim(context) : AppTheme.accentDim(context);

    return Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: accent.withValues(alpha: 0.28)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.35,
                  color: AppTheme.textPrimary(context),
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
