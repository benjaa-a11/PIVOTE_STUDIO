import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';

class FloatingBottomBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<FloatingBottomBarItem> items;

  FloatingBottomBar({
    super.key,
    int? currentIndex,
    int? selectedIndex,
    ValueChanged<int>? onTap,
    ValueChanged<int>? onDestinationSelected,
    List<FloatingBottomBarItem>? items,
    List<FloatingBottomBarItem>? destinations,
  })  : currentIndex = selectedIndex ?? currentIndex ?? 0,
        onTap = onDestinationSelected ?? onTap ?? ((_) {}),
        items = destinations ?? items ?? const [];

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final width = MediaQuery.sizeOf(context).width;
    final hMargin = width >= 600 ? 24.0 : 18.0;
    final safeIndex = currentIndex.clamp(0, items.length - 1);

    final barBg = p.isDark
        ? (p.isOled
            ? const Color(0xE60A0A0A)
            : const Color(0xE0171B26))
        : const Color(0xEBFFFFFF);

    return SafeArea(
      top: false,
      left: false,
      right: false,
      minimum: EdgeInsets.only(bottom: bottomInset > 0 ? 8 : 16),
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: hMargin),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              height: 66,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(33),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: p.isDark ? 0.52 : 0.10),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(33),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: barBg,
                      borderRadius: BorderRadius.circular(33),
                      border: Border.all(color: p.line, width: 1),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final tabWidth = constraints.maxWidth / items.length;
                        return Stack(
                          children: [
                            // Píldora activa deslizante
                            AnimatedPositioned(
                              duration: calm
                                  ? Duration.zero
                                  : const Duration(milliseconds: 280),
                              curve: kPvRise,
                              left: safeIndex * tabWidth,
                              top: 0,
                              bottom: 0,
                              width: tabWidth,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: p.acc,
                                  borderRadius: BorderRadius.circular(28),
                                ),
                              ),
                            ),
                            Row(
                              children: List.generate(items.length, (index) {
                                final item = items[index];
                                final isSelected = index == safeIndex;
                                return Expanded(
                                  child: _BarTab(
                                    item: item,
                                    isSelected: isSelected,
                                    calm: calm,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      onTap(index);
                                    },
                                  ),
                                );
                              }),
                            ),
                          ],
                        );
                      },
                    ),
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

class FloatingBottomBarItem {
  final Widget icon;
  final Widget? activeIcon;
  final String label;
  final bool showLiveDot;

  FloatingBottomBarItem({
    required dynamic icon,
    dynamic activeIcon,
    required this.label,
    this.showLiveDot = false,
  })  : icon = icon is IconData ? Icon(icon) : (icon as Widget),
        activeIcon = activeIcon == null
            ? null
            : (activeIcon is IconData
                ? Icon(activeIcon)
                : (activeIcon as Widget));
}

class _BarTab extends StatelessWidget {
  final FloatingBottomBarItem item;
  final bool isSelected;
  final bool calm;
  final VoidCallback onTap;

  const _BarTab({
    required this.item,
    required this.isSelected,
    required this.calm,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final fg = isSelected ? p.on : p.ink2;

    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      child: PvPress(
        scale: 0.94,
        onTap: onTap,
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedScale(
                    scale: isSelected ? 1.05 : 1.0,
                    duration: calm
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: IconTheme(
                      data: IconThemeData(color: fg, size: 21),
                      child: isSelected && item.activeIcon != null
                          ? item.activeIcon!
                          : item.icon,
                    ),
                  ),
                  if (item.showLiveDot)
                    Positioned(
                      right: -5,
                      top: -2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: kPvLiveRed,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? p.acc : p.bg1,
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration:
                    calm ? Duration.zero : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: pvFont(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                  height: 1.1,
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
