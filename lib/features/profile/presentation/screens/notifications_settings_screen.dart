import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  bool _allowAll = true;
  bool _matchStart = true;
  bool _acctAlerts = true;
  bool _news = false;
  bool _quietOn = false;
  TimeOfDay _quietFrom = const TimeOfDay(hour: 23, minute: 0);
  TimeOfDay _quietTo = const TimeOfDay(hour: 8, minute: 0);

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final results = await Future.wait<dynamic>([
      SharedPreferences.getInstance(),
      NotificationService.areNotificationsEnabled(),
    ]);
    if (!mounted) return;
    final prefs = results[0] as SharedPreferences;
    final osEnabled = results[1] as bool;

    setState(() {
      _allowAll = prefs.getBool('notif_all_enabled') ?? osEnabled;
      _matchStart = prefs.getBool('notif_live_now') ?? true;
      _acctAlerts = prefs.getBool('notif_acct_security') ?? true;
      _news = prefs.getBool('notif_news_releases') ?? false;
      _quietOn = prefs.getBool('notif_quiet_on') ?? false;
      _quietFrom = _parseTime(
        prefs.getString('notif_quiet_from'),
        const TimeOfDay(hour: 23, minute: 0),
      );
      _quietTo = _parseTime(
        prefs.getString('notif_quiet_to'),
        const TimeOfDay(hour: 8, minute: 0),
      );
    });
  }

  TimeOfDay _parseTime(String? raw, TimeOfDay fallback) {
    if (raw == null || !raw.contains(':')) return fallback;
    final parts = raw.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _toggleAllowAll(bool value) async {
    await HapticFeedback.selectionClick();
    if (value) {
      final enabled = await NotificationService.areNotificationsEnabled();
      if (!enabled) {
        await NotificationService.requestPermission();
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notif_all_enabled', value);
    if (!mounted) return;
    setState(() => _allowAll = value);
    unawaited(
      context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
    );
  }

  Future<void> _updatePref(String key, bool value) async {
    await HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (!mounted) return;
    setState(() {
      if (key == 'notif_live_now') _matchStart = value;
      if (key == 'notif_acct_security') _acctAlerts = value;
      if (key == 'notif_news_releases') _news = value;
      if (key == 'notif_quiet_on') _quietOn = value;
    });
    if (key == 'notif_live_now' || key == 'notif_quiet_on') {
      unawaited(
        context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
      );
    }
  }

  Future<void> _pickTime({required bool isFrom}) async {
    final p = PvPalette.of(context);
    final initial = isFrom ? _quietFrom : _quietTo;
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: isFrom ? 'Silenciar desde' : 'Silenciar hasta',
      cancelText: 'Cancelar',
      confirmText: 'Guardar',
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: Theme.of(ctx).colorScheme.copyWith(
                  primary: p.acc,
                  onPrimary: p.on,
                  surface: p.bg1,
                  onSurface: p.ink,
                ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final key = isFrom ? 'notif_quiet_from' : 'notif_quiet_to';
    await prefs.setString(key, _formatTime(picked));
    if (!mounted) return;
    setState(() {
      if (isFrom) {
        _quietFrom = picked;
      } else {
        _quietTo = picked;
      }
    });
    await prefs.setString(
      'notif_quiet_hours',
      _quietOn
          ? '${_formatTime(_quietFrom)} – ${_formatTime(_quietTo)}'
          : 'Desactivado',
    );
    if (mounted) {
      unawaited(
        context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final calm = pvReduceMotion(context);
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;
    final leadText = soccerPrefs.hasTargets
        ? '${MatchAlertService.leadLabel(soccerPrefs.leadMinutes)} antes'
        : 'Configurar equipos y país';

    return PvPage(
      title: 'Notificaciones',
      children: [
        PvGroup(
          bottom: 24,
          items: [
            PvItem(
              icon: Icons.notifications_none_rounded,
              title: 'Permitir notificaciones',
              switchValue: _allowAll,
              onSwitch: _toggleAllowAll,
            ),
          ],
        ),
        AnimatedOpacity(
          opacity: _allowAll ? 1.0 : 0.4,
          duration: calm ? Duration.zero : const Duration(milliseconds: 200),
          child: IgnorePointer(
            ignoring: !_allowAll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PvGroup(
                  title: 'Deportes',
                  items: [
                    PvItem(
                      icon: Icons.tv_rounded,
                      title: 'Inicio de partidos',
                      subtitle: 'De tus favoritos',
                      switchValue: _matchStart,
                      onSwitch: (v) => _updatePref('notif_live_now', v),
                    ),
                    PvItem(
                      icon: Icons.notifications_active_outlined,
                      title: 'Recordatorios',
                      subtitle: leadText,
                      value: soccerPrefsProvider.alertsActive
                          ? 'Activos'
                          : 'Configurar',
                      chevron: true,
                      onTap: () => Navigator.push(
                        context,
                        pvRoute(const SoccerPreferencesScreen(),
                            context: context),
                      ),
                    ),
                  ],
                ),
                PvGroup(
                  title: 'Cuenta',
                  items: [
                    PvItem(
                      icon: Icons.verified_user_outlined,
                      title: 'Avisos de seguridad',
                      subtitle: 'Ingresos y dispositivos nuevos',
                      switchValue: _acctAlerts,
                      onSwitch: (v) => _updatePref('notif_acct_security', v),
                    ),
                    PvItem(
                      icon: Icons.mail_outline_rounded,
                      title: 'Novedades y promociones',
                      switchValue: _news,
                      onSwitch: (v) => _updatePref('notif_news_releases', v),
                    ),
                  ],
                ),
                PvGroup(
                  title: 'Horario silencioso',
                  bottom: 6,
                  items: [
                    PvItem(
                      icon: Icons.dark_mode_outlined,
                      title: 'Silenciar de noche',
                      subtitle: 'Sin avisos en ese horario',
                      switchValue: _quietOn,
                      onSwitch: (v) => _updatePref('notif_quiet_on', v),
                    ),
                  ],
                ),
                AnimatedOpacity(
                  opacity: _quietOn ? 1.0 : 0.4,
                  duration:
                      calm ? Duration.zero : const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !_quietOn,
                    child: Row(
                      children: [
                        Expanded(
                          child: _TimePill(
                            label: 'Desde',
                            value: _formatTime(_quietFrom),
                            borderRadius: pvHorizontalRadiusFor(0, 2),
                            onTap: () => _pickTime(isFrom: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _TimePill(
                            label: 'Hasta',
                            value: _formatTime(_quietTo),
                            borderRadius: pvHorizontalRadiusFor(1, 2),
                            onTap: () => _pickTime(isFrom: false),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TimePill extends StatelessWidget {
  const _TimePill({
    required this.label,
    required this.value,
    required this.borderRadius,
    required this.onTap,
  });

  final String label;
  final String value;
  final BorderRadius borderRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPress(
      scale: 0.985,
      onTap: onTap,
      child: Container(
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: borderRadius,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: pvFont(
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                color: p.ink3,
              ),
            ),
            Text(
              value,
              style: pvFont(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
