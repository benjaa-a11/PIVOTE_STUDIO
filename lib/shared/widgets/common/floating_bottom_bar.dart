import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

/// Barra inferior flotante **Pivote v5.0** con cristal obsidiana esmerilado y
/// cápsula activa deslizante con física de resorte (`Cubic(0.16, 1, 0.3, 1)`).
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
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final count = items.isEmpty ? 1 : items.length;
    final safeIndex = currentIndex.clamp(0, count - 1);

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          margin: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            bottomInset > 0 ? bottomInset + 8 : 16,
          ),
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.72 : 0.14),
                blurRadius: 34,
                spreadRadius: -4,
                offset: const Offset(0, 16),
              ),
              BoxShadow(
                color: accent.withValues(alpha: isDark ? 0.14 : 0.05),
                blurRadius: 24,
                spreadRadius: -6,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Container(
                padding: const EdgeInsets.all(5.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xE00A0A0F)
                      : AppColors.lightBg1.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: isDark
                        ? V5Colors.white.withValues(alpha: 0.13)
                        : AppColors.lightBorder,
                    width: 1.0,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tabWidth = constraints.maxWidth / count;

                    return Stack(
                      children: [
                        // Cápsula luminosa deslizante detrás del tab activo
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 300),
                          curve: V5Motion.springOut,
                          left: safeIndex * tabWidth,
                          top: 0,
                          bottom: 0,
                          width: tabWidth,
                          child: IgnorePointer(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20.5),
                                color: isDark
                                    ? V5Colors.violet500.withValues(alpha: 0.16)
                                    : accent.withValues(alpha: 0.10),
                                border: Border.all(
                                  color: isDark
                                      ? V5Colors.violet400
                                          .withValues(alpha: 0.28)
                                      : accent.withValues(alpha: 0.20),
                                  width: 1,
                                ),
                              ),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: Container(
                                  width: 20,
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    color: isDark ? V5Colors.violet300 : accent,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                    boxShadow: isDark
                                        ? [
                                            BoxShadow(
                                              color: V5Colors.violet400
                                                  .withValues(alpha: 0.70),
                                              blurRadius: 8,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Pestañas interactivas
                        Row(
                          children: List.generate(items.length, (index) {
                            final item = items[index];
                            final isSelected = index == safeIndex;

                            return Expanded(
                              child: _BarTab(
                                item: item,
                                isSelected: isSelected,
                                onTap: () {
                                  if (!isSelected) {
                                    HapticFeedback.selectionClick();
                                  }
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
    );
  }
}

class FloatingBottomBarItem {
  final Widget icon;
  final Widget? activeIcon;
  final String label;

  FloatingBottomBarItem({
    required dynamic icon,
    dynamic activeIcon,
    required this.label,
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
  final VoidCallback onTap;

  const _BarTab({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final activeTextCol = isDark ? V5Colors.white : AppTheme.accent(context);
    final inactiveColor =
        isDark ? const Color(0xFF8A8A9A) : AppTheme.textTertiary(context);

    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      child: ApplePressable(
        scaleDownFactor: 0.93,
        borderRadius: BorderRadius.circular(20),
        enableHaptics: false,
        onTap: onTap,
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 2),
              AnimatedScale(
                scale: isSelected ? 1.06 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: V5Motion.springOut,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: KeyedSubtree(
                    key: ValueKey<bool>(isSelected),
                    child: isSelected && item.activeIcon != null
                        ? item.activeIcon!
                        : item.icon,
                  ),
                ),
              ),
              const SizedBox(height: 3.5),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: AppFont.primary(
                  fontSize: 10.8,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  letterSpacing: -0.1,
                  color: isSelected ? activeTextCol : inactiveColor,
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
