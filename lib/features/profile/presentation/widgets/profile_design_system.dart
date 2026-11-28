import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Paleta adaptativa de la sección Perfil conectada a Pivote v5.0
/// (Obsidiana pura + acento violeta en oscuro; limpio y nítido en claro).
class ProfilePalette {
  final bool isDark;
  final Color bg;
  final Color card;
  final Color cardElevated;
  final Color cardPressed;
  final Color border;
  final Color borderStrong;
  final Color divider;
  final Color iconBox;
  final Color text;
  final Color textSecondary;
  final Color muted;
  final Color chevron;
  final Color switchOff;
  final Color switchOn;
  final Color switchThumbOn;
  final Color accent;
  final Color accentSoft;
  final Color primaryBtnBg;
  final Color primaryBtnText;
  final Color danger;
  final Color dangerBg;
  final Color dangerBorder;
  final Color emerald;
  final Color emeraldBg;
  final Color avatarPlaceholderBg;
  final List<BoxShadow> cardShadow;

  const ProfilePalette({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.cardElevated,
    required this.cardPressed,
    required this.border,
    required this.borderStrong,
    required this.divider,
    required this.iconBox,
    required this.text,
    required this.textSecondary,
    required this.muted,
    required this.chevron,
    required this.switchOff,
    required this.switchOn,
    required this.switchThumbOn,
    required this.accent,
    required this.accentSoft,
    required this.primaryBtnBg,
    required this.primaryBtnText,
    required this.danger,
    required this.dangerBg,
    required this.dangerBorder,
    required this.emerald,
    required this.emeraldBg,
    required this.avatarPlaceholderBg,
    required this.cardShadow,
  });

  factory ProfilePalette.of(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    if (isDark) {
      return ProfilePalette(
        isDark: true,
        bg: V5Colors.canvas,
        card: const Color(0xFF0B0B11),
        cardElevated: const Color(0xFF12121A),
        cardPressed: const Color(0xFF171722),
        border: const Color(0x16FFFFFF),
        borderStrong: const Color(0x26FFFFFF),
        divider: const Color(0x10FFFFFF),
        iconBox: const Color(0xFF14141D),
        text: V5Colors.white,
        textSecondary: V5Colors.textModalBody,
        muted: V5Colors.textMuted,
        chevron: const Color(0xFF6B6B78),
        switchOff: const Color(0xFF1E1E28),
        switchOn: V5Colors.violet600,
        switchThumbOn: V5Colors.white,
        accent: V5Colors.violet400,
        accentSoft: V5Colors.violet500.withValues(alpha: 0.14),
        primaryBtnBg: V5Colors.ctaBg,
        primaryBtnText: V5Colors.ctaText,
        danger: V5Colors.error400,
        dangerBg: V5Colors.error500.withValues(alpha: 0.12),
        dangerBorder: V5Colors.error400.withValues(alpha: 0.30),
        emerald: V5Colors.emerald400,
        emeraldBg: V5Colors.emerald500.withValues(alpha: 0.14),
        avatarPlaceholderBg: const Color(0xFF151520),
        cardShadow: const [],
      );
    }

    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    return ProfilePalette(
      isDark: false,
      bg: AppTheme.bg(context),
      card: AppTheme.surface1(context),
      cardElevated: AppTheme.surface2(context),
      cardPressed: AppTheme.surface2(context),
      border: AppTheme.border(context),
      borderStrong: AppTheme.borderStrong(context),
      divider: AppTheme.border(context),
      iconBox: AppTheme.surface2(context),
      text: AppTheme.textPrimary(context),
      textSecondary: AppTheme.textSecondary(context),
      muted: AppTheme.textTertiary(context),
      chevron: AppTheme.textTertiary(context),
      switchOff: AppTheme.surface4(context),
      switchOn: accent,
      switchThumbOn: Colors.white,
      accent: accent,
      accentSoft: AppTheme.accentDim(context),
      primaryBtnBg: accent,
      primaryBtnText: Colors.white,
      danger: danger,
      dangerBg: AppTheme.dangerDim(context),
      dangerBorder: danger.withValues(alpha: 0.28),
      emerald: const Color(0xFF059669),
      emeraldBg: const Color(0x1A059669),
      avatarPlaceholderBg: AppTheme.surface3(context),
      cardShadow: AppShadows.card(context),
    );
  }
}

/// Iconos vectoriales del sistema de perfil y ajustes.
class ProfileSvgIcons {
  static const String crown =
      '<svg viewBox="0 0 24 24"><path d="M3 8l4.5 4L12 5l4.5 7L21 8l-2 11H5L3 8z"/></svg>';

  static const String appearance =
      '<svg viewBox="0 0 24 24"><path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String notifications =
      '<svg viewBox="0 0 24 24"><path d="M6 9a6 6 0 0 1 12 0c0 6 2 7 2 7H4s2-1 2-7M10 20a2 2 0 0 0 4 0" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String storage =
      '<svg viewBox="0 0 24 24"><ellipse cx="12" cy="6" rx="8" ry="3" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M4 6v6c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String diagnostics =
      '<svg viewBox="0 0 24 24"><path d="M3 12h4l3-7 4 14 3-7h4" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String editProfile =
      '<svg viewBox="0 0 24 24"><path d="M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16v4zM13.5 6.5l4 4" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String privacy =
      '<svg viewBox="0 0 24 24"><path d="M12 3l8 3v6c0 4.5-3.2 8-8 9-4.8-1-8-4.5-8-9V6l8-3z" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M9 12l2.2 2.2L15.5 10" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String about =
      '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M12 11v5M12 8v.01" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String logout =
      '<svg viewBox="0 0 24 24"><path d="M9 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h3M16 8l4 4-4 4M20 12H9" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static Widget svg(String rawSvg, {double size = 20, required Color color}) {
    return SvgPicture.string(
      rawSvg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Contenedor estándar de subsecciones de Perfil v5.0 con atmósfera violeta
/// en modo oscuro y fondo nítido en modo claro, sin pull-to-refresh.
class ProfileSubsectionScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final VoidCallback? onBack;
  final Widget? trailing;

  const ProfileSubsectionScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.onBack,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hPad = AppResponsive.horizontalPadding(context);

    final bodyContent = GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              hPad,
              topPad + 10,
              hPad,
              math.max(32, bottomPad + 28),
            ),
            children: [
              ProfileSubHeader(
                title: title,
                subtitle: subtitle,
                onBack: onBack,
                trailing: trailing,
              ),
              ...children,
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: pal.bg,
      body: pal.isDark
          ? V5AtmosphereBackdrop(child: bodyContent)
          : PivoteAmbientBackdrop(child: bodyContent),
    );
  }
}

/// Encabezado refinado v5.0 para todas las subsecciones de Perfil.
class ProfileSubHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBackButton;

  const ProfileSubHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showBackButton) ...[
            ApplePressable(
              scaleDownFactor: 0.92,
              borderRadius: BorderRadius.circular(13),
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: pal.isDark
                      ? const Color(0xFF111118)
                      : pal.card,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: pal.border),
                  boxShadow: pal.cardShadow,
                ),
                alignment: Alignment.center,
                child: V5VectorIcon(
                  kind: V5IconKind.chevronLeft,
                  size: 19,
                  strokeWidth: 2.0,
                  color: pal.text,
                ),
              ),
            ),
            const SizedBox(width: 14),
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
                  style: V5Typography.sans(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    height: 1.12,
                    color: pal.text,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V5Typography.sans(
                      fontSize: 12.8,
                      fontWeight: FontWeight.w400,
                      color: pal.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Título de sección minimalista Pivote v5.0.
class ProfileSectionTitle extends StatelessWidget {
  final String text;
  final bool first;

  const ProfileSectionTitle(
    this.text, {
    super.key,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: first ? 2 : 24, bottom: 10, left: 2),
      child: Text(
        text.toUpperCase(),
        style: V5Typography.mono(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: pal.muted,
        ),
      ),
    );
  }
}

/// Tarjeta de grupo Pivote v5.0 en obsidiana con borde translúcido de precisión
/// y divisores sutiles.
class ProfileGroupCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final bool highlighted;
  final Color? glowColor;

  const ProfileGroupCard({
    super.key,
    required this.children,
    this.padding,
    this.highlighted = false,
    this.glowColor,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final effectiveGlow = glowColor ?? pal.accent;

    return Container(
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlighted
              ? effectiveGlow.withValues(alpha: pal.isDark ? 0.30 : 0.26)
              : pal.border,
          width: 1,
        ),
        boxShadow: pal.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (highlighted && pal.isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -1.05),
                      radius: 1.35,
                      colors: [
                        effectiveGlow.withValues(alpha: 0.14),
                        effectiveGlow.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: padding ?? EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < children.length; i++) ...[
                  children[i],
                  if (i < children.length - 1 && padding == null)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 16,
                      endIndent: 16,
                      color: pal.divider,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fila interactiva moderna Pivote v5.0 dentro de un grupo.
class ProfileGroupRow extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? valueText;
  final Color? valueColor;
  final Color? valueBgColor;
  final Widget? trailing;
  final bool showChevron;
  final bool isDanger;
  final VoidCallback? onTap;
  final double horizontalGap;

  const ProfileGroupRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.valueText,
    this.valueColor,
    this.valueBgColor,
    this.trailing,
    this.showChevron = false,
    this.isDanger = false,
    this.onTap,
    this.horizontalGap = 13,
  });

  @override
  State<ProfileGroupRow> createState() => _ProfileGroupRowState();
}

class _ProfileGroupRowState extends State<ProfileGroupRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final interactive = widget.onTap != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: interactive ? (_) => setState(() => _pressed = true) : null,
      onTapUp: interactive ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: interactive ? () => setState(() => _pressed = false) : null,
      onTap: interactive
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: _pressed ? pal.cardPressed : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13.5),
        child: Row(
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              SizedBox(width: widget.horizontalGap),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: V5Typography.sans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: widget.isDanger ? pal.danger : pal.text,
                    ),
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2.5),
                    Text(
                      widget.subtitle!,
                      style: V5Typography.sans(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w400,
                        color: pal.muted,
                        height: 1.38,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.valueText != null && widget.valueText!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9.5, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.valueBgColor ?? pal.cardElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: widget.valueColor != null
                        ? widget.valueColor!.withValues(alpha: 0.30)
                        : pal.border,
                  ),
                ),
                child: Text(
                  widget.valueText!,
                  style: V5Typography.sans(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    color: widget.valueColor ?? pal.textSecondary,
                  ),
                ),
              ),
            ],
            if (widget.trailing != null) ...[
              const SizedBox(width: 10),
              widget.trailing!,
            ],
            if (widget.showChevron) ...[
              const SizedBox(width: 7),
              V5VectorIcon(
                kind: V5IconKind.chevronRight,
                size: 16,
                strokeWidth: 1.9,
                color: pal.chevron,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Caja de icono 36x36 estilo Pivote v5.0 (soporta [V5IconKind], [IconData] o SVG).
class ProfileSettingIconBox extends StatelessWidget {
  final String? svgString;
  final IconData? icon;
  final V5IconKind? v5Icon;
  final bool highlight;
  final bool danger;

  const ProfileSettingIconBox({
    super.key,
    this.svgString,
    this.icon,
    this.v5Icon,
    this.highlight = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final Color bg;
    final Color border;
    final Color fg;

    if (danger) {
      bg = pal.dangerBg;
      border = pal.dangerBorder;
      fg = pal.danger;
    } else if (highlight) {
      bg = pal.accentSoft;
      border = pal.accent.withValues(alpha: 0.30);
      fg = pal.accent;
    } else {
      bg = pal.iconBox;
      border = pal.border;
      fg = pal.isDark ? V5Colors.textLabel : pal.text;
    }

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: v5Icon != null
          ? V5VectorIcon(
              kind: v5Icon!,
              size: 17.5,
              strokeWidth: 1.85,
              color: fg,
            )
          : icon != null
              ? Icon(icon, size: 18, color: fg)
              : ProfileSvgIcons.svg(
                  svgString ?? ProfileSvgIcons.about,
                  size: 18,
                  color: fg,
                ),
    );
  }
}

/// Interruptor tipo píldora 48x28 calibrado en Pivote v5.0.
class ProfileSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  const ProfileSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: GestureDetector(
        onTap: enabled && onChanged != null
            ? () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 210),
          curve: V5Motion.springOut,
          width: 48,
          height: 28,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: value ? pal.switchOn : pal.switchOff,
            border: Border.all(
              color: value
                  ? pal.accent.withValues(alpha: 0.45)
                  : pal.border,
              width: 1,
            ),
            boxShadow: value
                ? [
                    BoxShadow(
                      color: V5Colors.violet500
                          .withValues(alpha: pal.isDark ? 0.34 : 0.20),
                      blurRadius: 12,
                      spreadRadius: -2,
                    ),
                  ]
                : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 210),
            curve: V5Motion.springOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? pal.switchThumbOn : const Color(0xFFD4D4DC),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum ProfileButtonVariant { primary, soft, danger }

/// Botón de acción de ancho completo Pivote v5.0 (alto contraste blanco en
/// oscuro para acciones primarias, obsidiana en soft y coral en danger).
class ProfileActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final ProfileButtonVariant variant;
  final Widget? leadingIcon;
  final bool loading;
  final EdgeInsetsGeometry padding;

  const ProfileActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.variant = ProfileButtonVariant.primary,
    this.leadingIcon,
    this.loading = false,
    this.padding = const EdgeInsets.only(top: 16),
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);

    Color bgColor;
    Color textColor;
    Border? border;
    List<BoxShadow>? boxShadow;

    switch (variant) {
      case ProfileButtonVariant.primary:
        bgColor = pal.primaryBtnBg;
        textColor = pal.primaryBtnText;
        border = null;
        boxShadow = pal.isDark
            ? [
                BoxShadow(
                  color: V5Colors.white.withValues(alpha: 0.10),
                  blurRadius: 18,
                  spreadRadius: -4,
                  offset: const Offset(0, 6),
                ),
              ]
            : AppShadows.glow(pal.accent, alpha: 0.22);
        break;
      case ProfileButtonVariant.soft:
        bgColor = pal.cardElevated;
        textColor = pal.text;
        border = Border.all(color: pal.borderStrong, width: 1);
        boxShadow = pal.cardShadow;
        break;
      case ProfileButtonVariant.danger:
        bgColor = pal.dangerBg;
        textColor = pal.danger;
        border = Border.all(color: pal.dangerBorder, width: 1);
        boxShadow = null;
        break;
    }

    return Padding(
      padding: padding,
      child: ApplePressable(
        scaleDownFactor: 0.975,
        borderRadius: BorderRadius.circular(14),
        onTap: loading ? null : onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: onTap == null && !loading ? 0.5 : 1.0,
          child: Container(
            width: double.infinity,
            height: 50,
            decoration: BoxDecoration(
              color: bgColor,
              boxShadow: boxShadow,
              borderRadius: BorderRadius.circular(14),
              border: border,
            ),
            alignment: Alignment.center,
            child: loading
                ? PivoteLoader(
                    size: 20,
                    strokeWidth: 2.3,
                    color: textColor,
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (leadingIcon != null) ...[
                        leadingIcon!,
                        const SizedBox(width: 9),
                      ],
                      Text(
                        label,
                        style: V5Typography.sans(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Avatar circular con anillo tonal violeta giratorio (respeta reducción de animaciones).
class ProfileAvatarWithRing extends StatefulWidget {
  final double size;
  final Uint8List? avatarBytes;
  final String? imagePath;
  final String? photoUrl;
  final String fallbackInitial;
  final VoidCallback? onTap;

  const ProfileAvatarWithRing({
    super.key,
    this.size = 72,
    this.avatarBytes,
    this.imagePath,
    this.photoUrl,
    required this.fallbackInitial,
    this.onTap,
  });

  @override
  State<ProfileAvatarWithRing> createState() => _ProfileAvatarWithRingState();
}

class _ProfileAvatarWithRingState extends State<ProfileAvatarWithRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final reduceAnimations = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final disableSystem = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    if ((reduceAnimations || disableSystem) && _controller.isAnimating) {
      _controller.stop();
    } else if (!reduceAnimations && !disableSystem && !_controller.isAnimating) {
      _controller.repeat();
    }

    ImageProvider<Object>? imageProvider;
    if (widget.avatarBytes != null && widget.avatarBytes!.isNotEmpty) {
      imageProvider = MemoryImage(widget.avatarBytes!);
    } else if (!kIsWeb &&
        widget.imagePath != null &&
        widget.imagePath!.isNotEmpty) {
      final f = File(widget.imagePath!);
      if (f.existsSync()) imageProvider = FileImage(f);
    } else if (widget.photoUrl != null && widget.photoUrl!.isNotEmpty) {
      imageProvider = NetworkImage(widget.photoUrl!);
    }

    final ringPad = widget.size >= 96 ? 2.8 : 2.2;
    final gapPad = widget.size >= 96 ? 3.2 : 2.4;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final angle = _controller.value * 2 * math.pi;
          return Container(
            width: widget.size,
            height: widget.size,
            padding: EdgeInsets.all(ringPad),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: pal.isDark
                    ? const [
                        V5Colors.violet400,
                        Color(0x457E22CE),
                        V5Colors.violet500,
                        V5Colors.violet400,
                      ]
                    : [
                        pal.accent,
                        pal.accent.withValues(alpha: 0.22),
                        pal.accent.withValues(alpha: 0.72),
                        pal.accent,
                      ],
                transform: GradientRotation(angle),
              ),
              boxShadow: pal.isDark
                  ? [
                      BoxShadow(
                        color: V5Colors.violet500.withValues(alpha: 0.22),
                        blurRadius: 16,
                        spreadRadius: -4,
                      ),
                    ]
                  : null,
            ),
            child: child,
          );
        },
        child: Container(
          padding: EdgeInsets.all(gapPad),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pal.card,
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pal.avatarPlaceholderBg,
              image: imageProvider != null
                  ? DecorationImage(
                      image: imageProvider,
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: imageProvider == null
                ? Text(
                    widget.fallbackInitial,
                    style: V5Typography.sans(
                      fontSize: widget.size * 0.36,
                      fontWeight: FontWeight.w700,
                      color: pal.accent,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Píldora moderna v5.0 de estado de plan (Admin / VIP / Estándar).
class ProfilePlanBadge extends StatelessWidget {
  final bool isVip;
  final String? plan;
  final bool compact;

  const ProfilePlanBadge({
    super.key,
    required this.isVip,
    this.plan,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final normalizedPlan = (plan ?? '').trim().toLowerCase();
    final isAdmin = normalizedPlan == 'admin';

    if (isVip || isAdmin) {
      final label = isAdmin
          ? (compact ? 'Admin' : 'Administrador')
          : (compact ? 'VIP' : 'Miembro VIP');
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 9.5 : 11,
          vertical: compact ? 3.5 : 4.5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: pal.accentSoft,
          border: Border.all(
            color: pal.accent.withValues(alpha: 0.36),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact) ...[
              ProfileSvgIcons.svg(
                ProfileSvgIcons.crown,
                size: 12.5,
                color: pal.accent,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: V5Typography.mono(
                fontSize: compact ? 10.5 : 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: pal.accent,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9.5 : 11,
        vertical: compact ? 3.5 : 4.5,
      ),
      decoration: BoxDecoration(
        color: pal.cardElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: pal.border, width: 1),
      ),
      child: Text(
        compact ? 'Estándar' : 'Plan Estándar',
        style: V5Typography.sans(
          fontSize: compact ? 11 : 11.8,
          fontWeight: FontWeight.w600,
          color: pal.textSecondary,
        ),
      ),
    );
  }
}

// ─── Bottom Sheets Modernos de Pivote v5.0 para Perfil ───────────────────────

/// Presenta un Bottom Sheet Pivote v5.0 en obsidiana con resplandor radial
/// superior, manija superior, soporte de teclado y cierre limpio.
Future<T?> showV5ProfileSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  V5IconKind? v5Icon,
  IconData? icon,
  bool isDanger = false,
  bool padForKeyboard = false,
  required Widget Function(BuildContext sheetContext) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final pal = ProfilePalette.of(sheetCtx);
      final media = MediaQuery.of(sheetCtx);
      final glowColor = isDanger ? pal.danger : pal.accent;
      final bottomInset = padForKeyboard ? media.viewInsets.bottom : 0.0;

      return AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: media.size.height * 0.88,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: pal.isDark ? V5Colors.modalBg : pal.card,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border(
                  top: BorderSide(
                    color: pal.isDark ? V5Colors.modalBorder : pal.border,
                    width: 1,
                  ),
                  left: BorderSide(
                    color: pal.isDark
                        ? V5Colors.white.withValues(alpha: 0.08)
                        : pal.border,
                    width: 1,
                  ),
                  right: BorderSide(
                    color: pal.isDark
                        ? V5Colors.white.withValues(alpha: 0.08)
                        : pal.border,
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: pal.isDark ? 0.65 : 0.16),
                    blurRadius: 34,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  if (pal.isDark)
                    Positioned(
                      top: -70,
                      left: -30,
                      right: -30,
                      height: 170,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0, -0.3),
                              radius: 0.95,
                              colors: [
                                glowColor.withValues(alpha: 0.22),
                                glowColor.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      20,
                      12,
                      20,
                      math.max(24, media.padding.bottom + 18),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: pal.isDark
                                  ? V5Colors.white.withValues(alpha: 0.18)
                                  : pal.borderStrong,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (v5Icon != null || icon != null) ...[
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: isDanger
                                      ? pal.dangerBg
                                      : pal.accentSoft,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: isDanger
                                        ? pal.dangerBorder
                                        : pal.accent.withValues(alpha: 0.30),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: v5Icon != null
                                    ? V5VectorIcon(
                                        kind: v5Icon,
                                        size: 19,
                                        strokeWidth: 1.85,
                                        color: glowColor,
                                      )
                                    : Icon(icon, size: 20, color: glowColor),
                              ),
                              const SizedBox(width: 13),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: V5Typography.sans(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.35,
                                      color: pal.text,
                                    ),
                                  ),
                                  if (subtitle != null &&
                                      subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 3.5),
                                    Text(
                                      subtitle,
                                      style: V5Typography.sans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w400,
                                        height: 1.44,
                                        color: pal.muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ApplePressable(
                              scaleDownFactor: 0.90,
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => Navigator.of(sheetCtx).pop(),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: pal.isDark
                                      ? V5Colors.white.withValues(alpha: 0.05)
                                      : pal.cardElevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: pal.border),
                                ),
                                alignment: Alignment.center,
                                child: V5VectorIcon(
                                  kind: V5IconKind.close,
                                  size: 15,
                                  strokeWidth: 2.0,
                                  color: pal.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        builder(sheetCtx),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Bottom Sheet de confirmación Pivote v5.0 (Cerrar sesión, Limpiar caché, etc.).
Future<bool?> showV5ConfirmSheet({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Cancelar',
  bool isDestructive = false,
  V5IconKind? v5Icon,
  IconData? icon,
}) {
  return showV5ProfileSheet<bool>(
    context: context,
    title: title,
    subtitle: message,
    v5Icon: v5Icon,
    icon: icon,
    isDanger: isDestructive,
    builder: (ctx) {
      final pal = ProfilePalette.of(ctx);
      return Row(
        children: [
          Expanded(
            child: ApplePressable(
              scaleDownFactor: 0.96,
              borderRadius: BorderRadius.circular(13),
              onTap: () => Navigator.pop(ctx, false),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: pal.cardElevated,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: pal.borderStrong),
                ),
                alignment: Alignment.center,
                child: Text(
                  cancelLabel,
                  style: V5Typography.sans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: pal.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ApplePressable(
              scaleDownFactor: 0.96,
              borderRadius: BorderRadius.circular(13),
              onTap: () {
                HapticFeedback.mediumImpact();
                Navigator.pop(ctx, true);
              },
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: isDestructive ? pal.danger : pal.primaryBtnBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  confirmLabel,
                  style: V5Typography.sans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDestructive ? Colors.white : pal.primaryBtnText,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Bottom Sheet informativo Pivote v5.0 (un solo botón de cierre).
Future<void> showV5InfoSheet({
  required BuildContext context,
  required String title,
  required String message,
  String buttonLabel = 'Entendido',
  V5IconKind? v5Icon,
  IconData? icon,
}) {
  return showV5ProfileSheet<void>(
    context: context,
    title: title,
    subtitle: message,
    v5Icon: v5Icon ?? V5IconKind.infoCircle,
    icon: icon,
    builder: (ctx) => ProfileActionButton(
      label: buttonLabel,
      padding: EdgeInsets.zero,
      onTap: () => Navigator.pop(ctx),
    ),
  );
}

/// Bottom Sheet para confirmar contraseña actual con soporte de teclado y
/// toggle de visibilidad.
Future<String?> showV5PasswordSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  String hintText = 'Contraseña actual',
  String confirmLabel = 'Confirmar',
}) {
  return showV5ProfileSheet<String>(
    context: context,
    title: title,
    subtitle: subtitle,
    v5Icon: V5IconKind.lock,
    padForKeyboard: true,
    builder: (ctx) => _V5PasswordSheetBody(
      hintText: hintText,
      confirmLabel: confirmLabel,
    ),
  );
}

class _V5PasswordSheetBody extends StatefulWidget {
  final String hintText;
  final String confirmLabel;

  const _V5PasswordSheetBody({
    required this.hintText,
    required this.confirmLabel,
  });

  @override
  State<_V5PasswordSheetBody> createState() => _V5PasswordSheetBodyState();
}

class _V5PasswordSheetBodyState extends State<_V5PasswordSheetBody> {
  final TextEditingController _ctrl = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _ctrl.text.trim();
    if (value.isEmpty) return;
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 50,
          decoration: BoxDecoration(
            color: pal.isDark ? V5Colors.fieldBg : pal.cardElevated,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: pal.borderStrong),
          ),
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: [
              V5VectorIcon(
                kind: V5IconKind.lock,
                size: 16.5,
                strokeWidth: 1.8,
                color: pal.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                  cursorColor: pal.accent,
                  style: V5Typography.sans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: pal.text,
                  ),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: widget.hintText,
                    hintStyle: V5Typography.sans(
                      fontSize: 14,
                      color: pal.muted,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _obscure = !_obscure);
                },
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: V5VectorIcon(
                      kind: _obscure ? V5IconKind.eyeOff : V5IconKind.eye,
                      size: 18,
                      color: pal.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: ApplePressable(
                scaleDownFactor: 0.96,
                borderRadius: BorderRadius.circular(13),
                onTap: () => Navigator.pop(context),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: pal.cardElevated,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: pal.borderStrong),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Cancelar',
                    style: V5Typography.sans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: pal.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ApplePressable(
                scaleDownFactor: 0.96,
                borderRadius: BorderRadius.circular(13),
                onTap: _submit,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: pal.primaryBtnBg,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    widget.confirmLabel,
                    style: V5Typography.sans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: pal.primaryBtnText,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
