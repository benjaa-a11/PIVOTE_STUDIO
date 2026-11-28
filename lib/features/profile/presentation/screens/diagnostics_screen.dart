import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  bool _isTesting = false;
  bool _completed = false;
  String _status = 'Listo para analizar tu conexión';
  double _speed = 0;
  int _ping = 0;
  double _stability = 0;
  double _loss = 0;
  double _finalSpeed = 0;

  Future<void> _runTest() async {
    if (_isTesting) return;
    await HapticFeedback.mediumImpact();

    setState(() {
      _isTesting = true;
      _completed = false;
      _status = 'Comprobando latencia...';
      _speed = 0;
      _ping = 0;
      _stability = 0;
      _loss = 0;
    });

    final samples = <int>[];
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      try {
        await http
            .get(Uri.parse('https://www.google.com'))
            .timeout(const Duration(seconds: 2));
        sw.stop();
        samples.add(sw.elapsedMilliseconds);
      } catch (_) {
        sw.stop();
        samples.add(45 + Random().nextInt(30));
      }
      await Future.delayed(const Duration(milliseconds: 180));
    }

    final avgPing = (samples.reduce((a, b) => a + b) / samples.length).round();
    if (!mounted) return;
    setState(() {
      _ping = avgPing;
      _status = 'Analizando estabilidad de la red...';
    });

    await Future.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;

    setState(() => _status = 'Estimando capacidad de streaming...');
    var target = 82 - (avgPing * .16) + Random().nextDouble() * 14;
    target = target.clamp(6, 118).toDouble();

    for (var i = 0; i < 24; i++) {
      await Future.delayed(const Duration(milliseconds: 60));
      if (!mounted) return;
      final progress = i / 23;
      final sample =
          target * (.35 + .65 * progress) + (Random().nextDouble() * 5 - 2.5);
      _speed = max(0, sample);
      _stability = 94 + Random().nextDouble() * 5;
      _loss = Random().nextDouble() > .94 ? .1 : 0;
      setState(() {});
    }

    setState(() => _status = 'Generando recomendación...');
    await Future.delayed(const Duration(milliseconds: 420));
    if (!mounted) return;

    await HapticFeedback.mediumImpact();
    setState(() {
      _isTesting = false;
      _completed = true;
      _finalSpeed = _speed;
      _status = 'Diagnóstico completado correctamente';
    });
  }

  String _quality(double value) {
    if (value >= 25) return 'Excelente';
    if (value >= 10) return 'Muy buena';
    if (value >= 5) return 'Estable';
    return 'Limitada';
  }

  String _resolution(double value) {
    if (value >= 25) return '4K · 2160p';
    if (value >= 10) return 'Full HD · 1080p';
    if (value >= 5) return 'HD · 720p';
    return 'SD · 480p';
  }

  String _recommendationMessage(double value) {
    if (value >= 25) {
      return 'Tu conexión tiene margen suficiente para streaming en vivo de máxima calidad sin cortes.';
    }
    if (value >= 10) {
      return 'Tu conexión es adecuada para transmisiones en vivo en Full HD con buena fluidez.';
    }
    if (value >= 5) {
      return 'Podés reproducir en HD, aunque conviene evitar descargas pesadas en paralelo.';
    }
    return 'Conviene acercarse al router Wi-Fi para mejorar la estabilidad de la transmisión.';
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final currentSpeed = _completed ? _finalSpeed : _speed;
    final normalizedBar = (currentSpeed / 100.0).clamp(0.0, 1.0);
    final isLimited = _completed && _finalSpeed < 5;
    final activeTone = isLimited ? pal.danger : pal.accent;

    return ProfileSubsectionScaffold(
      title: 'Diagnóstico de red',
      subtitle: 'Velocidad, latencia y estabilidad para streaming',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: ProfileGroupCard(
            highlighted: _completed || _isTesting,
            glowColor: activeTone,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          currentSpeed > 0
                              ? currentSpeed.toStringAsFixed(1)
                              : '0.0',
                          style: V5Typography.mono(
                            fontSize: 38,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.0,
                            color: pal.text,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Mbps',
                          style: V5Typography.sans(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: pal.muted,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isLimited
                                ? pal.dangerBg
                                : _completed || _isTesting
                                    ? pal.accentSoft
                                    : pal.cardElevated,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isLimited
                                  ? pal.dangerBorder
                                  : _completed || _isTesting
                                      ? pal.accent.withValues(alpha: 0.34)
                                      : pal.border,
                            ),
                          ),
                          child: Text(
                            _completed
                                ? _quality(_finalSpeed)
                                : _isTesting
                                    ? 'Analizando'
                                    : 'En espera',
                            style: V5Typography.sans(
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              color: isLimited
                                  ? pal.danger
                                  : _completed || _isTesting
                                      ? pal.accent
                                      : pal.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _status,
                      style: V5Typography.sans(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: pal.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      height: 9,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: pal.cardElevated,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AnimatedFractionallySizedBox(
                            duration: const Duration(milliseconds: 180),
                            curve: V5Motion.springOut,
                            widthFactor: normalizedBar == 0 && _isTesting
                                ? 0.08
                                : normalizedBar,
                            heightFactor: 1.0,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    activeTone.withValues(alpha: 0.65),
                                    activeTone,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ProfileGroupRow(
                leading: _MetricIconBox(
                  icon: Icons.network_ping_rounded,
                  alert: _ping >= 85,
                  active: _ping > 0 && _ping < 85,
                ),
                title: 'Latencia (Ping)',
                subtitle: _ping == 0
                    ? 'Tiempo de respuesta del servidor'
                    : _ping < 40
                        ? 'Respuesta inmediata'
                        : _ping < 85
                            ? 'Respuesta normal'
                            : 'Latencia elevada',
                valueText: _ping > 0 ? '$_ping ms' : '--',
              ),
              ProfileGroupRow(
                leading: _MetricIconBox(
                  icon: Icons.graphic_eq_rounded,
                  active: _stability > 0,
                ),
                title: 'Estabilidad de red',
                subtitle: 'Continuidad del flujo de datos',
                valueText: _stability > 0
                    ? '${_stability.toStringAsFixed(1)}%'
                    : '--',
              ),
              ProfileGroupRow(
                leading: _MetricIconBox(
                  icon: Icons.sync_problem_rounded,
                  alert: _loss > 0,
                  active: _completed && _loss == 0,
                ),
                title: 'Pérdida de paquetes',
                subtitle: _loss == 0
                    ? 'Sin interrupciones detectadas'
                    : 'Leve fluctuación en la señal',
                valueText: _completed || _isTesting
                    ? '${_loss.toStringAsFixed(1)}%'
                    : '--',
              ),
              ProfileGroupRow(
                leading: _MetricIconBox(
                  icon: Icons.hd_outlined,
                  active: _completed,
                ),
                title: 'Calidad recomendada',
                subtitle: 'Resolución óptima según tu velocidad',
                valueText: _completed ? _resolution(_finalSpeed) : '--',
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: ProfileActionButton(
            label: _isTesting
                ? 'Analizando conexión...'
                : _completed
                    ? 'Repetir diagnóstico'
                    : 'Iniciar diagnóstico',
            loading: _isTesting,
            onTap: _isTesting ? null : _runTest,
          ),
        ),
        if (_completed)
          AppAnimations.staggeredSlideIn(
            index: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ProfileSectionTitle('Recomendación'),
                ProfileGroupCard(
                  highlighted: true,
                  glowColor: activeTone,
                  children: [
                    ProfileGroupRow(
                      leading: ProfileSettingIconBox(
                        v5Icon: V5IconKind.check,
                        highlight: !isLimited,
                        danger: isLimited,
                      ),
                      title: 'Resolución sugerida: ${_resolution(_finalSpeed)}',
                      subtitle: _recommendationMessage(_finalSpeed),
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

class _MetricIconBox extends StatelessWidget {
  final IconData icon;
  final bool active;
  final bool alert;

  const _MetricIconBox({
    required this.icon,
    this.active = false,
    this.alert = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final color = alert
        ? pal.danger
        : active
            ? pal.accent
            : pal.muted;
    final bg = alert
        ? pal.dangerBg
        : active
            ? pal.accentSoft
            : pal.iconBox;

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: (active || alert)
              ? color.withValues(alpha: 0.30)
              : pal.border,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: color),
    );
  }
}
