import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/wakelock_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  static const _accents = <({String key, String label})>[
    (key: '', label: 'Auto'),
    (key: '#FF4DA6', label: 'Rosa'),
    (key: '#C6F432', label: 'Lima'),
    (key: '#4DD8FF', label: 'Cian'),
  ];

  static String _scaleLabel(int step) {
    switch (step) {
      case 1:
        return 'Compacto';
      case 2:
        return 'Pequeño';
      case 3:
        return 'Normal';
      case 4:
        return 'Grande';
      case 5:
        return 'Máximo';
      default:
        return 'Normal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final wakelock = context.watch<WakelockService>();
    final reduce = themeProvider.reduceAnimations;
    final followSystem = themeProvider.themeMode == ThemeMode.system;

    final selectedPreset = followSystem
        ? null
        : themeProvider.themeMode == ThemeMode.light
        ? _ThemePreset.light
        : (themeProvider.oledBlack ? _ThemePreset.oled : _ThemePreset.dark);

    return ProfileSubsectionScaffold(
      title: 'Tema y apariencia',
      subtitle: 'Personaliza los colores, el tamaño de texto y la respuesta visual.',
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: const ProfileSectionTitle('Estilo visual', first: true),
        ),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: Row(
            children: [
              Expanded(
                child: _ThemePreviewCard(
                  label: 'Oscuro',
                  preset: _ThemePreset.dark,
                  selected: selectedPreset == _ThemePreset.dark,
                  accentKey: themeProvider.accentKey,
                  position: 0,
                  total: 3,
                  onTap: () => themeProvider.applyThemePreset(
                    mode: ThemeMode.dark,
                    oledBlack: false,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _ThemePreviewCard(
                  label: 'Negro total',
                  preset: _ThemePreset.oled,
                  selected: selectedPreset == _ThemePreset.oled,
                  accentKey: themeProvider.accentKey,
                  position: 1,
                  total: 3,
                  onTap: () => themeProvider.applyThemePreset(
                    mode: ThemeMode.dark,
                    oledBlack: true,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _ThemePreviewCard(
                  label: 'Claro',
                  preset: _ThemePreset.light,
                  selected: selectedPreset == _ThemePreset.light,
                  accentKey: themeProvider.accentKey,
                  position: 2,
                  total: 3,
                  onTap: () => themeProvider.applyThemePreset(
                    mode: ThemeMode.light,
                    oledBlack: false,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.brightness_auto_rounded,
                ),
                title: 'Seguir al sistema',
                subtitle: 'Alternar claro u oscuro automáticamente',
                trailing: ProfileSwitch(
                  value: followSystem,
                  onChanged: (value) {
                    themeProvider.applyThemePreset(
                      mode: value ? ThemeMode.system : ThemeMode.dark,
                      oledBlack: themeProvider.oledBlack,
                    );
                  },
                ),
                onTap: () {
                  themeProvider.applyThemePreset(
                    mode: followSystem ? ThemeMode.dark : ThemeMode.system,
                    oledBlack: themeProvider.oledBlack,
                  );
                },
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 4,
          enabled: !reduce,
          child: const ProfileSectionTitle('Color de acento'),
        ),
        ProfileRise(
          index: 5,
          enabled: !reduce,
          child: Row(
            children: [
              for (int i = 0; i < _accents.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: _AccentSwatchCard(
                    accentKey: _accents[i].key,
                    label: _accents[i].label,
                    selected: themeProvider.accentKey == _accents[i].key,
                    position: i,
                    total: _accents.length,
                    onTap: () => themeProvider.setAccentKey(_accents[i].key),
                  ),
                ),
              ],
            ],
          ),
        ),
        ProfileRise(
          index: 6,
          enabled: !reduce,
          child: const ProfileSectionTitle('Texto y pantalla'),
        ),
        ProfileRise(
          index: 7,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              _TextScaleRow(
                step: themeProvider.textScaleStep,
                label: _scaleLabel(themeProvider.textScaleStep),
                onChanged: (step) => themeProvider.setTextScaleStep(step),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.animation_rounded,
                ),
                title: 'Reducir animaciones',
                subtitle: 'Transiciones más directas y sin desplazamiento',
                trailing: ProfileSwitch(
                  value: themeProvider.reduceAnimations,
                  onChanged: (v) => themeProvider.setReduceAnimations(v),
                ),
                onTap: () => themeProvider.setReduceAnimations(
                  !themeProvider.reduceAnimations,
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.screen_lock_portrait_rounded,
                ),
                title: 'Pantalla siempre activa',
                subtitle: 'Evitar bloqueo durante la reproducción',
                trailing: ProfileSwitch(
                  value: wakelock.keepScreenOn,
                  onChanged: (v) => wakelock.setKeepScreenOn(v),
                ),
                onTap: () => wakelock.setKeepScreenOn(!wakelock.keepScreenOn),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _ThemePreset { dark, oled, light }

class _ThemePreviewCard extends StatelessWidget {
  final String label;
  final _ThemePreset preset;
  final bool selected;
  final String accentKey;
  final int position;
  final int total;
  final VoidCallback onTap;

  const _ThemePreviewCard({
    required this.label,
    required this.preset,
    required this.selected,
    required this.accentKey,
    required this.position,
    required this.total,
    required this.onTap,
  });

  BorderRadius _radius() {
    final left = position == 0 ? 31.0 : 8.0;
    final right = position == total - 1 ? 31.0 : 8.0;
    return BorderRadius.horizontal(
      left: Radius.circular(left),
      right: Radius.circular(right),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewTheme = switch (preset) {
      _ThemePreset.dark => AppTheme.buildDarkTheme(
        oledBlack: false,
        accentKey: accentKey,
      ),
      _ThemePreset.oled => AppTheme.buildDarkTheme(
        oledBlack: true,
        accentKey: accentKey,
      ),
      _ThemePreset.light => AppTheme.buildLightTheme(accentKey: accentKey),
    };

    final radius = _radius();
    final activeBorder = AppTheme.accent(context);

    return ProfilePressScale(
      pressedScale: 0.96,
      onTap: onTap,
      child: Theme(
        data: previewTheme,
        child: Builder(
          builder: (pCtx) {
            final bg = AppTheme.surface1(pCtx);
            final hero = AppTheme.surface4(pCtx);
            final bar = AppTheme.surface3(pCtx);
            final dot = AppTheme.accent(pCtx);
            final ink = AppTheme.textPrimary(pCtx);

            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: kProfileRiseCurve,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: radius,
                border: Border.all(
                  color: selected ? activeBorder : AppTheme.border(context),
                  width: selected ? 2.2 : 1.0,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 54,
                      width: double.infinity,
                      color: hero,
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dot,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Container(
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: bar,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            height: 12,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: bar,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AccentSwatchCard extends StatelessWidget {
  final String accentKey;
  final String label;
  final bool selected;
  final int position;
  final int total;
  final VoidCallback onTap;

  const _AccentSwatchCard({
    required this.accentKey,
    required this.label,
    required this.selected,
    required this.position,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final swatchColor = AppTheme.resolveAccent(
      isDark: isDark,
      accentKey: accentKey,
    );
    final left = position == 0 ? 31.0 : 8.0;
    final right = position == total - 1 ? 31.0 : 8.0;

    return ProfilePressScale(
      pressedScale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: kProfileRiseCurve,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.surface3(context),
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(left),
            right: Radius.circular(right),
          ),
          border: Border.all(
            color: selected
                ? AppTheme.textPrimary(context)
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: swatchColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.border(context),
                  width: 1,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppTheme.resolveOnAccent(
                        isDark: isDark,
                        accentKey: accentKey,
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextScaleRow extends StatelessWidget {
  final int step;
  final String label;
  final ValueChanged<int> onChanged;

  const _TextScaleRow({
    required this.step,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final radius = profileGroupItemRadius(ProfileRowPosition.first);
    final accent = AppTheme.accent(context);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: radius,
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ProfileSettingIconBox(icon: Icons.text_fields_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Tamaño de texto',
                  style: AppFont.primary(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surface1(context),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: AppFont.primary(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  'A',
                  style: AppFont.primary(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accent,
                    inactiveTrackColor: AppTheme.surface1(context),
                    thumbColor: accent,
                    overlayColor: AppTheme.accentDim(context),
                    trackHeight: 5,
                  ),
                  child: Slider(
                    value: step.toDouble().clamp(1, 5),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    onChanged: (val) => onChanged(val.round()),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  'A',
                  style: AppFont.primary(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
