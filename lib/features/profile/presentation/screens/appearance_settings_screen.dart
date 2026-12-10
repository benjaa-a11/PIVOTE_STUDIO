import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/wakelock_service.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final themeProvider = context.watch<ThemeProvider>();
    final wakelockService = context.watch<WakelockService>();
    final scalePct = (themeProvider.textScaleFactor * 100).round();

    final isLight = themeProvider.themeMode == ThemeMode.light;
    final isOled =
        themeProvider.themeMode == ThemeMode.dark && themeProvider.oledBlack;
    final isDark =
        themeProvider.themeMode == ThemeMode.dark && !themeProvider.oledBlack;

    return PvPage(
      title: 'Tema y apariencia',
      children: [
        // .tcs (3 tarjetas de vista previa exacta del HTML, SIN color de acento)
        Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: Row(
            children: [
              Expanded(
                child: _ThemeCard(
                  label: 'Oscuro',
                  bg: const Color(0xFF11141C),
                  bar: const Color(0xFF1F2433),
                  ink: const Color(0xFFFFFFFF),
                  selected: isDark,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    themeProvider.applyThemePreset(
                      mode: ThemeMode.dark,
                      oledBlack: false,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ThemeCard(
                  label: 'Negro total',
                  bg: const Color(0xFF000000),
                  bar: const Color(0xFF161616),
                  ink: const Color(0xFFFFFFFF),
                  selected: isOled,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    themeProvider.applyThemePreset(
                      mode: ThemeMode.dark,
                      oledBlack: true,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ThemeCard(
                  label: 'Claro',
                  bg: const Color(0xFFFFFFFF),
                  bar: const Color(0xFFE9EBF1),
                  ink: const Color(0xFF0A0C10),
                  selected: isLight,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    themeProvider.applyThemePreset(
                      mode: ThemeMode.light,
                      oledBlack: false,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        PvGroup(
          title: 'Movimiento',
          items: [
            PvItem(
              icon: Icons.dark_mode_outlined,
              title: 'Reducir animaciones',
              subtitle: 'Transiciones más simples',
              switchValue: themeProvider.reduceAnimations,
              onSwitch: (v) {
                HapticFeedback.selectionClick();
                themeProvider.setReduceAnimations(v);
              },
            ),
          ],
        ),
        const PvSectionTitle('Lectura y pantalla'),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: PvCard(
            borderRadius: pvRadiusFor(0, 2),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tamaño de texto',
                      style: pvFont(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      '$scalePct%',
                      style: pvFont(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: p.ink3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      'A',
                      style: pvFont(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.ink3,
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: p.acc,
                          inactiveTrackColor: p.bg1,
                          thumbColor: p.acc,
                          overlayColor: p.acc.withValues(alpha: 0.14),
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
                      style: pvFont(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        PvGroup(
          bottom: 0,
          items: [
            PvItem(
              icon: Icons.screen_lock_portrait_outlined,
              title: 'Pantalla siempre activa',
              subtitle: 'Evita que la pantalla se apague en la app',
              switchValue: wakelockService.keepScreenOn,
              onSwitch: (v) {
                HapticFeedback.selectionClick();
                wakelockService.setKeepScreenOn(v);
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.label,
    required this.bg,
    required this.bar,
    required this.ink,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color bar;
  final Color ink;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);

    return PvPress(
      scale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: calm ? Duration.zero : const Duration(milliseconds: 200),
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: selected ? p.acc : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: 0.6,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pvFont(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
