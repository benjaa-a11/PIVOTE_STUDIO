import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/wakelock_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final themeProvider = context.watch<ThemeProvider>();
    final wakelockService = context.watch<WakelockService>();
    final scalePct = (themeProvider.textScaleFactor * 100).round();

    return ProfileSubsectionScaffold(
      title: 'Apariencia',
      subtitle: 'Tema visual y confort de lectura',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Tema de la interfaz', first: true),
              ProfileGroupCard(
                padding: const EdgeInsets.all(14),
                highlighted: true,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _ThemePreviewOption(
                          label: 'Claro',
                          mode: ThemeMode.light,
                          selected: themeProvider.themeMode == ThemeMode.light,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            themeProvider.setThemeMode(ThemeMode.light);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ThemePreviewOption(
                          label: 'Oscuro',
                          mode: ThemeMode.dark,
                          selected: themeProvider.themeMode == ThemeMode.dark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            themeProvider.setThemeMode(ThemeMode.dark);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ThemePreviewOption(
                          label: 'Sistema',
                          mode: ThemeMode.system,
                          selected: themeProvider.themeMode == ThemeMode.system,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            themeProvider.setThemeMode(ThemeMode.system);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Texto y pantalla'),
              ProfileGroupCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Tamaño de texto',
                              style: V5Typography.sans(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: pal.text,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9.5,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: pal.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: pal.accent.withValues(alpha: 0.30),
                                ),
                              ),
                              child: Text(
                                '$scalePct%',
                                style: V5Typography.mono(
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'A',
                              style: V5Typography.sans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: pal.muted,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: pal.accent,
                                  inactiveTrackColor: pal.switchOff,
                                  thumbColor: pal.isDark
                                      ? V5Colors.white
                                      : pal.accent,
                                  overlayColor:
                                      pal.accent.withValues(alpha: 0.16),
                                  trackHeight: 4,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 8.5,
                                  ),
                                ),
                                child: Slider(
                                  min: 1,
                                  max: 5,
                                  divisions: 4,
                                  value: themeProvider.textScaleStep.toDouble(),
                                  onChanged: (val) {
                                    HapticFeedback.selectionClick();
                                    themeProvider.setTextScaleStep(val.round());
                                  },
                                ),
                              ),
                            ),
                            Text(
                              'A',
                              style: V5Typography.sans(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: pal.text,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Reducir animaciones',
                    subtitle: 'Menos movimiento en transiciones y anillos',
                    onTap: () => themeProvider
                        .setReduceAnimations(!themeProvider.reduceAnimations),
                    trailing: ProfileSwitch(
                      value: themeProvider.reduceAnimations,
                      onChanged: (val) =>
                          themeProvider.setReduceAnimations(val),
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Pantalla siempre activa',
                    subtitle: 'Evita que la pantalla se apague mientras usás la app',
                    onTap: () => wakelockService.toggle(),
                    trailing: ProfileSwitch(
                      value: wakelockService.keepScreenOn,
                      onChanged: (val) =>
                          wakelockService.setKeepScreenOn(val),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThemePreviewOption extends StatelessWidget {
  final String label;
  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ThemePreviewOption({
    required this.label,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);

    return ApplePressable(
      scaleDownFactor: 0.96,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 82,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? pal.accent : pal.border,
                width: selected ? 1.8 : 1,
              ),
              color: mode == ThemeMode.light
                  ? AppColors.lightBg
                  : mode == ThemeMode.dark
                      ? V5Colors.canvas
                      : null,
              gradient: mode == ThemeMode.system
                  ? const LinearGradient(
                      colors: [
                        AppColors.lightBg,
                        AppColors.lightBg,
                        V5Colors.canvas,
                        V5Colors.canvas,
                      ],
                      stops: [0.0, 0.5, 0.5, 1.0],
                    )
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  top: -18,
                  right: -18,
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          V5Colors.violet500.withValues(alpha: 0.34),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  top: 14,
                  height: 7,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: mode == ThemeMode.dark
                          ? const Color(0xFF232331)
                          : AppColors.lightBorder2,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 29,
                  height: 30,
                  right: 26,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: mode == ThemeMode.dark
                          ? const Color(0xFF12121B)
                          : AppColors.lightBg1,
                      border: Border.all(
                        color: mode == ThemeMode.dark
                            ? const Color(0x18FFFFFF)
                            : AppColors.lightBorder,
                      ),
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    right: 7,
                    bottom: 7,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: pal.accent,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const V5VectorIcon(
                        kind: V5IconKind.check,
                        size: 11.5,
                        strokeWidth: 2.3,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: V5Typography.sans(
              fontSize: 12.8,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? pal.text : pal.muted,
            ),
          ),
        ],
      ),
    );
  }
}
