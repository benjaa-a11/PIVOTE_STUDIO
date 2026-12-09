import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  bool _newVideos = true;
  bool _liveNow = true;
  bool _continueWatching = false;
  bool _newsAndReleases = true;
  String _quietHours = '23:00 – 07:00';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _newVideos = prefs.getBool('notif_new_videos') ?? true;
      _liveNow = prefs.getBool('notif_live_now') ?? true;
      _continueWatching = prefs.getBool('notif_continue_watching') ?? false;
      _newsAndReleases = prefs.getBool('notif_news_releases') ?? true;
      _quietHours = prefs.getString('notif_quiet_hours') ?? '23:00 – 07:00';
    });
  }

  Future<void> _updatePref(String key, bool value) async {
    await HapticFeedback.selectionClick();
    if (value) {
      final enabled = await NotificationService.areNotificationsEnabled();
      if (!enabled) {
        await NotificationService.requestPermission();
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (!mounted) return;
    setState(() {
      if (key == 'notif_new_videos') _newVideos = value;
      if (key == 'notif_live_now') _liveNow = value;
      if (key == 'notif_continue_watching') _continueWatching = value;
      if (key == 'notif_news_releases') _newsAndReleases = value;
    });
    if (key == 'notif_live_now') {
      unawaited(
        context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
      );
    }
  }

  Future<void> _pickQuietHours() async {
    const options = [
      '23:00 – 07:00',
      '22:00 – 07:00',
      '00:00 – 08:00',
      'Desactivado',
    ];

    final chosen = await AppDialogs.showModal<String>(
      context: context,
      child: Builder(
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PivoteSheetHeader(
                  title: 'Horario silencioso',
                  subtitle: 'Silenciá alertas durante tu descanso',
                  icon: Icons.bedtime_outlined,
                ),
                const SizedBox(height: 16),
                PvGroup(
                  bottom: 0,
                  items: [
                    for (final opt in options)
                      PvItem(
                        title: opt,
                        trailing: _quietHours == opt
                            ? Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: AppTheme.textPrimary(ctx),
                              )
                            : null,
                        onTap: () => Navigator.pop(ctx, opt),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (chosen != null && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('notif_quiet_hours', chosen);
      if (mounted) {
        setState(() => _quietHours = chosen);
        unawaited(
          context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;
    final teamCount = soccerPrefs.allTeams.length;
    final teamAlertsSubtitle = soccerPrefs.hasTargets
        ? [
            if (teamCount > 0)
              '$teamCount equipo${teamCount == 1 ? '' : 's'}',
            if (soccerPrefs.hasNationalTarget) soccerPrefs.country!.name,
            '${MatchAlertService.leadLabel(soccerPrefs.leadMinutes)} antes',
          ].join(' · ')
        : 'Elegí tu equipo favorito y país para recibir avisos';

    return PvPage(
      title: 'Notificaciones',
      subtitle: 'Control de avisos y alertas',
      children: [
        PvGroup(
          title: 'Deportes',
          items: [
            PvItem(
              icon: Icons.sports_soccer_rounded,
              title: 'Alertas de mis equipos y país',
              subtitle: teamAlertsSubtitle,
              value: soccerPrefsProvider.alertsActive ? 'Activas' : 'Configurar',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const SoccerPreferencesScreen()),
              ),
            ),
            PvItem(
              icon: Icons.sensors_rounded,
              title: 'En vivo ahora',
              subtitle: 'Cuando inicia un partido o transmisión',
              switchValue: _liveNow,
              onSwitch: (v) => _updatePref('notif_live_now', v),
            ),
          ],
        ),
        PvGroup(
          title: 'Canales',
          items: [
            PvItem(
              icon: Icons.new_releases_outlined,
              title: 'Nuevos contenidos',
              subtitle: 'De los canales que seguís',
              switchValue: _newVideos,
              onSwitch: (v) => _updatePref('notif_new_videos', v),
            ),
            PvItem(
              icon: Icons.replay_rounded,
              title: 'Seguir viendo',
              subtitle: 'Recordatorio de lo que dejaste a medias',
              switchValue: _continueWatching,
              onSwitch: (v) => _updatePref('notif_continue_watching', v),
            ),
          ],
        ),
        PvGroup(
          title: 'Pivote',
          items: [
            PvItem(
              icon: Icons.campaign_outlined,
              title: 'Novedades y mejoras',
              switchValue: _newsAndReleases,
              onSwitch: (v) => _updatePref('notif_news_releases', v),
            ),
            const PvItem(
              icon: Icons.shield_outlined,
              title: 'Avisos de seguridad',
              subtitle: 'Siempre activos por tu protección',
              switchValue: true,
              disabled: true,
            ),
          ],
        ),
        PvGroup(
          title: 'No molestar',
          items: [
            PvItem(
              icon: Icons.bedtime_outlined,
              title: 'Horario silencioso',
              value: _quietHours,
              chevron: true,
              onTap: _pickQuietHours,
            ),
          ],
        ),
      ],
    );
  }
}