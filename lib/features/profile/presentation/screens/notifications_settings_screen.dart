import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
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
    extends State<NotificationsSettingsScreen>
    with WidgetsBindingObserver {
  bool _masterEnabled = true;
  bool _systemAllowed = true;
  bool _newVideos = true;
  bool _liveNow = true;
  bool _continueWatching = false;
  bool _newsReleases = true;
  bool _quietHours = false;
  String _quietRange = '23:00 – 07:00';

  static const _quietRanges = <String>[
    '22:00 – 06:00',
    '22:00 – 07:00',
    '23:00 – 07:00',
    '00:00 – 08:00',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshSystemPermission();
    }
  }

  Future<void> _refreshSystemPermission() async {
    final allowed = await NotificationService.areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _systemAllowed = allowed);
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final allowed = await NotificationService.areNotificationsEnabled();
    if (!mounted) return;
    setState(() {
      _systemAllowed = allowed;
      _masterEnabled = (prefs.getBool('notif_master_enabled') ?? true) && allowed;
      _newVideos = prefs.getBool('notif_new_videos') ?? true;
      _liveNow = prefs.getBool('notif_live_now') ?? true;
      _continueWatching = prefs.getBool('notif_continue_watching') ?? false;
      _newsReleases = prefs.getBool('notif_news_releases') ?? true;
      _quietHours = prefs.getBool('notif_quiet_hours') ?? false;
      _quietRange = prefs.getString('notif_quiet_range') ?? '23:00 – 07:00';
    });
  }

  Future<void> _saveBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<void> _toggleMaster(bool value) async {
    if (value) {
      final granted = await NotificationService.requestPermission();
      if (!mounted) return;
      if (!granted) {
        setState(() {
          _systemAllowed = false;
          _masterEnabled = false;
        });
        await _saveBool('notif_master_enabled', false);
        if (!mounted) return;
        showProfileToast(
          context,
          'Activa los permisos en los ajustes del sistema.',
        );
        return;
      }
      setState(() {
        _systemAllowed = true;
        _masterEnabled = true;
      });
      await _saveBool('notif_master_enabled', true);
      if (mounted) {
        await context.read<SoccerPreferencesProvider>().syncAlerts(force: true);
      }
      return;
    }

    setState(() => _masterEnabled = false);
    await _saveBool('notif_master_enabled', false);
  }

  Future<void> _pickQuietRange() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface1(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      builder: (ctx) {
        final bottom = MediaQuery.paddingOf(ctx).bottom;
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 18, 24, bottom + 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.border(ctx),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Franja silenciosa',
                  style: AppFont.primary(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                ProfileGroupCard(
                  children: [
                    for (final range in _quietRanges)
                      ProfileGroupRow(
                        title: range,
                        trailing: _quietRange == range
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: AppTheme.accent(ctx),
                                size: 22,
                              )
                            : null,
                        onTap: () => Navigator.of(ctx).pop(range),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _quietRange = selected);
      await _saveString('notif_quiet_range', selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final soccerPrefs = context.watch<SoccerPreferencesProvider>();
    final alertsActive = soccerPrefs.alertsActive;

    return ProfileSubsectionScaffold(
      title: 'Notificaciones',
      subtitle: 'Elige qué alertas recibir y cuándo mantener silencio.',
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: ProfileSettingIconBox(
                  icon: _masterEnabled
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_rounded,
                  highlight: _masterEnabled,
                ),
                title: 'Permitir notificaciones',
                subtitle: _systemAllowed
                    ? (_masterEnabled
                        ? 'Alertas activas en este dispositivo'
                        : 'Todas las alertas silenciadas')
                    : 'Permiso bloqueado en ajustes del dispositivo',
                trailing: ProfileSwitch(
                  value: _masterEnabled,
                  onChanged: _toggleMaster,
                ),
                onTap: () => _toggleMaster(!_masterEnabled),
              ),
            ],
          ),
        ),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 240),
          curve: kProfileRiseCurve,
          opacity: _masterEnabled ? 1.0 : 0.42,
          child: IgnorePointer(
            ignoring: !_masterEnabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ProfileRise(
                  index: 2,
                  enabled: !reduce,
                  child: const ProfileSectionTitle('Deportes'),
                ),
                ProfileRise(
                  index: 3,
                  enabled: !reduce,
                  child: ProfileGroupCard(
                    children: [
                      ProfileGroupRow(
                        leading: ProfileSettingIconBox(
                          icon: Icons.sports_soccer_rounded,
                          highlight: alertsActive,
                        ),
                        title: 'Alertas de mis equipos',
                        subtitle: alertsActive
                            ? 'Partidos y marcadores activados'
                            : 'Configura ligas y clubes favoritos',
                        valueText: alertsActive ? 'Activas' : 'Pausadas',
                        showChevron: true,
                        onTap: () async {
                          final soccerProvider =
                              context.read<SoccerPreferencesProvider>();
                          await Navigator.of(context).push(
                            profileRoute(
                              const SoccerPreferencesScreen(),
                              reduce: reduce,
                            ),
                          );
                          if (mounted) {
                            await soccerProvider.syncAlerts(force: false);
                          }
                        },
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          icon: Icons.video_library_rounded,
                        ),
                        title: 'Nuevos contenidos',
                        subtitle: 'Resúmenes y programas recién subidos',
                        trailing: ProfileSwitch(
                          value: _newVideos,
                          onChanged: (v) {
                            setState(() => _newVideos = v);
                            _saveBool('notif_new_videos', v);
                          },
                        ),
                        onTap: () {
                          final next = !_newVideos;
                          setState(() => _newVideos = next);
                          _saveBool('notif_new_videos', next);
                        },
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          icon: Icons.sensors_rounded,
                        ),
                        title: 'En vivo ahora',
                        subtitle: 'Inicio de transmisiones en directo',
                        trailing: ProfileSwitch(
                          value: _liveNow,
                          onChanged: (v) {
                            setState(() => _liveNow = v);
                            _saveBool('notif_live_now', v);
                          },
                        ),
                        onTap: () {
                          final next = !_liveNow;
                          setState(() => _liveNow = next);
                          _saveBool('notif_live_now', next);
                        },
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          icon: Icons.play_circle_outline_rounded,
                        ),
                        title: 'Seguir viendo',
                        subtitle: 'Recordatorios de contenido pausado',
                        trailing: ProfileSwitch(
                          value: _continueWatching,
                          onChanged: (v) {
                            setState(() => _continueWatching = v);
                            _saveBool('notif_continue_watching', v);
                          },
                        ),
                        onTap: () {
                          final next = !_continueWatching;
                          setState(() => _continueWatching = next);
                          _saveBool('notif_continue_watching', next);
                        },
                      ),
                    ],
                  ),
                ),
                ProfileRise(
                  index: 4,
                  enabled: !reduce,
                  child: const ProfileSectionTitle('Cuenta'),
                ),
                ProfileRise(
                  index: 5,
                  enabled: !reduce,
                  child: ProfileGroupCard(
                    children: [
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          icon: Icons.auto_awesome_outlined,
                        ),
                        title: 'Novedades y mejoras',
                        subtitle: 'Funciones nuevas y avisos importantes',
                        trailing: ProfileSwitch(
                          value: _newsReleases,
                          onChanged: (v) {
                            setState(() => _newsReleases = v);
                            _saveBool('notif_news_releases', v);
                          },
                        ),
                        onTap: () {
                          final next = !_newsReleases;
                          setState(() => _newsReleases = next);
                          _saveBool('notif_news_releases', next);
                        },
                      ),
                    ],
                  ),
                ),
                ProfileRise(
                  index: 6,
                  enabled: !reduce,
                  child: const ProfileSectionTitle('Horario silencioso'),
                ),
                ProfileRise(
                  index: 7,
                  enabled: !reduce,
                  child: ProfileGroupCard(
                    children: [
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          icon: Icons.bedtime_outlined,
                        ),
                        title: 'Silenciar por la noche',
                        subtitle: 'Pausar sonidos y avisos entrantes',
                        trailing: ProfileSwitch(
                          value: _quietHours,
                          onChanged: (v) {
                            setState(() => _quietHours = v);
                            _saveBool('notif_quiet_hours', v);
                          },
                        ),
                        onTap: () {
                          final next = !_quietHours;
                          setState(() => _quietHours = next);
                          _saveBool('notif_quiet_hours', next);
                        },
                      ),
                      if (_quietHours)
                        ProfileGroupRow(
                          leading: const ProfileSettingIconBox(
                            icon: Icons.schedule_rounded,
                          ),
                          title: 'Franja horaria',
                          valueText: _quietRange,
                          showChevron: true,
                          onTap: _pickQuietRange,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
