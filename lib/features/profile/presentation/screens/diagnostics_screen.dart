import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

enum _DiagPhase { idle, ping, download, done, error }

class _DiagnosticsScreenState extends State<DiagnosticsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _gaugeCtrl;
  late Animation<double> _gaugeAnim;

  _DiagPhase _phase = _DiagPhase.idle;
  int? _pingMs;
  double? _mbps;
  int? _stabilityPct;
  String _connectionType = 'Listo para verificar';
  String _serverStatus = 'En espera';

  @override
  void initState() {
    super.initState();
    _gaugeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _gaugeAnim = const AlwaysStoppedAnimation<double>(0.0);
    _detectInterface();
  }

  @override
  void dispose() {
    _gaugeCtrl.dispose();
    super.dispose();
  }

  Future<void> _detectInterface() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.any,
      );
      if (!mounted) return;
      final names = interfaces.map((i) => i.name.toLowerCase()).toList();
      final isWifi = names.any(
        (n) => n.contains('wlan') || n.contains('wifi') || n.contains('en0'),
      );
      final isCellular = names.any(
        (n) => n.contains('rmnet') || n.contains('ccmni') || n.contains('pdp'),
      );
      setState(() {
        if (isWifi) {
          _connectionType = 'Wi-Fi';
        } else if (isCellular) {
          _connectionType = 'Datos móviles';
        } else if (names.isNotEmpty) {
          _connectionType = 'Red activa';
        } else {
          _connectionType = 'Sin interfaz activa';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _connectionType = 'Red activa');
      }
    }
  }

  void _animateGaugeTo(double targetFraction, {int durationMs = 700}) {
    final current = _gaugeAnim.value;
    _gaugeCtrl.duration = Duration(milliseconds: durationMs);
    _gaugeAnim = Tween<double>(
      begin: current,
      end: targetFraction.clamp(0.0, 1.0),
    ).animate(
      CurvedAnimation(parent: _gaugeCtrl, curve: kProfileRiseCurve),
    );
    _gaugeCtrl.forward(from: 0);
  }

  double _mbpsToGaugeFraction(double mbps) {
    if (mbps <= 0) return 0;
    // Escala logarítmica suave: 5 Mbps ~ 0.35, 25 Mbps ~ 0.65, 100+ Mbps ~ 1.0
    final normalized = math.log(1 + mbps) / math.log(1 + 120);
    return normalized.clamp(0.06, 1.0);
  }

  Future<void> _runDiagnostics() async {
    if (_phase == _DiagPhase.ping || _phase == _DiagPhase.download) return;

    setState(() {
      _phase = _DiagPhase.ping;
      _pingMs = null;
      _mbps = null;
      _stabilityPct = null;
      _serverStatus = 'Consultando nodos...';
    });
    _animateGaugeTo(0.18, durationMs: 450);

    await _detectInterface();

    final client = http.Client();
    try {
      // 1. Medir latencia y jitter (3 muestras HTTP ligeras)
      final pingSamples = <int>[];
      final pingUri = Uri.parse('https://www.gstatic.com/generate_204');
      for (int i = 0; i < 3; i++) {
        final sw = Stopwatch()..start();
        final res = await client
            .head(pingUri)
            .timeout(const Duration(seconds: 6));
        sw.stop();
        if (res.statusCode < 500) {
          pingSamples.add(sw.elapsedMilliseconds);
        }
      }

      if (pingSamples.isEmpty) {
        throw const SocketException('Sin respuesta del servidor de latencia');
      }

      pingSamples.sort();
      final medianPing = pingSamples[pingSamples.length ~/ 2];
      final jitter = pingSamples.last - pingSamples.first;
      final stability = (100 - (jitter * 0.45)).round().clamp(55, 100);

      if (!mounted) return;
      setState(() {
        _pingMs = medianPing;
        _stabilityPct = stability;
        _phase = _DiagPhase.download;
        _serverStatus = medianPing < 140 ? 'Operativos' : 'Latencia moderada';
      });
      _animateGaugeTo(0.38, durationMs: 500);

      // 2. Medir ancho de banda real de descarga (~2 MB)
      final downloadUri = Uri.parse(
        'https://speed.cloudflare.com/__down?bytes=2000000',
      );
      final sw = Stopwatch()..start();
      int totalBytes = 0;

      final req = http.Request('GET', downloadUri);
      final streamed = await client.send(req).timeout(
        const Duration(seconds: 10),
      );
      await for (final chunk in streamed.stream.timeout(
        const Duration(seconds: 8),
      )) {
        totalBytes += chunk.length;
        final elapsedSec = math.max(sw.elapsedMilliseconds / 1000.0, 0.08);
        final instantMbps = (totalBytes * 8) / (elapsedSec * 1000000.0);
        if (mounted && totalBytes > 120000) {
          setState(() => _mbps = instantMbps);
          _animateGaugeTo(_mbpsToGaugeFraction(instantMbps), durationMs: 260);
        }
      }
      sw.stop();

      if (totalBytes == 0) {
        throw const SocketException('Descarga vacía');
      }

      final finalSec = math.max(sw.elapsedMilliseconds / 1000.0, 0.05);
      final measuredMbps = (totalBytes * 8) / (finalSec * 1000000.0);

      if (!mounted) return;
      setState(() {
        _mbps = measuredMbps;
        _phase = _DiagPhase.done;
      });
      _animateGaugeTo(_mbpsToGaugeFraction(measuredMbps), durationMs: 650);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _DiagPhase.error;
        _serverStatus = 'Sin conexión';
      });
      _animateGaugeTo(0.0, durationMs: 450);
      showProfileToast(
        context,
        'No pudimos completar la medición. Verifica tu conexión.',
      );
    } finally {
      client.close();
    }
  }

  String _recommendedQuality() {
    final speed = _mbps;
    if (speed == null) return 'Pendiente';
    if (speed >= 25) return '4K Ultra HD';
    if (speed >= 10) return 'Full HD 1080p';
    if (speed >= 4) return 'HD 720p';
    return 'Estándar 480p';
  }

  String _phaseDescription() {
    switch (_phase) {
      case _DiagPhase.idle:
        return 'Pulsa iniciar para analizar tu velocidad real de streaming.';
      case _DiagPhase.ping:
        return 'Comprobando tiempo de respuesta con los servidores...';
      case _DiagPhase.download:
        return 'Midiendo tasa de descarga sostenida...';
      case _DiagPhase.done:
        final speed = _mbps ?? 0;
        if (speed >= 25) {
          return 'Tu conexión soporta transmisiones en 4K sin cortes.';
        }
        if (speed >= 10) {
          return 'Conexión estable para canales en Full HD y radio continua.';
        }
        if (speed >= 4) {
          return 'Apta para reproducción en HD con búfer moderado.';
        }
        return 'Velocidad limitada: recomendamos bajar la calidad de vídeo.';
      case _DiagPhase.error:
        return 'Error al contactar con los servidores de prueba.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final running =
        _phase == _DiagPhase.ping || _phase == _DiagPhase.download;

    final speedText = _mbps == null
        ? '--'
        : (_mbps! >= 100 ? _mbps!.round().toString() : _mbps!.toStringAsFixed(1));
    final pingText = _pingMs == null ? '--' : '$_pingMs ms';
    final downText = _mbps == null ? '--' : '$speedText Mb';
    final stabText = _stabilityPct == null ? '--' : '$_stabilityPct%';

    return ProfileSubsectionScaffold(
      title: 'Diagnóstico de red',
      subtitle: 'Comprueba la estabilidad de tu conexión para ver eventos en vivo.',
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
            decoration: BoxDecoration(
              color: AppTheme.surface2(context),
              borderRadius: BorderRadius.circular(34),
            ),
            child: Column(
              children: [
                AnimatedBuilder(
                  animation: _gaugeAnim,
                  builder: (context, _) {
                    return SizedBox(
                      width: 220,
                      height: 124,
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _ArcGaugePainter(
                                progress: _gaugeAnim.value,
                                trackColor: AppTheme.surface4(context),
                                activeColor: AppTheme.accent(context),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  speedText,
                                  style: AppFont.primary(
                                    fontSize: 44,
                                    fontWeight: FontWeight.w700,
                                    height: 1.0,
                                    letterSpacing: -1.4,
                                    color: AppTheme.textPrimary(context),
                                  ).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Mbps',
                                  style: AppFont.primary(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textTertiary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  _phaseDescription(),
                  textAlign: TextAlign.center,
                  style: AppFont.primary(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textSecondary(context),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: Row(
            children: [
              Expanded(
                child: _MetricTile(
                  value: pingText,
                  label: 'Ping',
                  position: 0,
                  total: 3,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _MetricTile(
                  value: downText,
                  label: 'Bajada',
                  position: 1,
                  total: 3,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _MetricTile(
                  value: stabText,
                  label: 'Estabilidad',
                  position: 2,
                  total: 3,
                ),
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: const ProfileSectionTitle('Detalles técnicos'),
        ),
        ProfileRise(
          index: 4,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(icon: Icons.wifi_rounded),
                title: 'Conexión',
                valueText: _connectionType,
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(icon: Icons.dns_rounded),
                title: 'Servidores de Pivote',
                valueText: _serverStatus,
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.high_quality_rounded,
                ),
                title: 'Calidad recomendada',
                valueText: _recommendedQuality(),
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 5,
          enabled: !reduce,
          child: ProfileActionButton(
            label: running
                ? 'Midiendo...'
                : (_phase == _DiagPhase.done
                    ? 'Repetir prueba'
                    : 'Iniciar prueba'),
            loading: running,
            onTap: running ? null : _runDiagnostics,
          ),
        ),
        ProfileRise(
          index: 6,
          enabled: !reduce,
          child: const ProfileSectionTitle('Relacionado'),
        ),
        ProfileRise(
          index: 7,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.storage_rounded,
                ),
                title: 'Almacenamiento y descargas',
                subtitle: 'Gestionar caché local y límite Wi-Fi',
                showChevron: true,
                onTap: () {
                  Navigator.of(context).push(
                    profileRoute(
                      const StorageManagerScreen(),
                      reduce: reduce,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ArcGaugePainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color activeColor;

  const _ArcGaugePainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      (size.height - stroke) * 2,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, math.pi, math.pi, false, trackPaint);
    if (progress > 0.005) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * progress.clamp(0.0, 1.0),
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor;
}

class _MetricTile extends StatelessWidget {
  final String value;
  final String label;
  final int position;
  final int total;

  const _MetricTile({
    required this.value,
    required this.label,
    required this.position,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final left = position == 0 ? 31.0 : 8.0;
    final right = position == total - 1 ? 31.0 : 8.0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.horizontal(
          left: Radius.circular(left),
          right: Radius.circular(right),
        ),
      ),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary(context),
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }
}
