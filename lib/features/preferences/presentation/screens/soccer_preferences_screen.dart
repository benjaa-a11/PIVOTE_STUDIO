import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/data/services/country_catalog.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/data/services/soccer_catalog_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/preference_picker_screen.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Centro ejecutivo de Preferencias de Fútbol — **Pivote v5.0**.
///
/// Cero emojis en toda la interfaz: emplea escudos oficiales de clubes/ligas,
/// emblemas nacionales geométricos (`V5CountryBadge`) e iconografía vectorial
/// de trazo fino (`V5VectorIcon`).
class SoccerPreferencesScreen extends StatefulWidget {
  const SoccerPreferencesScreen({super.key});

  @override
  State<SoccerPreferencesScreen> createState() =>
      _SoccerPreferencesScreenState();
}

class _SoccerPreferencesScreenState extends State<SoccerPreferencesScreen>
    with WidgetsBindingObserver {
  bool _busyPermission = false;

  static const List<int> _leadOptions = [15, 30, 60, 120, 180];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          context.read<SoccerPreferencesProvider>().refreshSystemStatus(),
        );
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
        context.read<SoccerPreferencesProvider>().refreshSystemStatus(),
      );
    }
  }

  // ── Adaptadores hacia el selector v5.0 (Cero emojis) ────────────────

  PickerItem _teamItem(PrefTeam t) => PickerItem(
        id: t.id,
        title: t.name,
        subtitle: t.leagueName.isNotEmpty ? t.leagueName : 'Club profesional',
        logoUrl: t.logoUrl,
        data: t,
      );

  PickerItem _leagueItem(PrefLeague l) => PickerItem(
        id: l.id,
        title: l.name,
        subtitle: l.country.isNotEmpty ? l.country : 'Competición internacional',
        logoUrl: l.logoUrl,
        data: l,
      );

  PickerItem _countryItem(PrefCountry c) => PickerItem(
        id: c.code,
        title: c.name,
        subtitle:
            '${c.code.toUpperCase()} · ${CountryCatalog.confederationOf(c.code)}',
        countryCode: c.code,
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
        title: 'Club principal',
        subtitle: 'Prioridad máxima en la agenda y alertas',
        searchHint: 'Buscar club por nombre o torneo…',
        fallbackIcon: V5IconKind.shield,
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
      '${team.name} quedó configurado como tu club principal.',
    );
  }

  Future<void> _pickTeams() async {
    final provider = context.read<SoccerPreferencesProvider>();
    final res = await _openPicker(
      PreferencePickerScreen(
        title: 'Clubes que sigo',
        subtitle: 'Seleccioná los clubes que querés monitorear',
        searchHint: 'Buscar club…',
        fallbackIcon: V5IconKind.shield,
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
        title: 'Competiciones favoritas',
        subtitle: 'Ligas y copas destacadas en tu agenda',
        searchHint: 'Buscar competición o país…',
        fallbackIcon: V5IconKind.trophy,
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
        title: 'Selección nacional',
        subtitle: 'Elegí tu federación o país de preferencia',
        searchHint: 'Buscar país o código ISO…',
        fallbackIcon: V5IconKind.globe,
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
      '${country.name} (${country.code.toUpperCase()}) quedó guardado como tu selección.',
    );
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
        'Permiso activado. Recibirás avisos antes de cada partido.',
      );
    } else {
      AppNotifications.showWarning(
        context,
        'Habilitá las notificaciones en los ajustes del sistema.',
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
        'Completá los requisitos del sistema para activar las alertas.',
      );
      return;
    }
    AppNotifications.showSuccess(
      context,
      count == 0
          ? 'Agenda al día. No hay encuentros próximos en las siguientes 72 horas.'
          : '$count ${count == 1 ? 'alerta programada' : 'alertas programadas'} en tu dispositivo.',
    );
  }

  Future<void> _sendPreview() async {
    final provider = context.read<SoccerPreferencesProvider>();
    if (!provider.permissionGranted) {
      AppNotifications.showWarning(
        context,
        'Primero concedé el permiso de notificaciones.',
      );
      return;
    }
    await provider.sendPreview();
    if (!mounted) return;
    AppNotifications.showInfo(
      context,
      'Notificación de prueba enviada a tu dispositivo.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SoccerPreferencesProvider>();
    final prefs = provider.prefs;
    final isDark = AppTheme.isDark(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hPad = AppResponsive.horizontalPadding(context);

    final body = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            hPad,
            topPad + 10,
            hPad,
            math.max(32, bottomPad + 28),
          ),
          children: [
            // ── Cabecera Ejecutiva v5.0 ──
            Row(
              children: [
                ApplePressable(
                  scaleDownFactor: 0.93,
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xCC12121A)
                          : AppTheme.surface1(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? V5Colors.white.withValues(alpha: 0.12)
                            : AppTheme.border(context),
                      ),
                    ),
                    child: V5VectorIcon(
                      kind: V5IconKind.chevronLeft,
                      size: 18,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preferencias de fútbol',
                        style: AppFont.primary(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Clubes, selección nacional y alertas inteligentes',
                        style: AppFont.primary(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ── 1. Tarjeta Hero: Club Principal ──
            AppAnimations.staggeredSlideIn(
              index: 0,
              child: _V5MainClubHero(
                team: prefs.mainTeam,
                country: prefs.country,
                onPick: _pickMainTeam,
                onClear: prefs.mainTeam == null
                    ? null
                    : () => unawaited(provider.setMainTeam(null)),
              ),
            ),

            const SizedBox(height: 22),

            // ── 2. Selección Nacional (Cero emojis — Insignia ISO + Vector) ──
            AppAnimations.staggeredSlideIn(
              index: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _V5SectionTitle(
                    title: 'Selección nacional',
                    icon: V5IconKind.globe,
                  ),
                  const SizedBox(height: 10),
                  _V5NationalTeamCard(
                    country: prefs.country,
                    includeNationalTeam: prefs.includeNationalTeam,
                    onPickCountry: _pickCountry,
                    onToggleAlerts: (v) =>
                        unawaited(provider.setIncludeNationalTeam(v)),
                    onClearCountry: prefs.country == null
                        ? null
                        : () => unawaited(provider.setCountry(null)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // ── 3. Clubes Seguidos ──
            AppAnimations.staggeredSlideIn(
              index: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _V5SectionTitle(
                    title: 'Clubes que sigo',
                    icon: V5IconKind.shield,
                    count: prefs.teams.length,
                  ),
                  const SizedBox(height: 10),
                  _V5EntitiesCollectionCard(
                    emptyIcon: V5IconKind.shield,
                    emptyTitle: 'Sin clubes adicionales seguidos',
                    emptySubtitle:
                        'Sumá todos los clubes que quieras priorizar en la agenda de partidos y alertas.',
                    actionLabel: prefs.teams.isEmpty
                        ? 'Explorar clubes'
                        : 'Editar clubes seguidos',
                    onAction: _pickTeams,
                    items: [
                      for (final t in prefs.teams)
                        _V5FollowedEntityTile(
                          title: t.name,
                          subtitle: t.leagueName.isNotEmpty
                              ? t.leagueName
                              : 'Club seguido',
                          logoUrl: t.logoUrl,
                          fallbackIcon: V5IconKind.shield,
                          onRemove: () => unawaited(provider.removeTeam(t.id)),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // ── 4. Competiciones Favoritas ──
            AppAnimations.staggeredSlideIn(
              index: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _V5SectionTitle(
                    title: 'Competiciones favoritas',
                    icon: V5IconKind.trophy,
                    count: prefs.leagues.length,
                  ),
                  const SizedBox(height: 10),
                  _V5EntitiesCollectionCard(
                    emptyIcon: V5IconKind.trophy,
                    emptyTitle: 'Sin competiciones destacadas',
                    emptySubtitle:
                        'Elegí tus ligas y copas preferidas para ubicarlas en los primeros lugares de Fútbol.',
                    actionLabel: prefs.leagues.isEmpty
                        ? 'Explorar competiciones'
                        : 'Editar competiciones',
                    onAction: _pickLeagues,
                    items: [
                      for (final l in prefs.leagues)
                        _V5FollowedEntityTile(
                          title: l.name,
                          subtitle: l.country.isNotEmpty
                              ? l.country
                              : 'Torneo oficial',
                          logoUrl: l.logoUrl,
                          fallbackIcon: V5IconKind.trophy,
                          onRemove: () =>
                              unawaited(provider.removeLeague(l.id)),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // ── 5. Centro de Alertas Inteligentes + Anticipación Inline ──
            AppAnimations.staggeredSlideIn(
              index: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _V5SectionTitle(
                    title: 'Alertas de partidos',
                    icon: V5IconKind.bell,
                  ),
                  const SizedBox(height: 10),
                  _V5AlertDiagnosticCard(
                    provider: provider,
                    busyPermission: _busyPermission,
                    onEnablePermission: _enablePermission,
                  ),
                  const SizedBox(height: 12),
                  _V5AlertConfigCard(
                    matchAlerts: prefs.matchAlerts,
                    dayOfAlert: prefs.dayOfAlert,
                    leadMinutes: prefs.leadMinutes,
                    leadOptions: _leadOptions,
                    onToggleMatchAlerts: (v) =>
                        unawaited(provider.setMatchAlerts(v)),
                    onToggleDayOfAlert: (v) =>
                        unawaited(provider.setDayOfAlert(v)),
                    onSelectLead: (m) {
                      unawaited(HapticFeedback.selectionClick());
                      unawaited(provider.setLeadMinutes(m));
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // ── 6. Próximos Avisos Programados y Sincronización ──
            AppAnimations.staggeredSlideIn(
              index: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _V5SectionTitle(
                    title: 'Próximos avisos en agenda',
                    icon: V5IconKind.calendar,
                    count: provider.upcomingAlerts.length,
                  ),
                  const SizedBox(height: 10),
                  _V5UpcomingAlertsCard(alerts: provider.upcomingAlerts),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _V5PrimaryButton(
                          label: provider.isSyncingAlerts
                              ? 'Sincronizando…'
                              : 'Sincronizar agenda',
                          loading: provider.isSyncingAlerts,
                          icon: V5IconKind.check,
                          onTap: _refreshAlerts,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _V5SecondaryButton(
                          label: 'Enviar prueba',
                          icon: V5IconKind.bell,
                          onTap: _sendPreview,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'Tus clubes, selección y ligas se respaldan automáticamente en tu cuenta de Pivote. '
                      'Las alertas locales se calculan sobre la programación oficial y respetan tu horario de descanso.',
                      textAlign: TextAlign.center,
                      style: AppFont.primary(
                        fontSize: 11.6,
                        height: 1.45,
                        fontWeight: FontWeight.w400,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: isDark
          ? V5AtmosphereBackdrop(child: body)
          : PivoteAmbientBackdrop(child: body),
    );
  }
}

// ── Componentes Modulares Ejecutivos v5.0 ─────────────────────────────────────

class _V5SectionTitle extends StatelessWidget {
  final String title;
  final V5IconKind icon;
  final int? count;

  const _V5SectionTitle({
    required this.title,
    required this.icon,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return Row(
      children: [
        V5VectorIcon(
          kind: icon,
          size: 15.5,
          color: isDark ? V5Colors.violet300 : AppTheme.accent(context),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: AppFont.primary(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
            color: AppTheme.textPrimary(context),
          ),
        ),
        if (count != null && count! > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: V5Colors.violet500.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: V5Colors.violet400.withValues(alpha: 0.34),
              ),
            ),
            child: Text(
              '$count',
              style: AppFont.mono(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isDark ? V5Colors.violet200 : AppTheme.accent(context),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _V5MainClubHero extends StatelessWidget {
  final PrefTeam? team;
  final PrefCountry? country;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  const _V5MainClubHero({
    required this.team,
    required this.country,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hasTeam = team != null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C13) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: hasTeam
              ? V5Colors.violet400.withValues(alpha: 0.45)
              : (isDark
                  ? V5Colors.white.withValues(alpha: 0.10)
                  : AppTheme.border(context)),
        ),
        gradient: isDark
            ? RadialGradient(
                center: const Alignment(-0.82, -0.85),
                radius: 1.55,
                colors: [
                  V5Colors.violet600.withValues(alpha: hasTeam ? 0.26 : 0.14),
                  const Color(0xFF0C0C13),
                ],
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 70,
                height: 70,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF161622)
                      : AppTheme.surface2(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: hasTeam
                        ? V5Colors.violet400.withValues(alpha: 0.48)
                        : (isDark
                            ? V5Colors.white.withValues(alpha: 0.10)
                            : AppTheme.border(context)),
                  ),
                ),
                child: (team?.logoUrl ?? '').isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: team!.logoUrl!,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        fit: BoxFit.contain,
                        memCacheWidth: 160,
                        errorWidget: (_, __, ___) => const V5VectorIcon(
                          kind: V5IconKind.shield,
                          size: 28,
                          color: V5Colors.violet300,
                        ),
                      )
                    : V5VectorIcon(
                        kind: V5IconKind.shield,
                        size: 28,
                        color: hasTeam
                            ? V5Colors.violet300
                            : AppTheme.textTertiary(context),
                      ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7.5,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: V5Colors.violet500.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: V5Colors.violet400.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const V5VectorIcon(
                            kind: V5IconKind.star,
                            size: 10,
                            color: V5Colors.violet200,
                          ),
                          const SizedBox(width: 4.5),
                          Text(
                            'CLUB PRINCIPAL',
                            style: AppFont.mono(
                              fontSize: 9.2,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: isDark
                                  ? V5Colors.violet200
                                  : AppTheme.accent(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      team?.name ?? 'Seleccioná tu club principal',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.45,
                        height: 1.15,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasTeam
                          ? [
                              if (team!.leagueName.isNotEmpty) team!.leagueName,
                              if (country != null)
                                '${country!.name} (${country!.code.toUpperCase()})',
                            ].join(' · ')
                          : 'Encabezará tu agenda de partidos con avisos prioritarios.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _V5PrimaryButton(
                  label: hasTeam ? 'Cambiar club principal' : 'Elegir mi club',
                  icon: V5IconKind.shield,
                  onTap: onPick,
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 10),
                ApplePressable(
                  scaleDownFactor: 0.94,
                  borderRadius: BorderRadius.circular(13),
                  onTap: onClear,
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.34),
                      ),
                    ),
                    child: const V5VectorIcon(
                      kind: V5IconKind.trash,
                      size: 17,
                      color: Color(0xFFF87171),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _V5NationalTeamCard extends StatelessWidget {
  final PrefCountry? country;
  final bool includeNationalTeam;
  final VoidCallback onPickCountry;
  final ValueChanged<bool> onToggleAlerts;
  final VoidCallback? onClearCountry;

  const _V5NationalTeamCard({
    required this.country,
    required this.includeNationalTeam,
    required this.onPickCountry,
    required this.onToggleAlerts,
    required this.onClearCountry,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hasCountry = country != null;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.085)
              : AppTheme.border(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPickCountry,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(15, 14, 14, 14),
                child: Row(
                  children: [
                    V5CountryBadge(
                      code: country?.code,
                      size: 44,
                      highlighted: hasCountry,
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasCountry
                                ? country!.name
                                : 'Elegir selección nacional',
                            style: AppFont.primary(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hasCountry
                                ? 'Código ${country!.code.toUpperCase()} · ${CountryCatalog.confederationOf(country!.code)}'
                                : 'Seguí los encuentros oficiales de tu país',
                            style: AppFont.primary(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onClearCountry != null) ...[
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onClearCountry,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: V5VectorIcon(
                            kind: V5IconKind.trash,
                            size: 15.5,
                            color: const Color(0xFFF87171)
                                .withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    V5VectorIcon(
                      kind: V5IconKind.chevronRight,
                      size: 16,
                      color: AppTheme.textTertiary(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasCountry) ...[
            Divider(
              height: 1,
              thickness: 1,
              color: isDark
                  ? V5Colors.white.withValues(alpha: 0.07)
                  : AppTheme.border(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 12, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Alertas de selección nacional',
                          style: AppFont.primary(
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 1.5),
                        Text(
                          'Recibir avisos cada vez que juegue ${country!.name}',
                          style: AppFont.primary(
                            fontSize: 11.8,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _V5ToggleSwitch(
                    value: includeNationalTeam,
                    onChanged: onToggleAlerts,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _V5EntitiesCollectionCard extends StatelessWidget {
  final V5IconKind emptyIcon;
  final String emptyTitle;
  final String emptySubtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final List<Widget> items;

  const _V5EntitiesCollectionCard({
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.actionLabel,
    required this.onAction,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.085)
              : AppTheme.border(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF151520)
                        : AppTheme.surface2(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? V5Colors.white.withValues(alpha: 0.08)
                          : AppTheme.border(context),
                    ),
                  ),
                  child: V5VectorIcon(
                    kind: emptyIcon,
                    size: 18,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        emptyTitle,
                        style: AppFont.primary(
                          fontSize: 14.2,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        emptySubtitle,
                        style: AppFont.primary(
                          fontSize: 12.2,
                          height: 1.38,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  items[i],
                ],
              ],
            ),
          const SizedBox(height: 14),
          _V5SecondaryButton(
            label: actionLabel,
            icon: V5IconKind.plus,
            onTap: onAction,
          ),
        ],
      ),
    );
  }
}

class _V5FollowedEntityTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? logoUrl;
  final V5IconKind fallbackIcon;
  final VoidCallback onRemove;

  const _V5FollowedEntityTile({
    required this.title,
    required this.subtitle,
    required this.logoUrl,
    required this.fallbackIcon,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF13131C) : AppTheme.surface2(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.08)
              : AppTheme.border(context),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(5.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B1B27) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.09)
                    : AppTheme.border(context),
              ),
            ),
            child: (logoUrl ?? '').isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: logoUrl!,
                    cacheManager: ImageCacheHelper.logoCacheManager,
                    fit: BoxFit.contain,
                    memCacheWidth: 96,
                    errorWidget: (_, __, ___) => V5VectorIcon(
                      kind: fallbackIcon,
                      size: 16,
                      color: AppTheme.textTertiary(context),
                    ),
                  )
                : V5VectorIcon(
                    kind: fallbackIcon,
                    size: 16,
                    color: V5Colors.violet300,
                  ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 11.4,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              onRemove();
            },
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: V5VectorIcon(
                kind: V5IconKind.close,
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

class _V5AlertDiagnosticCard extends StatelessWidget {
  final SoccerPreferencesProvider provider;
  final bool busyPermission;
  final VoidCallback onEnablePermission;

  const _V5AlertDiagnosticCard({
    required this.provider,
    required this.busyPermission,
    required this.onEnablePermission,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final prefs = provider.prefs;
    final active = provider.alertsActive;
    final statusColor = active ? V5Colors.emerald400 : V5Colors.amber400;
    final showExact = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !provider.exactAlarmsOk;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active
              ? V5Colors.emerald400.withValues(alpha: 0.30)
              : (isDark
                  ? V5Colors.white.withValues(alpha: 0.085)
                  : AppTheme.border(context)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: statusColor.withValues(alpha: 0.34)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  active ? 'SISTEMA DE ALERTAS ACTIVO' : 'ALERTAS EN PAUSA',
                  style: AppFont.mono(
                    fontSize: 9.8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _V5DiagnosticRow(
            ok: provider.permissionGranted,
            title: 'Permiso del sistema',
            subtitle: provider.permissionGranted
                ? 'Habilitado en este dispositivo'
                : 'Requerido para recibir avisos locales',
            actionLabel: 'Activar',
            loading: busyPermission,
            onAction: onEnablePermission,
          ),
          _V5DiagnosticRow(
            ok: provider.eventAlertsEnabled,
            title: 'Canal de eventos deportivos',
            subtitle: provider.eventAlertsEnabled
                ? 'Canal activo en preferencias generales'
                : 'Desactivado en ajustes de notificaciones',
            actionLabel: 'Reactivar',
            onAction: () => unawaited(provider.setEventAlertsEnabled(true)),
          ),
          _V5DiagnosticRow(
            ok: prefs.matchAlerts && prefs.hasTargets,
            title: 'Objetivos configurados',
            subtitle: !prefs.matchAlerts
                ? 'Activá los avisos previos aquí abajo'
                : prefs.hasTargets
                    ? '${prefs.allTeams.length} ${prefs.allTeams.length == 1 ? 'club' : 'clubes'}'
                        '${prefs.hasNationalTarget ? ' + selección de ${prefs.country!.name}' : ''}'
                    : 'Seleccioná al menos un club o tu país',
          ),
          if (showExact)
            _V5DiagnosticRow(
              ok: false,
              optional: true,
              title: 'Alarma de precisión exacta',
              subtitle: 'Recomendado en Android para entrega puntual',
              actionLabel: 'Permitir',
              onAction: () => unawaited(provider.requestExactAlarms()),
            ),
        ],
      ),
    );
  }
}

class _V5DiagnosticRow extends StatelessWidget {
  final bool ok;
  final bool optional;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final bool loading;
  final VoidCallback? onAction;

  const _V5DiagnosticRow({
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
    final isDark = AppTheme.isDark(context);
    final color = ok
        ? V5Colors.emerald400
        : (optional ? AppTheme.textTertiary(context) : V5Colors.amber400);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7.5),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.15),
              border: Border.all(color: color.withValues(alpha: 0.34)),
            ),
            child: V5VectorIcon(
              kind: ok ? V5IconKind.check : V5IconKind.alertCircle,
              size: 12.5,
              strokeWidth: ok ? 2.4 : 2.0,
              color: color,
            ),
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
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                Text(
                  subtitle,
                  style: AppFont.primary(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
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
              borderRadius: BorderRadius.circular(9),
              onTap: loading ? null : onAction,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                decoration: BoxDecoration(
                  color: isDark ? V5Colors.white : AppTheme.accent(context),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  loading ? '…' : actionLabel!,
                  style: AppFont.primary(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                    color: isDark ? V5Colors.ctaText : Colors.white,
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

class _V5AlertConfigCard extends StatelessWidget {
  final bool matchAlerts;
  final bool dayOfAlert;
  final int leadMinutes;
  final List<int> leadOptions;
  final ValueChanged<bool> onToggleMatchAlerts;
  final ValueChanged<bool> onToggleDayOfAlert;
  final ValueChanged<int> onSelectLead;

  const _V5AlertConfigCard({
    required this.matchAlerts,
    required this.dayOfAlert,
    required this.leadMinutes,
    required this.leadOptions,
    required this.onToggleMatchAlerts,
    required this.onToggleDayOfAlert,
    required this.onSelectLead,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.085)
              : AppTheme.border(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 15, 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: V5Colors.violet500.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const V5VectorIcon(
                    kind: V5IconKind.bell,
                    size: 16.5,
                    color: V5Colors.violet300,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aviso previo al inicio',
                        style: AppFont.primary(
                          fontSize: 14.2,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      Text(
                        'Rival, competición, horario y señales disponibles',
                        style: AppFont.primary(
                          fontSize: 11.6,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _V5ToggleSwitch(
                  value: matchAlerts,
                  onChanged: onToggleMatchAlerts,
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.07)
                : AppTheme.border(context),
          ),
          // Selector directo de Anticipación en pastillas ejecutivas
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    V5VectorIcon(
                      kind: V5IconKind.clock,
                      size: 14.5,
                      color: AppTheme.textSecondary(context),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Anticipación del aviso',
                      style: AppFont.primary(
                        fontSize: 13.4,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      MatchAlertService.leadLabel(leadMinutes),
                      style: AppFont.mono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? V5Colors.violet200
                            : AppTheme.accent(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: leadOptions.map((m) {
                    final selected = leadMinutes == m;
                    return GestureDetector(
                      onTap: () => onSelectLead(m),
                      child: AnimatedContainer(
                        duration: V5Motion.hover,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? (isDark
                                  ? V5Colors.white
                                  : AppTheme.accent(context))
                              : (isDark
                                  ? const Color(0xFF151520)
                                  : AppTheme.surface2(context)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? (isDark
                                    ? V5Colors.white
                                    : AppTheme.accent(context))
                                : (isDark
                                    ? V5Colors.white.withValues(alpha: 0.09)
                                    : AppTheme.border(context)),
                          ),
                        ),
                        child: Text(
                          MatchAlertService.leadLabel(m),
                          style: AppFont.mono(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? (isDark ? V5Colors.ctaText : Colors.white)
                                : AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.07)
                : AppTheme.border(context),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 15, 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF151520)
                        : AppTheme.surface2(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: V5VectorIcon(
                    kind: V5IconKind.calendar,
                    size: 16,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resumen matutino (09:00)',
                        style: AppFont.primary(
                          fontSize: 14.2,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      Text(
                        'Un recordatorio por la mañana el día que juega tu club',
                        style: AppFont.primary(
                          fontSize: 11.6,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _V5ToggleSwitch(
                  value: dayOfAlert,
                  onChanged: onToggleDayOfAlert,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _V5UpcomingAlertsCard extends StatelessWidget {
  final List<ScheduledMatchAlert> alerts;

  const _V5UpcomingAlertsCard({required this.alerts});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.085)
                : AppTheme.border(context),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF151520)
                    : AppTheme.surface2(context),
                borderRadius: BorderRadius.circular(11),
              ),
              child: V5VectorIcon(
                kind: V5IconKind.clock,
                size: 17,
                color: AppTheme.textTertiary(context),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                'Sin avisos en cola por ahora. Cuando tus clubes tengan encuentros en los próximos días se listarán automáticamente.',
                style: AppFont.primary(
                  fontSize: 12.2,
                  height: 1.4,
                  fontWeight: FontWeight.w400,
                  color: AppTheme.textTertiary(context),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.085)
              : AppTheme.border(context),
        ),
      ),
      child: Column(
        children: [
          for (int i = 0; i < alerts.take(8).length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.07)
                    : AppTheme.border(context),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: alerts[i].kind == 'pre'
                          ? V5Colors.violet500.withValues(alpha: 0.16)
                          : (isDark
                              ? const Color(0xFF151520)
                              : AppTheme.surface2(context)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: V5VectorIcon(
                      kind: alerts[i].kind == 'day'
                          ? V5IconKind.calendar
                          : V5IconKind.soccerBall,
                      size: 16,
                      color: alerts[i].kind == 'pre'
                          ? V5Colors.violet300
                          : AppTheme.textSecondary(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${alerts[i].home} vs ${alerts[i].away}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFont.primary(
                            fontSize: 13.6,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${MatchAlertService.formatWhen(alerts[i].when)} · ${alerts[i].kind == 'day' ? 'Resumen matutino' : 'Aviso previo'}',
                          style: AppFont.primary(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _V5ToggleSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _V5ToggleSwitch({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        onChanged(!value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: V5Motion.springOut,
        width: 46,
        height: 27,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          color: value
              ? V5Colors.violet600
              : (isDark
                  ? const Color(0xFF1D1D28)
                  : AppColors.lightBorder2),
          border: Border.all(
            color: value
                ? V5Colors.violet400
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.12)
                    : AppTheme.border(context)),
          ),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          curve: V5Motion.springOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 19,
            height: 19,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _V5PrimaryButton extends StatelessWidget {
  final String label;
  final V5IconKind icon;
  final bool loading;
  final VoidCallback onTap;

  const _V5PrimaryButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return ApplePressable(
      scaleDownFactor: 0.97,
      borderRadius: BorderRadius.circular(13),
      onTap: loading ? null : onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isDark ? V5Colors.white : AppTheme.accent(context),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              V5Spinner(
                size: 15,
                color: isDark ? V5Colors.ctaText : Colors.white,
              )
            else
              V5VectorIcon(
                kind: icon,
                size: 15.5,
                strokeWidth: 2.1,
                color: isDark ? V5Colors.ctaText : Colors.white,
              ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? V5Colors.ctaText : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V5SecondaryButton extends StatelessWidget {
  final String label;
  final V5IconKind icon;
  final VoidCallback onTap;

  const _V5SecondaryButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return ApplePressable(
      scaleDownFactor: 0.97,
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF14141E)
              : AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.11)
                : AppTheme.border(context),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            V5VectorIcon(
              kind: icon,
              size: 15,
              color: isDark ? V5Colors.violet300 : AppTheme.accent(context),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 13.2,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
