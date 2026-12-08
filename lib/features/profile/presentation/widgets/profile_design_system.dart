import 'dart:async';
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
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

/// Curva característica cubic-bezier(.2, .8, .2, 1) unificada con Radio.
const Curve kProfileRiseCurve = Cubic(0.2, 0.8, 0.2, 1);

/// Transición horizontal fluida entre Hub y subpantallas (34px + fade).
Route<T> profileRoute<T>(Widget page, {bool reduce = false}) {
  return PageRouteBuilder<T>(
    transitionDuration:
        reduce ? Duration.zero : const Duration(milliseconds: 380),
    reverseTransitionDuration:
        reduce ? Duration.zero : const Duration(milliseconds: 320),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (reduce) return child;
      final curved = animation.drive(CurveTween(curve: kProfileRiseCurve));
      final width = MediaQuery.sizeOf(context).width;
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: curved.drive(
            Tween<Offset>(begin: Offset(34 / width, 0), end: Offset.zero),
          ),
          child: child,
        ),
      );
    },
  );
}

/// Toast tipo píldora flotante (unificado con la sección de Radio).
void showProfileToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  double? bottom,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final bottomPad = bottom ?? (MediaQuery.paddingOf(context).bottom + 24);
  final bg = AppTheme.textPrimary(context);
  final fg = AppTheme.surface1(context);

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: 14),
              GestureDetector(
                onTap: () {
                  messenger.hideCurrentSnackBar();
                  onAction();
                },
                child: Text(
                  actionLabel,
                  style: AppFont.primary(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                    decoration: TextDecoration.underline,
                    decorationColor: fg,
                  ),
                ),
              ),
            ],
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: bg,
        elevation: 0,
        margin: EdgeInsets.fromLTRB(36, 0, 36, bottomPad),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        shape: const StadiumBorder(),
        duration: Duration(milliseconds: actionLabel != null ? 4500 : 2200),
      ),
    );
}

/// Entrada escalonada "rise": fade + subida de 14px con retardo progresivo.
class ProfileRise extends StatefulWidget {
  final Widget child;
  final int index;
  final bool enabled;

  static const int _stepMs = 40;
  static const int _durationMs = 480;

  const ProfileRise({
    super.key,
    required this.child,
    this.index = 0,
    this.enabled = true,
  });

  @override
  State<ProfileRise> createState() => _ProfileRiseState();
}

class _ProfileRiseState extends State<ProfileRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 12) * ProfileRise._stepMs;
    final total = delay + ProfileRise._durationMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1.0, curve: kProfileRiseCurve),
    );
    if (widget.enabled) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceSetting = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final reduce = reduceSetting || MediaQuery.disableAnimationsOf(context);
    if (reduce) return widget.child;

    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Botón táctil sin ripple que se encoge suavemente al presionar.
class ProfilePressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  const ProfilePressScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
  });

  @override
  State<ProfilePressScale> createState() => _ProfilePressScaleState();
}

class _ProfilePressScaleState extends State<ProfilePressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Adaptador de paleta conectado a `AppTheme` (soporta Oscuro, Negro total y Claro).
class ProfilePalette {
  final bool isDark;
  final Color bg;
  final Color card;
  final Color cardPressed;
  final Color border;
  final Color iconBox;
  final Color text;
  final Color muted;
  final Color chevron;
  final Color switchOff;
  final Color switchOn;
  final Color switchThumbOn;
  final Color accent;
  final Color primaryBtnBg;
  final Color primaryBtnText;
  final Color danger;
  final Color dangerBg;
  final Color dangerBorder;
  final Color avatarPlaceholderBg;
  final List<BoxShadow> cardShadow;

  const ProfilePalette({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.cardPressed,
    required this.border,
    required this.iconBox,
    required this.text,
    required this.muted,
    required this.chevron,
    required this.switchOff,
    required this.switchOn,
    required this.switchThumbOn,
    required this.accent,
    required this.primaryBtnBg,
    required this.primaryBtnText,
    required this.danger,
    required this.dangerBg,
    required this.dangerBorder,
    required this.avatarPlaceholderBg,
    required this.cardShadow,
  });

  factory ProfilePalette.of(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final danger = AppTheme.danger(context);

    return ProfilePalette(
      isDark: isDark,
      bg: AppTheme.bg(context),
      card: AppTheme.surface1(context),
      cardPressed: AppTheme.surface4(context),
      border: AppTheme.border(context),
      iconBox: AppTheme.surface1(context),
      text: AppTheme.textPrimary(context),
      muted: AppTheme.textSecondary(context),
      chevron: AppTheme.textTertiary(context),
      switchOff: AppTheme.surface1(context),
      switchOn: accent,
      switchThumbOn: onAccent,
      accent: accent,
      primaryBtnBg: accent,
      primaryBtnText: onAccent,
      danger: danger,
      dangerBg: AppTheme.dangerDim(context),
      dangerBorder: danger.withValues(alpha: isDark ? 0.35 : 0.28),
      avatarPlaceholderBg: AppTheme.surface3(context),
      cardShadow: AppShadows.card(context),
    );
  }
}

/// Iconos vectoriales del sistema de perfil y ajustes (compatibilidad).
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

  static Widget svg(String rawSvg, {double size = 20, required Color color}) {
    return SvgPicture.string(
      rawSvg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Cabecera hero con círculos geométricos, idéntica al prototipo HTML y Radio.
class ProfileHeroHeader extends StatelessWidget {
  final String title;
  final double topInset;
  final bool isHub;
  final VoidCallback? onBack;
  final Widget? trailing;

  const ProfileHeroHeader({
    super.key,
    required this.title,
    required this.topInset,
    this.isHub = false,
    this.onBack,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppTheme.textPrimary(context);
    final circle2 = AppTheme.border(context).withValues(alpha: 0.42);

    return ClipRect(
      child: ColoredBox(
        color: AppTheme.surface4(context),
        child: Stack(
          children: [
            Positioned(
              left: -84,
              top: topInset + 56,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  color: AppTheme.surface3(context),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              right: -70,
              top: topInset + 86,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  color: circle2,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            if (isHub)
              Positioned(
                left: 28,
                right: 28,
                top: topInset + 36,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.35,
                    height: 1.15,
                    color: textColor,
                  ),
                ),
              )
            else ...[
              Positioned(
                left: 24,
                right: 24,
                top: topInset + 74,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    height: 1.15,
                    color: textColor,
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: topInset + 14,
                child: ProfilePressScale(
                  pressedScale: 0.92,
                  onTap: () {
                    unawaited(HapticFeedback.lightImpact());
                    if (onBack != null) {
                      onBack!();
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: textColor,
                    ),
                  ),
                ),
              ),
              if (trailing != null)
                Positioned(
                  right: 20,
                  top: topInset + 14,
                  child: trailing!,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Botón circular de 46x46 para cabeceras de subpantallas (ej. Sincronizar).
class ProfileHeaderCircleButton extends StatelessWidget {
  final IconData icon;
  final String? tooltip;
  final VoidCallback onTap;
  final bool spinning;

  const ProfileHeaderCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.spinning = false,
  });

  @override
  Widget build(BuildContext context) {
    final btn = ProfilePressScale(
      pressedScale: 0.92,
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: AppTheme.surface1(context),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: spinning
            ? PivoteLoader(
                size: 18,
                strokeWidth: 2.1,
                color: AppTheme.accent(context),
              )
            : Icon(
                icon,
                size: 20,
                color: AppTheme.textPrimary(context),
              ),
      ),
    );
    if (tooltip != null) return Tooltip(message: tooltip!, child: btn);
    return btn;
  }
}

/// Contenedor estándar de subsecciones con Hero superpuesto y hoja redondeada.
class ProfileSubsectionScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Future<void> Function()? onRefresh;

  const ProfileSubsectionScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.onBack,
    this.trailing,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduceSetting = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final reduce = reduceSetting || MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCard = constraints.maxWidth > 540;
            final effTop = isCard ? 16.0 : topInset;
            final heroHeight = effTop + 184.0;
            final sheetTop = heroHeight - 54.0;
            final sheetRadius = isCard ? 54.0 : 46.0;

            Widget list = ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                24,
                28,
                24,
                math.max(34, bottomInset + 28),
              ),
              children: [
                if (subtitle != null && subtitle!.trim().isNotEmpty)
                  ProfileRise(
                    index: 0,
                    enabled: !reduce,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 18),
                      child: Text(
                        subtitle!,
                        style: AppFont.primary(
                          fontSize: 15,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                  ),
                ...children,
              ],
            );

            if (onRefresh != null) {
              list = RefreshIndicator(
                color: AppTheme.accent(context),
                backgroundColor: AppTheme.surface2(context),
                onRefresh: onRefresh!,
                child: list,
              );
            }

            final content = Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: heroHeight,
                  child: ProfileHeroHeader(
                    title: title,
                    topInset: effTop,
                    isHub: false,
                    onBack: onBack,
                    trailing: trailing,
                  ),
                ),
                Positioned.fill(
                  top: sheetTop,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(sheetRadius),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(sheetRadius),
                      ),
                      child: list,
                    ),
                  ),
                ),
              ],
            );

            if (!isCard) return content;

            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(54),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTheme.surface1(context),
                        borderRadius: BorderRadius.circular(54),
                        border: Border.all(
                          color: AppTheme.border(context),
                        ),
                      ),
                      child: content,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Alias retrocompatible.
class ProfileSubHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBackButton;

  const ProfileSubHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          if (showBackButton)
            ProfileHeaderCircleButton(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
            )
          else
            const SizedBox(width: 46, height: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ),
          const SizedBox(width: 12),
          trailing ?? const SizedBox(width: 46, height: 46),
        ],
      ),
    );
  }
}

/// Título de sección discreto estilo HTML `.g > h2`.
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
    return Padding(
      padding: EdgeInsets.fromLTRB(6, first ? 2 : 24, 6, 10),
      child: Text(
        text,
        style: AppFont.primary(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppTheme.textSecondary(context),
        ),
      ),
    );
  }
}

/// Posición de una fila dentro de un `ProfileGroupCard` para bordes 31px / 8px.
enum ProfileRowPosition { only, first, middle, last }

BorderRadius profileGroupItemRadius(ProfileRowPosition pos) {
  switch (pos) {
    case ProfileRowPosition.only:
      return BorderRadius.circular(31);
    case ProfileRowPosition.first:
      return const BorderRadius.only(
        topLeft: Radius.circular(31),
        topRight: Radius.circular(31),
        bottomLeft: Radius.circular(8),
        bottomRight: Radius.circular(8),
      );
    case ProfileRowPosition.middle:
      return BorderRadius.circular(8);
    case ProfileRowPosition.last:
      return const BorderRadius.only(
        topLeft: Radius.circular(8),
        topRight: Radius.circular(8),
        bottomLeft: Radius.circular(31),
        bottomRight: Radius.circular(31),
      );
  }
}

class _ProfileRowScope extends InheritedWidget {
  final ProfileRowPosition position;

  const _ProfileRowScope({
    required this.position,
    required super.child,
  });

  static ProfileRowPosition of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_ProfileRowScope>()
            ?.position ??
        ProfileRowPosition.only;
  }

  @override
  bool updateShouldNotify(covariant _ProfileRowScope oldWidget) =>
      oldWidget.position != position;
}

/// Grupo segmentado estilo HTML `.list` (4px gap, 31px puntas, 8px interior).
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

  ProfileRowPosition _positionFor(int index, int count) {
    if (count <= 1) return ProfileRowPosition.only;
    if (index == 0) return ProfileRowPosition.first;
    if (index == count - 1) return ProfileRowPosition.last;
    return ProfileRowPosition.middle;
  }

  @override
  Widget build(BuildContext context) {
    if (padding != null) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: AppTheme.surface3(context),
          borderRadius: BorderRadius.circular(31),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    final count = children.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          _ProfileRowScope(
            position: _positionFor(i, count),
            child: children[i],
          ),
          if (i < count - 1) const SizedBox(height: 4),
        ],
      ],
    );
  }
}

/// Fila interactiva segmentada (minHeight 66, bg3, icono circular en bg1).
class ProfileGroupRow extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? valueText;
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
    this.trailing,
    this.showChevron = false,
    this.isDanger = false,
    this.onTap,
    this.horizontalGap = 14,
  });

  @override
  State<ProfileGroupRow> createState() => _ProfileGroupRowState();
}

class _ProfileGroupRowState extends State<ProfileGroupRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final pos = _ProfileRowScope.of(context);
    final radius = profileGroupItemRadius(pos);
    final bg = _pressed
        ? AppTheme.surface4(context)
        : AppTheme.surface3(context);

    final rowContent = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      constraints: const BoxConstraints(minHeight: 66),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
      ),
      padding: EdgeInsets.fromLTRB(
        widget.leading != null ? 14 : 22,
        12,
        18,
        12,
      ),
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
                  style: AppFont.primary(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.1,
                    color: widget.isDanger
                        ? AppTheme.danger(context)
                        : AppTheme.textPrimary(context),
                  ),
                ),
                if (widget.subtitle != null &&
                    widget.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle!,
                    style: AppFont.primary(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: AppTheme.textTertiary(context),
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.valueText != null &&
              widget.valueText!.trim().isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(
              widget.valueText!,
              style: AppFont.primary(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ],
          if (widget.trailing != null) ...[
            const SizedBox(width: 10),
            widget.trailing!,
          ],
          if (widget.showChevron) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppTheme.textTertiary(context),
            ),
          ],
        ],
      ),
    );

    if (!interactive) return rowContent;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        widget.onTap!();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: rowContent,
      ),
    );
  }
}

/// Icono circular 40x40 en surface1 (estilo HTML `.ic`).
class ProfileSettingIconBox extends StatelessWidget {
  final String? svgString;
  final IconData? icon;
  final bool highlight;

  const ProfileSettingIconBox({
    super.key,
    this.svgString,
    this.icon,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final iconColor = highlight ? accent : AppTheme.textPrimary(context);

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.surface1(context),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: 20, color: iconColor)
          : ProfileSvgIcons.svg(
              svgString ?? ProfileSvgIcons.about,
              size: 20,
              color: iconColor,
            ),
    );
  }
}

/// Interruptor tipo píldora 52x30 con rebote suave (estilo HTML `.sw`).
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
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return Opacity(
      opacity: enabled ? 1.0 : 0.42,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled && onChanged != null
            ? () {
                unawaited(HapticFeedback.selectionClick());
                onChanged!(!value);
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          width: 52,
          height: 30,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            color: value ? accent : AppTheme.surface1(context),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: const Cubic(0.3, 1.4, 0.5, 1.0),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? onAccent : AppTheme.textTertiary(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum ProfileButtonVariant { primary, soft, danger }

/// Botón píldora completo (64px height, radius 34).
class ProfileActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final ProfileButtonVariant variant;
  final Widget? leadingIcon;
  final bool loading;
  final bool enabled;

  const ProfileActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.variant = ProfileButtonVariant.primary,
    this.leadingIcon,
    this.loading = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final danger = AppTheme.danger(context);

    final Color bgColor;
    final Color textColor;

    switch (variant) {
      case ProfileButtonVariant.primary:
        bgColor = accent;
        textColor = onAccent;
        break;
      case ProfileButtonVariant.soft:
        bgColor = AppTheme.surface3(context);
        textColor = AppTheme.textPrimary(context);
        break;
      case ProfileButtonVariant.danger:
        bgColor = AppTheme.dangerDim(context);
        textColor = danger;
        break;
    }

    final active = enabled && !loading && onTap != null;

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: ProfilePressScale(
          pressedScale: 0.985,
          onTap: active ? onTap : null,
          child: Container(
            width: double.infinity,
            height: 64,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(34),
            ),
            alignment: Alignment.center,
            child: loading
                ? PivoteLoader(
                    size: 20,
                    strokeWidth: 2.4,
                    color: textColor,
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (leadingIcon != null) ...[
                        leadingIcon!,
                        const SizedBox(width: 10),
                      ],
                      Text(
                        label,
                        style: AppFont.primary(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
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

/// Botón tipo píldora compacto (38px height, radius 19, usado en Editar/Estado/Dispositivos).
class ProfileMiniPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color? backgroundColor;
  final Color? textColor;

  const ProfileMiniPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.backgroundColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return ProfilePressScale(
      pressedScale: 0.94,
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        onTap();
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: backgroundColor ?? AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(19),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppFont.primary(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: textColor ?? AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

/// Campo de texto tipo píldora de 62px (compatible con HTML `.field` y `.two`).
class ProfilePillField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String placeholder;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final bool readOnly;
  final BorderRadius? borderRadius;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  const ProfilePillField({
    super.key,
    required this.controller,
    this.focusNode,
    required this.placeholder,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.readOnly = false,
    this.borderRadius,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.leading,
    this.trailing,
  });

  @override
  State<ProfilePillField> createState() => _ProfilePillFieldState();
}

class _ProfilePillFieldState extends State<ProfilePillField> {
  late final FocusNode _node;
  bool _ownsNode = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode != null) {
      _node = widget.focusNode!;
    } else {
      _node = FocusNode();
      _ownsNode = true;
    }
    _node.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() => _focused = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    if (_ownsNode) _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.circular(31);
    final ink = AppTheme.textPrimary(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _node.requestFocus();
        widget.onTap?.call();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        height: 62,
        decoration: BoxDecoration(
          color: AppTheme.surface3(context),
          borderRadius: radius,
          boxShadow: _focused && !widget.readOnly
              ? [BoxShadow(color: ink, spreadRadius: 2.0, blurRadius: 0)]
              : null,
        ),
        padding: EdgeInsets.only(
          left: widget.leading != null ? 18 : 24,
          right: widget.trailing != null ? 10 : 24,
        ),
        alignment: Alignment.center,
        child: Row(
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: _node,
                readOnly: widget.readOnly,
                obscureText: widget.obscureText,
                keyboardType: widget.keyboardType,
                textInputAction: widget.textInputAction,
                textCapitalization: widget.textCapitalization,
                contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                onTap: widget.onTap,
                cursorColor: ink,
                cursorWidth: 1.7,
                style: AppFont.primary(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: widget.readOnly
                      ? AppTheme.textSecondary(context)
                      : ink,
                ),
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  hintText: widget.placeholder,
                  hintStyle: AppFont.primary(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
      ),
    );
  }
}

/// Avatar circular limpio estilo HTML `.av` (con borde opcional del fondo `bg1`).
class ProfileAvatarWithRing extends StatelessWidget {
  final double size;
  final Uint8List? avatarBytes;
  final String? imagePath;
  final String? photoUrl;
  final String fallbackInitial;
  final VoidCallback? onTap;

  const ProfileAvatarWithRing({
    super.key,
    this.size = 112,
    this.avatarBytes,
    this.imagePath,
    this.photoUrl,
    required this.fallbackInitial,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    ImageProvider<Object>? imageProvider;
    if (avatarBytes != null && avatarBytes!.isNotEmpty) {
      imageProvider = MemoryImage(avatarBytes!);
    } else if (!kIsWeb && imagePath != null && imagePath!.isNotEmpty) {
      final f = File(imagePath!);
      if (f.existsSync()) imageProvider = FileImage(f);
    } else if (photoUrl != null && photoUrl!.isNotEmpty) {
      imageProvider = NetworkImage(photoUrl!);
    }

    final bg = AppTheme.textPrimary(context);
    final fg = AppTheme.surface1(context);

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        image: imageProvider != null
            ? DecorationImage(image: imageProvider, fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: imageProvider == null
          ? Text(
              fallbackInitial,
              style: AppFont.primary(
                fontSize: size * 0.31,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            )
          : null,
    );

    if (onTap == null) return avatar;
    return ProfilePressScale(
      pressedScale: 0.95,
      onTap: onTap,
      child: avatar,
    );
  }
}

/// Píldora moderna de estado de cuenta (Admin / VIP / Estándar).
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
    final accent = AppTheme.accent(context);
    final normalizedPlan = (plan ?? '').trim().toLowerCase();
    final isAdmin = normalizedPlan == 'admin';

    if (isVip || isAdmin) {
      final label = isAdmin
          ? (compact ? 'Admin' : 'Administrador')
          : (compact ? 'VIP' : 'Miembro VIP');
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 4 : 5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: AppTheme.surface3(context),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: AppFont.primary(
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        compact ? 'Estándar' : 'Plan Estándar',
        style: AppFont.primary(
          fontSize: compact ? 12 : 13,
          fontWeight: FontWeight.w500,
          color: AppTheme.textSecondary(context),
        ),
      ),
    );
  }
}
