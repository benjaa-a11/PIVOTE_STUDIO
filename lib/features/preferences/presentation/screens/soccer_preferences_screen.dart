import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/data/services/country_catalog.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/data/services/soccer_catalog_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/preference_picker_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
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
        unawaited(
            context.read<SoccerPreferencesProvider>().refreshSystemStatus());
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
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(
          context.read<SoccerPreferencesProvider>().refreshSystemStatus());
    }
  }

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
      pvRoute<List<PickerItem>>(screen, context: context),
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
    showPvToast(context, '${team.name} es tu equipo favorito');
  }

  Future<void> _pickTeams() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Equipos que sigo',
        subtitle: 'Agrega todos los que quieras',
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
        subtitle: 'Torneos que sigues de cerca',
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
        subtitle: 'Sigue a tu selección nacional',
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
    showPvToast(context, '${country.flag} ${country.name} guardado');
  }

  Future<void> _pickLead() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final options = [15, 30, 60, 120, 180];
    final chosen = await AppDialogs.showModal<int>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final p = PvPalette.of(ctx);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PivoteSheetHeader(
                    title: 'Anticipación del aviso',
                    subtitle: 'Cuánto antes del inicio quieres que te avisemos',
                    icon: Icons.alarm_rounded,
                  ),
                  const SizedBox(height: 16),
                  PvGroup(
                    bottom: 0,
                    items: [
                      for (final m in options)
                        PvItem(
                          title: MatchAlertService.leadLabel(m),
                          subtitle: m == 30 ? 'Recomendado' : null,
                          trailing: provider.prefs.leadMinutes == m
                              ? Icon(Icons.check_circle_rounded,
                                  size: 20, color: p.acc)
                              : null,
                          onTap: () => Navigator.pop(ctx, m),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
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
    showPvToast(
      context,
      granted
          ? 'Notificaciones activadas'
          : 'Actívalas desde los ajustes del sistema',
    );
  }

  Future<void> _refreshAlerts() async {
    final provider = context.read<SoccerPreferencesProvider>();
    unawaited(HapticFeedback.mediumImpact());
    final count = await provider.syncAlerts(force: true);
    if (!mounted) return;
    if (!provider.alertsActive) {
      showPvToast(context, 'Revisa los requisitos para activar los avisos');
      return;
    }
    showPvToast(
      context,
      count == 0
          ? 'Sin partidos próximos en los siguientes días'
          : '$count aviso${count == 1 ? '' : 's'} programado${count == 1 ? '' : 's'}',
    );
  }

  Future<void> _sendPreview() async {
    final provider = context.read<SoccerPreferencesProvider>();
    if (!provider.permissionGranted) {
      showPvToast(context, 'Primero activa el permiso de notificaciones');
      return;
    }
    await provider.sendPreview();
    if (!mounted) return;
    showPvToast(context, 'Vista previa enviada');
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final provider = context.watch<SoccerPreferencesProvider>();
    final prefs = provider.prefs;

    return PvPage(
      title: 'Fútbol y alertas',
      subtitle: 'Elige tu equipo favorito, país, ligas y recordatorios de partidos.',
      children: [
        _FavoriteTeamHero(
          team: prefs.mainTeam,
          country: prefs.country,
          onPick: _pickMainTeam,
          onClear: prefs.mainTeam == null
              ? null
              : () => unawaited(provider.setMainTeam(null)),
        ),
        PvGroup(
          title: 'Mi país',
          items: [
            PvItem(
              leading: _FlagCircle(emoji: prefs.country?.flag),
              title: prefs.country?.name ?? 'Elegir mi país',
              subtitle: prefs.country == null
                  ? 'Sigue los partidos de tu selección'
                  : 'Selección nacional y ligas locales',
              chevron: true,
              onTap: _pickCountry,
            ),
            if (prefs.country != null)
              PvItem(
                icon: Icons.notifications_active_outlined,
                title: 'Avisos de mi selección',
                subtitle: 'Notificarme cuando juegue ${prefs.country!.name}',
                switchValue: prefs.includeNationalTeam,
                onSwitch: (v) => unawaited(provider.setIncludeNationalTeam(v)),
              ),
            if (prefs.country != null)
              PvItem(
                icon: Icons.close_rounded,
                title: 'Quitar país',
                danger: true,
                onTap: () => unawaited(provider.setCountry(null)),
              ),
          ],
        ),
        const PvSectionTitle('Equipos que sigo'),
        _ChipsSection(
          emptyTitle: 'Todavía no sigues equipos',
          emptySubtitle:
              'Suma los clubes que quieres ver primero en Fútbol y recibir avisos.',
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
        const PvSectionTitle('Ligas favoritas'),
        _ChipsSection(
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
        const PvSectionTitle('Estado de alertas'),
        _AlertStatusCard(
          provider: provider,
          busyPermission: _busyPermission,
          onEnablePermission: _enablePermission,
        ),
        PvGroup(
          title: 'Configuración de avisos',
          items: [
            PvItem(
              icon: Icons.notifications_none_rounded,
              title: 'Avisarme cuando juegan mis equipos',
              subtitle: 'Rival, torneo, horario y canal antes del inicio',
              switchValue: prefs.matchAlerts,
              onSwitch: (v) => unawaited(provider.setMatchAlerts(v)),
            ),
            PvItem(
              icon: Icons.alarm_rounded,
              title: 'Anticipación',
              value: MatchAlertService.leadLabel(prefs.leadMinutes),
              chevron: true,
              onTap: _pickLead,
            ),
            PvItem(
              icon: Icons.wb_sunny_outlined,
              title: 'Resumen del día',
              subtitle: 'Un aviso a las 09:00 si tu equipo juega hoy',
              switchValue: prefs.dayOfAlert,
              onSwitch: (v) => unawaited(provider.setDayOfAlert(v)),
            ),
          ],
        ),
        if (provider.upcomingAlerts.isNotEmpty)
          PvGroup(
            title: 'Próximos avisos · ${provider.upcomingAlerts.length}',
            items: [
              for (final a in provider.upcomingAlerts.take(8))
                PvItem(
                  icon: a.kind == 'day'
                      ? Icons.wb_sunny_outlined
                      : Icons.sports_soccer_rounded,
                  title: '${a.home} vs ${a.away}',
                  subtitle:
                      '${MatchAlertService.formatWhen(a.when)} · ${a.kind == 'day' ? 'resumen del día' : 'aviso previo'}',
                ),
            ],
          ),
        PvButton(
          label: provider.isSyncingAlerts
              ? 'Actualizando…'
              : 'Actualizar avisos ahora',
          loading: provider.isSyncingAlerts,
          icon: Icons.sync_rounded,
          onTap: _refreshAlerts,
        ),
        PvButton(
          label: 'Probar una notificación',
          tone: PvTone.ghost,
          icon: Icons.send_rounded,
          marginTop: 8,
          onTap: _sendPreview,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
          child: Text(
            'Tus preferencias se guardan en tu cuenta y se sincronizan en todos tus dispositivos.',
            textAlign: TextAlign.center,
            style: pvFont(fontSize: 12.5, height: 1.45, color: p.ink3),
          ),
        ),
      ],
    );
  }
}

class _FlagCircle extends StatelessWidget {
  const _FlagCircle({this.emoji});
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.bg1, shape: BoxShape.circle),
      child: emoji != null
          ? Text(emoji!, style: const TextStyle(fontSize: 20))
          : Icon(Icons.flag_outlined, size: 20, color: p.ink),
    );
  }
}

class _FavoriteTeamHero extends StatelessWidget {
  const _FavoriteTeamHero({
    required this.team,
    required this.country,
    required this.onPick,
    required this.onClear,
  });

  final PrefTeam? team;
  final PrefCountry? country;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final hasTeam = team != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: PvCard(
        borderRadius: BorderRadius.circular(kPvBig),
        padding: const EdgeInsets.all(20),
        onTap: onPick,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  padding: const EdgeInsets.all(10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.bg1,
                    shape: BoxShape.circle,
                  ),
                  child: (team?.logoUrl ?? '').isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: team!.logoUrl!,
                          cacheManager: ImageCacheHelper.logoCacheManager,
                          fit: BoxFit.contain,
                          errorWidget: (_, __, ___) => Icon(
                            Icons.shield_outlined,
                            color: p.ink3,
                            size: 28,
                          ),
                        )
                      : Icon(
                          hasTeam
                              ? Icons.shield_rounded
                              : Icons.shield_outlined,
                          color: hasTeam ? p.ink : p.ink3,
                          size: 30,
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MI EQUIPO FAVORITO',
                        style: pvFont(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: p.ink3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        team?.name ?? 'Elegir mi equipo',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          height: 1.15,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        hasTeam
                            ? (team!.leagueName.isNotEmpty
                                ? team!.leagueName
                                : 'Prioridad máxima en la agenda')
                            : 'Destacado en Fútbol y avisos previos',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pvFont(fontSize: 13.5, color: p.ink2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                PvPill(
                  label: hasTeam ? 'Cambiar equipo' : 'Elegir equipo',
                  onTap: onPick,
                ),
                if (onClear != null) ...[
                  const SizedBox(width: 8),
                  PvPill(label: 'Quitar', onTap: onClear!),
                ],
                if (country != null) ...[
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: p.bg1,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      '${country!.flag} ${country!.name}',
                      style: pvFont(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: p.ink2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipsSection extends StatelessWidget {
  const _ChipsSection({
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.addLabel,
    required this.onAdd,
    required this.chips,
  });

  final String emptyTitle;
  final String emptySubtitle;
  final String addLabel;
  final VoidCallback onAdd;
  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: BorderRadius.circular(kPvBig),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (chips.isEmpty) ...[
              Text(
                emptyTitle,
                style: pvFont(
                    fontSize: 15.5, fontWeight: FontWeight.w600, color: p.ink),
              ),
              const SizedBox(height: 4),
              Text(
                emptySubtitle,
                style: pvFont(fontSize: 13.5, height: 1.4, color: p.ink2),
              ),
              const SizedBox(height: 14),
            ] else ...[
              Wrap(spacing: 8, runSpacing: 8, children: chips),
              const SizedBox(height: 14),
            ],
            PvPill(label: addLabel, icon: Icons.add_rounded, onTap: onAdd),
          ],
        ),
      ),
    );
  }
}

class _PrefChip extends StatelessWidget {
  const _PrefChip({
    required this.label,
    required this.onRemove,
    this.logoUrl,
    this.icon = Icons.shield_outlined,
  });

  final String label;
  final String? logoUrl;
  final IconData icon;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Container(
      height: 38,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
      decoration: BoxDecoration(
        color: p.bg1,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((logoUrl ?? '').isNotEmpty)
            CachedNetworkImage(
              imageUrl: logoUrl!,
              cacheManager: ImageCacheHelper.logoCacheManager,
              width: 18,
              height: 18,
              fit: BoxFit.contain,
              errorWidget: (_, __, ___) =>
                  Icon(icon, size: 15, color: p.ink3),
            )
          else
            Icon(icon, size: 15, color: p.ink3),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pvFont(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(width: 6),
          PvPress(
            scale: 0.85,
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 16, color: p.ink3),
          ),
        ],
      ),
    );
  }
}

class _AlertStatusCard extends StatelessWidget {
  const _AlertStatusCard({
    required this.provider,
    required this.busyPermission,
    required this.onEnablePermission,
  });

  final SoccerPreferencesProvider provider;
  final bool busyPermission;
  final VoidCallback onEnablePermission;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final prefs = provider.prefs;
    final active = provider.alertsActive;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: BorderRadius.circular(kPvBig),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: p.bg1,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PvPulseDot(
                    size: 7,
                    color: active ? p.acc : kPvLiveRed,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    active ? 'Alertas activas' : 'Alertas pausadas',
                    style: pvFont(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: active ? p.ink : kPvLiveRed,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _ReqRow(
              ok: provider.permissionGranted,
              title: 'Permiso de notificaciones',
              subtitle: provider.permissionGranted
                  ? 'Concedido en este dispositivo'
                  : 'Necesario para entregar avisos',
              actionLabel: 'Activar',
              loading: busyPermission,
              onAction: onEnablePermission,
            ),
            _ReqRow(
              ok: provider.eventAlertsEnabled,
              title: 'Avisos de eventos en vivo',
              subtitle: provider.eventAlertsEnabled
                  ? 'Habilitados en Notificaciones'
                  : 'Desactivados en tus ajustes',
              actionLabel: 'Habilitar',
              onAction: () => unawaited(provider.setEventAlertsEnabled(true)),
            ),
            _ReqRow(
              ok: prefs.matchAlerts && prefs.hasTargets,
              title: 'Equipos o país elegidos',
              subtitle: !prefs.matchAlerts
                  ? 'Activa el interruptor de abajo'
                  : (prefs.hasTargets
                      ? '${prefs.allTeams.length} equipo${prefs.allTeams.length == 1 ? '' : 's'}'
                          '${prefs.hasNationalTarget ? ' + ${prefs.country!.name}' : ''}'
                      : 'Elige al menos un equipo o tu país'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReqRow extends StatelessWidget {
  const _ReqRow({
    required this.ok,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.loading = false,
    this.onAction,
  });

  final bool ok;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final bool loading;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 20,
            color: ok ? p.ink : kPvLiveRed,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: pvFont(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                Text(
                  subtitle,
                  style: pvFont(fontSize: 12.5, color: p.ink3),
                ),
              ],
            ),
          ),
          if (!ok && actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            PvPill(
              label: loading ? '…' : actionLabel!,
              onTap: loading ? () {} : onAction!,
            ),
          ],
        ],
      ),
    );
  }
}
