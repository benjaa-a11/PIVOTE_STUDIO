import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/data/services/country_catalog.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/data/services/soccer_catalog_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/preference_picker_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class SoccerPreferencesScreen extends StatefulWidget {
  const SoccerPreferencesScreen({super.key});

  @override
  State<SoccerPreferencesScreen> createState() =>
      _SoccerPreferencesScreenState();
}

class _SoccerPreferencesScreenState extends State<SoccerPreferencesScreen>
    with WidgetsBindingObserver {
  bool _busyPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<SoccerPreferencesProvider>().refreshSystemStatus());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver desde los ajustes del sistema re-evaluamos permisos
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(context.read<SoccerPreferencesProvider>().refreshSystemStatus());
    }
  }

  // ── Selectores ─────────────────────────────────────────────────────

  PickerItem _teamItem(PrefTeam t) => PickerItem(
        id: t.id,
        title: t.name,
        subtitle: t.leagueName,
        logoUrl: t.logoUrl,
        data: t,
      );

  PickerItem _leagueItem(PrefLeague l) => PickerItem(
        id: l.id,
        title: l.name,
        subtitle: l.country,
        logoUrl: l.logoUrl,
        data: l,
      );

  PickerItem _countryItem(PrefCountry c) => PickerItem(
        id: c.code,
        title: c.name,
        emoji: c.flag,
        data: c,
      );

  Future<List<PickerItem>?> _openPicker(PreferencePickerScreen screen) {
    return Navigator.of(context).push<List<PickerItem>>(
      AppAnimations.createRoute<List<PickerItem>>(screen),
    );
  }

  Future<List<PickerItem>> Function({bool force}) _teamLoader() {
    final seed = context.read<SoccerProvider>().soccerData;
    return ({bool force = false}) async {
      final catalog = await SoccerCatalogService.load(force: force, seed: seed);
      return catalog.teams.map(_teamItem).toList();
    };
  }

  Future<void> _pickMainTeam() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final current = provider.prefs.mainTeam;
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Mi equipo favorito',
        subtitle: 'El que más te importa',
        searchHint: 'Buscar equipo…',
        loader: _teamLoader(),
        multi: false,
        initialSelected: current != null ? [_teamItem(current)] : const [],
      ),
    );
    if (res == null || res.isEmpty || !mounted) return;
    final team = res.first.data as PrefTeam;
    await provider.setMainTeam(team);
    if (!mounted) return;
    AppNotifications.showSuccess(
      context,
      '${team.name} es ahora tu equipo favorito.',
      title: 'EQUIPO GUARDADO',
    );
  }

  Future<void> _pickTeams() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Equipos que sigo',
        subtitle: 'Agregá todos los que quieras',
        searchHint: 'Buscar equipo…',
        loader: _teamLoader(),
        multi: true,
        maxSelection: 25,
        initialSelected: provider.prefs.teams.map(_teamItem).toList(),
      ),
    );
    if (res == null || !mounted) return;
    await provider.setTeams(res.map((e) => e.data as PrefTeam).toList());
  }

  Future<void> _pickLeagues() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final seed = context.read<SoccerProvider>().soccerData;
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Ligas favoritas',
        subtitle: 'Torneos que querés seguir de cerca',
        searchHint: 'Buscar torneo o país…',
        fallbackIcon: Icons.emoji_events_outlined,
        loader: ({bool force = false}) async {
          final catalog =
              await SoccerCatalogService.load(force: force, seed: seed);
          return catalog.leagues.map(_leagueItem).toList();
        },
        multi: true,
        maxSelection: 15,
        initialSelected: provider.prefs.leagues.map(_leagueItem).toList(),
      ),
    );
    if (res == null || !mounted) return;
    await provider.setLeagues(res.map((e) => e.data as PrefLeague).toList());
  }

  Future<void> _pickCountry() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final current = provider.prefs.country;
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Mi país',
        subtitle: 'Seguí a tu selección nacional',
        searchHint: 'Buscar país…',
        fallbackIcon: Icons.flag_outlined,
        loader: ({bool force = false}) async =>
            CountryCatalog.all.map(_countryItem).toList(),
        multi: false,
        initialSelected: current != null ? [_countryItem(current)] : const [],
      ),
    );
    if (res == null || res.isEmpty || !mounted) return;
    final country = res.first.data as PrefCountry;
    await provider.setCountry(country);
    if (!mounted) return;
    AppNotifications.showSuccess(
      context,
      '${country.flag} ${country.name} quedó guardado como tu país.',
      title: 'PAÍS GUARDADO',
    );
  }

  Future<void> _pickLead() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final options = [15, 30, 60, 120, 180];
    final chosen = await AppDialogs.showModal<int>(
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
                  title: 'Anticipación del aviso',
                  subtitle: 'Cuánto antes del inicio querés que te avisemos',
                  icon: Icons.alarm_rounded,
                ),
                const SizedBox(height: 16),
                ProfileGroupCard(
                  children: [
                    for (final m in options)
                      ProfileGroupRow(
                        title: MatchAlertService.leadLabel(m),
                        subtitle: m == 30 ? 'Recomendado' : null,
                        trailing: provider.prefs.leadMinutes == m
                            ? Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: AppTheme.accent(ctx),
                              )
                            : null,
                        onTap: () => Navigator.pop(ctx, m),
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
      await provider.setLeadMinutes(chosen);
    }
  }

  Future<void> _enablePermission() async {
    if (_busyPermission) return;
    setState(() => _busyPermission = true);
    final provider = context.read<SoccerPreferencesProvider>();
    final granted = await provider.enableSystemPermission();
    if (!mounted) return;
    setState(() => _busyPermission = false);
    if (granted) {
      AppNotifications.showSuccess(
        context,
        'Ya podemos avisarte cuando juegue tu equipo.',
        title: 'NOTIFICACIONES ACTIVAS',
      );
    } else {
      AppNotifications.showWarning(
        context,
        'Activalas desde los ajustes del sistema para recibir avisos.',
        title: 'PERMISO DENEGADO',
      );
    }
  }

  Future<void> _refreshAlerts() async {
    final provider = context.read<SoccerPreferencesProvider>();
    unawaited(HapticFeedback.mediumImpact());
    final count = await provider.syncAlerts(force: true);
    if (!mounted) return;
    if (!provider.alertsActive) {
      AppNotifications.showWarning(
        context,
        'Revisá los requisitos de arriba para que se programen los avisos.',
        title: 'ALERTAS PAUSADAS',
      );
      return;
    }
    AppNotifications.showSuccess(
      context,
      count == 0
          ? 'No hay partidos próximos de tus equipos en los siguientes días.'
          : '$count aviso${count == 1 ? '' : 's'} programado${count == 1 ? '' : 's'} en tu dispositivo.',
      title: 'AVISOS ACTUALIZADOS',
    );
  }

  Future<void> _sendPreview() async {
    final provider = context.read<SoccerPreferencesProvider>();
    if (!provider.permissionGranted) {
      AppNotifications.showWarning(
        context,
        'Primero activá el permiso de notificaciones.',
        title: 'PERMISO NECESARIO',
      );
      return;
    }
    await provider.sendPreview();
    if (!mounted) return;
    AppNotifications.showInfo(
      context,
      'Enviamos una notificación con el formato real de tus avisos.',
      title: 'VISTA PREVIA',
    );
  }

  // ── UI ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SoccerPreferencesProvider>();
    final prefs = provider.prefs;
    final accent = AppTheme.accent(context);

    return ProfileSubsectionScaffold(
      title: 'Mis preferencias',
      subtitle: 'Equipo, país y alertas de partidos',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: _FavoriteTeamHero(
            team: prefs.mainTeam,
            country: prefs.country,
            onPick: _pickMainTeam,
            onClear: prefs.mainTeam == null
                ? null
                : () => unawaited(provider.setMainTeam(null)),
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Mi país'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: _FlagBox(emoji: prefs.country?.flag),
                    title: prefs.country?.name ?? 'Elegir mi país',
                    subtitle: prefs.country == null
                        ? 'Seguí los partidos de tu selección'
                        : 'Selección nacional y ligas de tu país',
                    showChevron: true,
                    onTap: _pickCountry,
                  ),
                  if (prefs.country != null)
                    ProfileGroupRow(
                      title: 'Avisos de mi selección',
                      subtitle:
                          'Notificarme cuando juegue ${prefs.country!.name}',
                      onTap: () => unawaited(
                        provider.setIncludeNationalTeam(
                          !prefs.includeNationalTeam,
                        ),
                      ),
                      trailing: ProfileSwitch(
                        value: prefs.includeNationalTeam,
                        onChanged: (v) =>
                            unawaited(provider.setIncludeNationalTeam(v)),
                      ),
                    ),
                  if (prefs.country != null)
                    ProfileGroupRow(
                      title: 'Quitar país',
                      isDanger: true,
                      onTap: () => unawaited(provider.setCountry(null)),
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
              const ProfileSectionTitle('Equipos que sigo'),
              _ChipsCard(
                emptyTitle: 'Todavía no seguís equipos',
                emptySubtitle:
                    'Sumá los clubes que querés ver primero en Fútbol y de los que querés recibir avisos.',
                addLabel: prefs.teams.isEmpty ? 'Agregar equipos' : 'Editar equipos',
                onAdd: _pickTeams,
                chips: [
                  for (final t in prefs.teams)
                    _PrefChip(
                      label: t.displayName,
                      logoUrl: t.logoUrl,
                      onRemove: () => unawaited(provider.removeTeam(t.id)),
                    ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Ligas favoritas'),
              _ChipsCard(
                emptyTitle: 'Sin ligas favoritas',
                emptySubtitle:
                    'Resaltamos sus partidos en la agenda de fútbol para que no te pierdas nada.',
                addLabel: prefs.leagues.isEmpty ? 'Agregar ligas' : 'Editar ligas',
                onAdd: _pickLeagues,
                chips: [
                  for (final l in prefs.leagues)
                    _PrefChip(
                      label: l.name,
                      logoUrl: l.logoUrl,
                      icon: Icons.emoji_events_outlined,
                      onRemove: () => unawaited(provider.removeLeague(l.id)),
                    ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Alertas de partidos'),
              _AlertStatusCard(
                provider: provider,
                busyPermission: _busyPermission,
                onEnablePermission: _enablePermission,
              ),
              const SizedBox(height: 12),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      icon: Icons.notifications_active_outlined,
                      highlight: true,
                    ),
                    title: 'Avisarme cuando juegan mis equipos',
                    subtitle:
                        'Rival, torneo, horario y dónde verlo, antes del inicio',
                    onTap: () => unawaited(
                      provider.setMatchAlerts(!prefs.matchAlerts),
                    ),
                    trailing: ProfileSwitch(
                      value: prefs.matchAlerts,
                      onChanged: (v) => unawaited(provider.setMatchAlerts(v)),
                    ),
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      icon: Icons.alarm_rounded,
                    ),
                    title: 'Anticipación',
                    subtitle: 'Aviso previo al inicio del partido',
                    valueText: MatchAlertService.leadLabel(prefs.leadMinutes),
                    showChevron: true,
                    onTap: _pickLead,
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      icon: Icons.wb_sunny_outlined,
                    ),
                    title: 'Resumen del día',
                    subtitle: 'Un aviso a las 09:00 si tu equipo juega hoy',
                    onTap: () =>
                        unawaited(provider.setDayOfAlert(!prefs.dayOfAlert)),
                    trailing: ProfileSwitch(
                      value: prefs.dayOfAlert,
                      onChanged: (v) => unawaited(provider.setDayOfAlert(v)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProfileSectionTitle(
                provider.upcomingAlerts.isEmpty
                    ? 'Próximos avisos'
                    : 'Próximos avisos · ${provider.upcomingAlerts.length}',
              ),
              _UpcomingAlertsCard(alerts: provider.upcomingAlerts),
              ProfileActionButton(
                label: provider.isSyncingAlerts
                    ? 'Actualizando…'
                    : 'Actualizar avisos ahora',
                loading: provider.isSyncingAlerts,
                leadingIcon: Icon(
                  Icons.sync_rounded,
                  size: 19,
                  color: AppTheme.onAccent(context),
                ),
                onTap: _refreshAlerts,
              ),
              ProfileActionButton(
                label: 'Probar una notificación',
                variant: ProfileButtonVariant.soft,
                leadingIcon: Icon(
                  Icons.send_rounded,
                  size: 18,
                  color: accent,
                ),
                onTap: _sendPreview,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
                child: Text(
                  'Tus preferencias se guardan en tu cuenta y se aplican en todos tus dispositivos. '
                  'Los avisos se programan en este dispositivo según la agenda de la API de fútbol y respetan tu horario silencioso.',
                  textAlign: TextAlign.center,
                  style: AppFont.primary(
                    fontSize: 11.8,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FlagBox extends StatelessWidget {
  final String? emoji;

  const _FlagBox({this.emoji});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.surface2(context),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: emoji != null
          ? Text(emoji!, style: const TextStyle(fontSize: 20))
          : Icon(
              Icons.flag_outlined,
              size: 19,
              color: AppTheme.textPrimary(context),
            ),
    );
  }
}

class _FavoriteTeamHero extends StatelessWidget {
  final PrefTeam? team;
  final PrefCountry? country;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  const _FavoriteTeamHero({
    required this.team,
    required this.country,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final hasTeam = team != null;

    return PivoteDiffusedCard(
      borderRadius: AppRadius.hero,
      glowColor: accent,
      glowAlignment: const Alignment(-0.85, -0.8),
      glowOpacity: hasTeam ? 1.4 : 0.9,
      highlighted: hasTeam,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.surface2(context),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: hasTeam
                        ? accent.withValues(alpha: 0.4)
                        : AppTheme.border(context),
                  ),
                ),
                child: (team?.logoUrl ?? '').isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: team!.logoUrl!,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) => Icon(
                          Icons.shield_outlined,
                          color: AppTheme.textTertiary(context),
                          size: 30,
                        ),
                      )
                    : Icon(
                        hasTeam ? Icons.shield_rounded : Icons.shield_outlined,
                        color: hasTeam
                            ? accent
                            : AppTheme.textTertiary(context),
                        size: 32,
                      ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MI EQUIPO',
                      style: AppFont.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      team?.name ?? 'Elegí tu equipo favorito',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                        height: 1.15,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasTeam
                          ? [
                              if ((team!.leagueName).isNotEmpty) team!.leagueName,
                              if (country != null) '${country!.flag} ${country!.name}',
                            ].join(' · ')
                          : 'Te lo mostramos primero y te avisamos cuando juegue.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 12.4,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ApplePressable(
                  scaleDownFactor: 0.97,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: onPick,
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      boxShadow: AppShadows.glow(accent, alpha: 0.22),
                    ),
                    child: Text(
                      hasTeam ? 'Cambiar equipo' : 'Elegir mi equipo',
                      style: AppFont.primary(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onAccent(context),
                      ),
                    ),
                  ),
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 10),
                PivoteIconButton(
                  icon: Icons.delete_outline_rounded,
                  danger: true,
                  size: 46,
                  tooltip: 'Quitar equipo favorito',
                  onTap: onClear!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PrefChip extends StatelessWidget {
  final String label;
  final String? logoUrl;
  final IconData icon;
  final VoidCallback onRemove;

  const _PrefChip({
    required this.label,
    required this.onRemove,
    this.logoUrl,
    this.icon = Icons.shield_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      decoration: BoxDecoration(
        color: AppTheme.surface2(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: (logoUrl ?? '').isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: logoUrl!,
                    cacheManager: ImageCacheHelper.logoCacheManager,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => Icon(
                      icon,
                      size: 16,
                      color: AppTheme.textTertiary(context),
                    ),
                  )
                : Icon(icon, size: 16, color: AppTheme.textTertiary(context)),
          ),
          const SizedBox(width: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 12.6,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              onRemove();
            },
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipsCard extends StatelessWidget {
  final String emptyTitle;
  final String emptySubtitle;
  final String addLabel;
  final VoidCallback onAdd;
  final List<Widget> chips;

  const _ChipsCard({
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.addLabel,
    required this.onAdd,
    required this.chips,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowOpacity: 0.55,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (chips.isEmpty) ...[
            Text(
              emptyTitle,
              style: AppFont.primary(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              emptySubtitle,
              style: AppFont.primary(
                fontSize: 12.4,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ] else
            Wrap(spacing: 8, runSpacing: 8, children: chips),
          const SizedBox(height: 12),
          ApplePressable(
            scaleDownFactor: 0.97,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.accentDim(context),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 18, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    addLabel,
                    style: AppFont.primary(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertStatusCard extends StatelessWidget {
  final SoccerPreferencesProvider provider;
  final bool busyPermission;
  final VoidCallback onEnablePermission;

  const _AlertStatusCard({
    required this.provider,
    required this.busyPermission,
    required this.onEnablePermission,
  });

  @override
  Widget build(BuildContext context) {
    final prefs = provider.prefs;
    final active = provider.alertsActive;
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final color = active ? accent : AppTheme.textTertiary(context);
    final showExact = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !provider.exactAlarmsOk;

    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowColor: active ? accent : danger,
      glowOpacity: active ? 1.0 : 0.5,
      highlighted: active,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: active
                      ? AppTheme.accentDim(context)
                      : AppTheme.surface2(context),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration:
                          BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      active ? 'ALERTAS ACTIVAS' : 'ALERTAS PAUSADAS',
                      style: AppFont.mono(
                        fontSize: 10.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _RequirementRow(
            ok: provider.permissionGranted,
            title: 'Permiso de notificaciones',
            subtitle: provider.permissionGranted
                ? 'Concedido en este dispositivo'
                : 'Necesario para entregarte los avisos',
            actionLabel: 'Activar',
            loading: busyPermission,
            onAction: onEnablePermission,
          ),
          _RequirementRow(
            ok: provider.eventAlertsEnabled,
            title: 'Avisos de eventos en vivo',
            subtitle: provider.eventAlertsEnabled
                ? 'Habilitados en Notificaciones'
                : 'Estaban desactivados en tus ajustes',
            actionLabel: 'Habilitar',
            onAction: () =>
                unawaited(provider.setEventAlertsEnabled(true)),
          ),
          _RequirementRow(
            ok: prefs.matchAlerts && prefs.hasTargets,
            title: 'Equipos o país elegidos',
            subtitle: !prefs.matchAlerts
                ? 'Activá el interruptor de abajo'
                : prefs.hasTargets
                    ? '${prefs.allTeams.length} equipo${prefs.allTeams.length == 1 ? '' : 's'}'
                        '${prefs.hasNationalTarget ? ' + selección de ${prefs.country!.name}' : ''}'
                    : 'Elegí al menos un equipo o tu país',
          ),
          if (showExact)
            _RequirementRow(
              ok: false,
              optional: true,
              title: 'Puntualidad exacta',
              subtitle: 'Sin este permiso el aviso puede demorar unos minutos',
              actionLabel: 'Permitir',
              onAction: () => unawaited(provider.requestExactAlarms()),
            ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  final bool ok;
  final bool optional;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final bool loading;
  final VoidCallback? onAction;

  const _RequirementRow({
    required this.ok,
    required this.title,
    required this.subtitle,
    this.optional = false,
    this.actionLabel,
    this.loading = false,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final warn = optional ? AppTheme.textTertiary(context) : AppTheme.danger(context);
    final color = ok ? accent : warn;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 20,
            color: color,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppFont.primary(
                    fontSize: 13.4,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                Text(
                  subtitle,
                  style: AppFont.primary(
                    fontSize: 11.6,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
          if (!ok && actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            ApplePressable(
              scaleDownFactor: 0.95,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              onTap: loading ? null : onAction,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(
                  loading ? '…' : actionLabel!,
                  style: AppFont.primary(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onAccent(context),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UpcomingAlertsCard extends StatelessWidget {
  final List<ScheduledMatchAlert> alerts;

  const _UpcomingAlertsCard({required this.alerts});

  @override
  Widget build(BuildContext context) {
    if (alerts.isEmpty) {
      return PivoteDiffusedCard(
        borderRadius: AppRadius.lg,
        glowOpacity: 0.4,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 22,
              color: AppTheme.textTertiary(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No hay avisos programados. Cuando tus equipos tengan partidos en los próximos días, los vas a ver acá.',
                style: AppFont.primary(
                  fontSize: 12.6,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textTertiary(context),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ProfileGroupCard(
      children: [
        for (final a in alerts.take(8))
          ProfileGroupRow(
            leading: ProfileSettingIconBox(
              icon: a.kind == 'day'
                  ? Icons.wb_sunny_outlined
                  : Icons.sports_soccer_rounded,
              highlight: a.kind == 'pre',
            ),
            title: '${a.home} vs ${a.away}',
            subtitle:
                '${MatchAlertService.formatWhen(a.when)} · ${a.kind == 'day' ? 'resumen del día' : 'aviso previo'}',
          ),
      ],
    );
  }
}
