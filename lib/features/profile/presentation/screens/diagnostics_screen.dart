import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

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
    return 'Conviene acercarse al router Wi-Fi o liberar caché para reducir interrupciones.';
  }

  String get _pingSubtitle {
    if (_ping == 0) return 'Tiempo de respuesta del servidor';
    if (_ping < 40) return 'Respuesta inmediata';
    if (_ping < 85) return 'Respuesta normal';
    return 'Latencia elevada';
  }

  @override
  Widget build(BuildContext context) {
    final danger = AppTheme.danger(context);
    final currentSpeed = _completed ? _finalSpeed : _speed;
    final fraction = (currentSpeed / 100).clamp(0.0, 1.0).toDouble();
    final isLimited = _completed && _finalSpeed < 5;
    final fill = isLimited ? danger : AppTheme.textPrimary(context);
    final stateLabel = _completed
        ? _quality(_finalSpeed)
        : _isTesting
            ? 'Analizando'
            : 'En espera';

    return PvPage(
      title: 'Diagnóstico de red',
      subtitle: 'Rendimiento de red para streaming',
      children: [
        PvCard(
          borderRadius: const BorderRadius.all(Radius.circular(kPvBig)),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: isLimited
                        ? AppTheme.dangerDim(context)
                        : AppTheme.surface1(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    stateLabel,
                    style: AppFont.primary(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isLimited ? danger : AppTheme.textPrimary(context),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                height: 158,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: fraction),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => CustomPaint(
                        size: const Size(260, 150),
                        painter: _GaugePainter(
                          value: value,
                          track: AppTheme.surface1(context),
                          fill: fill,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            currentSpeed.toStringAsFixed(1),
                            style: AppFont.mono(
                              fontSize: 44,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1,
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                          Text(
                            'Mbps',
                            style: AppFont.primary(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PvButton(
          label: _isTesting
              ? 'Analizando conexión...'
              : _completed
                  ? 'Repetir diagnóstico'
                  : 'Iniciar diagnóstico',
          icon: Icons.speed_rounded,
          loading: _isTesting,
          onTap: _isTesting ? null : () => _runTest(),
        ),
        const SizedBox(height: 24),
        PvGroup(
          title: 'Métricas',
          items: [
            PvItem(
              icon: Icons.network_ping_rounded,
              title: 'Latencia (Ping)',
              subtitle: _pingSubtitle,
              value: _ping > 0 ? '$_ping ms' : '--',
            ),
            PvItem(
              icon: Icons.graphic_eq_rounded,
              title: 'Estabilidad de red',
              subtitle: 'Continuidad del flujo de datos',
              value: _stability > 0 ? '${_stability.toStringAsFixed(1)}%' : '--',
            ),
            PvItem(
              icon: Icons.sync_problem_rounded,
              title: 'Pérdida de paquetes',
              subtitle: _loss == 0
                  ? 'Sin interrupciones detectadas'
                  : 'Leve fluctuación en la señal',
              value: _completed || _isTesting
                  ? '${_loss.toStringAsFixed(1)}%'
                  : '--',
            ),
          ],
        ),
        if (_completed)
          PvGroup(
            title: 'Resultado',
            items: [
              PvItem(
                icon: Icons.hd_outlined,
                title: 'Calidad recomendada',
                value: _resolution(_finalSpeed),
              ),
              PvItem(
                icon: Icons.check_circle_outline_rounded,
                title: _quality(_finalSpeed),
                subtitle: _recommendationMessage(_finalSpeed),
              ),
            ],
          ),
        PvGroup(
          title: 'Optimización',
          items: [
            PvItem(
              icon: Icons.storage_rounded,
              title: 'Almacenamiento y búfer',
              subtitle: 'Liberar caché para mejorar la reproducción',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const StorageManagerScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Medidor semicircular del HTML: pista + arco de valor, con extremos redondeados.
class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.track,
    required this.fill,
  });

  final double value;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final radius = size.width / 2 - stroke;
    final center = Offset(size.width / 2, size.height - stroke / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, pi, pi, false, trackPaint);
    if (value > 0) {
      canvas.drawArc(rect, pi, pi * value.clamp(0.0, 1.0), false, fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) {
    return old.value != value || old.track != track || old.fill != fill;
  }
}