import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/wakelock_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final wakelockService = context.watch<WakelockService>();
    final scalePct = (themeProvider.textScaleFactor * 100).round();

    return PvPage(
      title: 'Tema y apariencia',
      subtitle: 'Tema visual y confort de lectura',
      children: [
        const PvSectionTitle('Tema de la interfaz'),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: PvCard(
            borderRadius: const BorderRadius.all(Radius.circular(kPvBig)),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: _ThemeOption(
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
                  child: _ThemeOption(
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
                  child: _ThemeOption(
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
          ),
        ),
        PvGroup(
          title: 'Movimiento',
          items: [
            PvItem(
              icon: Icons.animation_rounded,
              title: 'Reducir animaciones',
              subtitle: 'Transiciones y anillos más simples',
              switchValue: themeProvider.reduceAnimations,
              onSwitch: (v) => themeProvider.setReduceAnimations(v),
            ),
          ],
        ),
        const PvSectionTitle('Texto y pantalla'),
        PvCard(
          borderRadius: const BorderRadius.all(Radius.circular(kPvBig)),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tamaño de texto',
                    style: AppFont.primary(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '$scalePct%',
                      style: AppFont.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'A',
                    style: AppFont.primary(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppTheme.textPrimary(context),
                        inactiveTrackColor: AppTheme.surface1(context),
                        thumbColor: AppTheme.textPrimary(context),
                        overlayColor:
                            AppTheme.textPrimary(context).withValues(alpha: 0.12),
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 9,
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
                    style: AppFont.primary(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        PvGroup(
          items: [
            PvItem(
              icon: Icons.screen_lock_portrait_outlined,
              title: 'Pantalla siempre activa',
              subtitle: 'Evita que la pantalla se apague en la app',
              switchValue: wakelockService.keepScreenOn,
              onSwitch: (v) => wakelockService.setKeepScreenOn(v),
            ),
          ],
        ),
      ],
    );
  }
}

/// Vista previa del tema, como las tarjetas del HTML.
class _ThemeOption extends StatelessWidget {
  final String label;
  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.label,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.textPrimary(context);
    final isDarkPreview = mode == ThemeMode.dark;

    return PvPress(
      scale: 0.96,
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 96,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected ? ink : AppTheme.border(context),
                width: selected ? 2 : 1,
              ),
              color: mode == ThemeMode.light
                  ? AppColors.lightBg
                  : mode == ThemeMode.dark
                      ? AppColors.darkBg
                      : null,
              gradient: mode == ThemeMode.system
                  ? const LinearGradient(
                      colors: [
                        AppColors.lightBg,
                        AppColors.lightBg,
                        AppColors.darkBg,
                        AppColors.darkBg,
                      ],
                      stops: [0.0, 0.5, 0.5, 1.0],
                    )
                  : null,
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -18,
                  right: -18,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          (isDarkPreview
                                  ? AppColors.darkAccent
                                  : AppColors.lightAccent)
                              .withValues(alpha: 0.28),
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
                  height: 8,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: isDarkPreview
                          ? AppColors.darkBg3
                          : AppColors.lightBorder2,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 30,
                  height: 36,
                  right: 26,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: isDarkPreview
                          ? AppColors.darkBg2
                          : AppColors.lightBg1,
                      border: Border.all(
                        color: isDarkPreview
                            ? AppColors.darkBorder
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
                        color: ink,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: AppTheme.surface1(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? ink : AppTheme.textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }
}