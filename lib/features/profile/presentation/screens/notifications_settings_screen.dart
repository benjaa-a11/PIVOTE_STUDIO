import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/services/user_preferences_sync_service.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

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
    unawaited(
      UserPreferencesSyncService.saveNotificationSettings(
        newVideos: key == 'notif_new_videos' ? value : null,
        liveNow: key == 'notif_live_now' ? value : null,
        continueWatching: key == 'notif_continue_watching' ? value : null,
        newsReleases: key == 'notif_news_releases' ? value : null,
      ),
    );
    if (key == 'notif_live_now') {
      unawaited(
        context.read<SoccerPreferencesProvider>().syncAlerts(force: true),
      );
    }
  }

  Future<void> _pickQuietHours() async {
    final options = [
      '23:00 – 07:00',
      '22:00 – 07:00',
      '00:00 – 08:00',
      'Desactivado',
    ];

    final chosen = await showV5ProfileSheet<String>(
      context: context,
      title: 'Horario silencioso',
      subtitle: 'Silenciá alertas automáticamente durante tu descanso',
      v5Icon: V5IconKind.bellOff,
      builder: (ctx) {
        final pal = ProfilePalette.of(ctx);
        return ProfileGroupCard(
          children: [
            for (final opt in options)
              ProfileGroupRow(
                title: opt,
                trailing: _quietHours == opt
                    ? Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: pal.accentSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: pal.accent.withValues(alpha: 0.40),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: V5VectorIcon(
                          kind: V5IconKind.check,
                          size: 13,
                          strokeWidth: 2.2,
                          color: pal.accent,
                        ),
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, opt),
              ),
          ],
        );
      },
    );

    if (chosen != null && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('notif_quiet_hours', chosen);
      unawaited(
        UserPreferencesSyncService.saveNotificationSettings(quietHours: chosen),
      );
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

    return ProfileSubsectionScaffold(
      title: 'Notificaciones',
      subtitle: 'Control de avisos deportivos y descanso',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Canales y eventos', first: true),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    title: 'Alertas de mis equipos y país',
                    subtitle: teamAlertsSubtitle,
                    valueText: soccerPrefsProvider.alertsActive
                        ? 'Activas'
                        : 'Configurar',
                    showChevron: true,
                    onTap: () => Navigator.push(
                      context,
                      AppAnimations.createRoute(
                        const SoccerPreferencesScreen(),
                      ),
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Nuevos contenidos',
                    subtitle: 'De los canales que seguís',
                    onTap: () => _updatePref('notif_new_videos', !_newVideos),
                    trailing: ProfileSwitch(
                      value: _newVideos,
                      onChanged: (v) => _updatePref('notif_new_videos', v),
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'En vivo ahora',
                    subtitle: 'Cuando inicia un partido o transmisión',
                    onTap: () => _updatePref('notif_live_now', !_liveNow),
                    trailing: ProfileSwitch(
                      value: _liveNow,
                      onChanged: (v) => _updatePref('notif_live_now', v),
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Seguir viendo',
                    subtitle: 'Recordatorio de lo que dejaste a medias',
                    onTap: () => _updatePref(
                      'notif_continue_watching',
                      !_continueWatching,
                    ),
                    trailing: ProfileSwitch(
                      value: _continueWatching,
                      onChanged: (v) =>
                          _updatePref('notif_continue_watching', v),
                    ),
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
              const ProfileSectionTitle('Pivote'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    title: 'Novedades y mejoras',
                    onTap: () =>
                        _updatePref('notif_news_releases', !_newsAndReleases),
                    trailing: ProfileSwitch(
                      value: _newsAndReleases,
                      onChanged: (v) => _updatePref('notif_news_releases', v),
                    ),
                  ),
                  const ProfileGroupRow(
                    title: 'Avisos de seguridad',
                    subtitle: 'Siempre activos por tu protección',
                    trailing: ProfileSwitch(
                      value: true,
                      enabled: false,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('No molestar'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.bellOff,
                    ),
                    title: 'Horario silencioso',
                    subtitle: 'Pausa automática de avisos',
                    valueText: _quietHours,
                    showChevron: true,
                    onTap: _pickQuietHours,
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
