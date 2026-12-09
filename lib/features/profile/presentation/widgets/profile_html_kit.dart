import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';

/// Kit visual del prototipo HTML "Mi perfil".
/// Lo usan el perfil, ediciÃ³n, estado de cuenta, dispositivos y todos los ajustes.
/// Solo usa tokens del tema: no define colores de acento propios.

const Curve kPvRise = Cubic(0.2, 0.8, 0.2, 1);
const Curve kPvSpring = Cubic(0.3, 1.4, 0.5, 1);
const double kPvBig = 31;
const double kPvSmall = 8;

BorderRadius pvRadiusFor(int index, int count) {
  final top = index == 0 ? kPvBig : kPvSmall;
  final bottom = index == count - 1 ? kPvBig : kPvSmall;
  return BorderRadius.vertical(
    top: Radius.circular(top),
    bottom: Radius.circular(bottom),
  );
}

BorderRadius pvHorizontalRadiusFor(int index, int count) {
  return BorderRadius.horizontal(
    left: Radius.circular(index == 0 ? kPvBig : kPvSmall),
    right: Radius.circular(index == count - 1 ? kPvBig : kPvSmall),
  );
}

double pvHorizontalPadding(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= 600 ? 32 : 24;
}

/// Entrada escalonada: fade + subida de 14px (como `.stg>*` del HTML).
class PvRise extends StatefulWidget {
  const PvRise({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<PvRise> createState() => _PvRiseState();
}

class _PvRiseState extends State<PvRise> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 10) * 40;
    final total = 500 + delay;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1, curve: kPvRise),
    );
    if (context.read<ThemeProvider>().reduceAnimations) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        if (t >= 1) return child!;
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

/// PÃ¡gina de ajustes/perfil: hero con tÃ­tulo + hoja que se superpone.
class PvPage extends StatelessWidget {
  const PvPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
    this.onRefresh,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget? trailing;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final hPad = pvHorizontalPadding(context);
    final canPop = Navigator.of(context).canPop();
    final items = <Widget>[
      if (subtitle != null) PvLead(subtitle!),
      ...children,
    ];

    final scroll = CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: PvHero(
            height: padding.top + 190,
            title: title,
            showBack: canPop,
            trailing: trailing,
          ),
        ),
        SliverToBoxAdapter(
          child: Transform.translate(
            offset: const Offset(0, -56),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SizedBox(
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(54),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        28,
                        hPad,
                        34 + padding.bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < items.length; i++)
                            PvRise(index: i, child: items[i]),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: onRefresh == null
          ? scroll
          : RefreshIndicator(
              color: AppTheme.textPrimary(context),
              backgroundColor: AppTheme.surface1(context),
              edgeOffset: padding.top,
              onRefresh: onRefresh!,
              child: scroll,
            ),
    );
  }
}

class PvHero extends StatelessWidget {
  const PvHero({
    super.key,
    required this.height,
    required this.title,
    this.showBack = false,
    this.trailing,
  });

  final double height;
  final String title;
  final bool showBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final hasTopBar = showBack || trailing != null;
    return SizedBox(
      height: height,
      child: ClipRect(
        child: ColoredBox(
          color: AppTheme.surface4(context),
          child: Stack(
            children: [
              Positioned(
                left: -84,
                top: top + 70,
                child: _PvDisc(size: 210, color: AppTheme.surface3(context)),
              ),
              Positioned(
                right: -70,
                top: top + 100,
                child: _PvDisc(size: 190, color: AppTheme.border(context)),
              ),
              if (showBack)
                Positioned(
                  left: 20,
                  top: top + 22,
                  child: PvIconButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 30,
                    tooltip: 'Volver',
                    onTap: () => Navigator.maybePop(context),
                  ),
                ),
              if (trailing != null)
                Positioned(right: 20, top: top + 22, child: trailing!),
              Positioned(
                left: 24,
                right: 24,
                top: top + (hasTopBar ? 78 : 56),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.32,
                    height: 1.1,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PvDisc extends StatelessWidget {
  const _PvDisc({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Feedback de presiÃ³n: se encoge como `:active` del prototipo.
class PvPress extends StatefulWidget {
  const PvPress({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.92,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PvPress> createState() => _PvPressState();
}

class _PvPressState extends State<PvPress> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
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
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class PvIconButton extends StatelessWidget {
  const PvIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.iconSize = 22,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final button = PvPress(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.surface1(context),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
    return tooltip == null
        ? button
        : Tooltip(message: tooltip!, child: button);
  }
}

class PvIconBox extends StatelessWidget {
  const PvIconBox({super.key, required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.surface1(context),
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: 20,
        color: color ?? AppTheme.textPrimary(context),
      ),
    );
  }
}

class PvCard extends StatelessWidget {
  const PvCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(kPvBig)),
    this.padding = EdgeInsets.zero,
    this.onTap,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface3(context),
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        highlightColor: AppTheme.surface4(context),
        splashFactory: NoSplash.splashFactory,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class PvLead extends StatelessWidget {
  const PvLead(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 22),
      child: Text(
        text,
        style: AppFont.primary(
          fontSize: 15.5,
          fontWeight: FontWeight.w500,
          height: 1.55,
          color: AppTheme.textSecondary(context),
        ),
      ),
    );
  }
}

class PvSectionTitle extends StatelessWidget {
  const PvSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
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

/// Descriptor de una fila del grupo. Las esquinas se calculan solas (31/8).
class PvItem {
  const PvItem({
    required this.title,
    this.icon,
    this.leading,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.switchValue,
    this.onSwitch,
    this.danger = false,
    this.disabled = false,
  });

  final String title;
  final IconData? icon;
  final Widget? leading;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;
  final bool danger;
  final bool disabled;
}

class PvGroup extends StatelessWidget {
  const PvGroup({
    super.key,
    this.title,
    required this.items,
    this.bottom = 24,
  });

  final String? title;
  final List<PvItem> items;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) PvSectionTitle(title!),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: _PvRowShell(
                item: items[i],
                radius: pvRadiusFor(i, items.length),
              ),
            ),
        ],
      ),
    );
  }
}

class _PvRowShell extends StatelessWidget {
  const _PvRowShell({required this.item, required this.radius});

  final PvItem item;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final onSwitch = item.onSwitch;
    final switchValue = item.switchValue;
    VoidCallback? tap = item.onTap;
    if (tap == null && onSwitch != null && switchValue != null) {
      tap = () => onSwitch(!switchValue);
    }
    if (item.disabled) tap = null;

    final hasLead = item.leading != null || item.icon != null;

    return Opacity(
      opacity: item.disabled ? 0.4 : 1,
      child: Material(
        color: AppTheme.surface3(context),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          borderRadius: radius,
          highlightColor: AppTheme.surface4(context),
          splashFactory: NoSplash.splashFactory,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
              child: Row(
                children: [
                  if (item.leading != null)
                    item.leading!
                  else if (item.icon != null)
                    PvIconBox(icon: item.icon!),
                  if (hasLead) const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFont.primary(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: item.danger
                                ? AppTheme.danger(context)
                                : AppTheme.textPrimary(context),
                          ),
                        ),
                        if (item.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppFont.primary(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              height: 1.3,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (item.value != null)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Text(
                          item.value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFont.primary(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ),
                    ),
                  if (item.trailing != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: item.trailing!,
                    ),
                  if (switchValue != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: PvSwitch(value: switchValue),
                    ),
                  if (item.chevron)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppTheme.textTertiary(context),
                      ),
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

/// Switch del HTML: pista 52x30, perilla que se desliza con rebote.
class PvSwitch extends StatelessWidget {
  const PvSwitch({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 52,
      height: 30,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: value
            ? AppTheme.textPrimary(context)
            : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(15),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 220),
        curve: kPvSpring,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: value
                ? AppTheme.surface1(context)
                : AppTheme.textTertiary(context),
          ),
        ),
      ),
    );
  }
}

enum PvTone { primary, ghost, danger }

class PvButton extends StatelessWidget {
  const PvButton({
    super.key,
    required this.label,
    this.onTap,
    this.tone = PvTone.primary,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onTap;
  final PvTone tone;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final (bg, fg) = switch (tone) {
      PvTone.primary => (
          AppTheme.textPrimary(context),
          AppTheme.surface1(context),
        ),
      PvTone.ghost => (
          AppTheme.surface3(context),
          AppTheme.textPrimary(context),
        ),
      PvTone.danger => (
          AppTheme.surface3(context),
          AppTheme.danger(context),
        ),
    };

    return Opacity(
      opacity: onTap == null && !loading ? 0.35 : 1,
      child: PvPress(
        onTap: enabled ? onTap : null,
        scale: 0.985,
        child: Container(
          width: double.infinity,
          height: 62,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(31),
          ),
          child: loading
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: fg,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 21, color: fg),
                      const SizedBox(width: 12),
                    ],
                    Text(
                      label,
                      style: AppFont.primary(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class PvPill extends StatelessWidget {
  const PvPill({super.key, required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return PvPress(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: AppTheme.textPrimary(context)),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: AppFont.primary(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PvAvatar extends StatelessWidget {
  const PvAvatar({
    super.key,
    this.size = 86,
    this.avatarBytes,
    this.imagePath,
    this.photoUrl,
    required this.fallbackInitial,
    this.onTap,
  });

  final double size;
  final Uint8List? avatarBytes;
  final String? imagePath;
  final String? photoUrl;
  final String fallbackInitial;
  final VoidCallback? onTap;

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
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            )
          : null,
    );

    if (onTap == null) return avatar;
    return PvPress(
      scale: 0.95,
      onTap: onTap,
      child: avatar,
    );
  }
}




