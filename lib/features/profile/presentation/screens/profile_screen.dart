import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/favorites/data/services/viewing_history_service.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/screens/about_screen.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
import 'package:pivote/features/profile/presentation/screens/activity_screen.dart';
import 'package:pivote/features/profile/presentation/screens/appearance_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/screens/history_screen.dart';
import 'package:pivote/features/profile/presentation/screens/notifications_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/privacy_security_screen.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _cacheSize = '0 B';
  int _historyCount = 0;
  bool _notificationsEnabled = false;
  Timer? _membershipTicker;

  @override
  void initState() {
    super.initState();
    _refreshDynamicState();
    // Mantiene actualizado minuto a minuto el tiempo restante de suscripción
    _membershipTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _membershipTicker?.cancel();
    super.dispose();
  }

  Future<void> _refreshDynamicState() async {
    try {
      final results = await Future.wait<dynamic>([
        CacheManagerService.getFormattedCacheSize(),
        ViewingHistoryService.getTopChannels(),
        NotificationService.areNotificationsEnabled(),
      ]);
      if (mounted) {
        setState(() {
          _cacheSize = results[0] as String;
          _historyCount = (results[1] as List<String>).length;
          _notificationsEnabled = results[2] as bool;
        });
      }
    } catch (_) {}
  }

  Future<void> _pullToRefresh() async {
    unawaited(HapticFeedback.lightImpact());
    await Future.wait<void>([
      context.read<UserProvider>().refreshUser().catchError((_) {}),
      _refreshDynamicState(),
    ]);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, AppAnimations.createRoute(screen));
    if (mounted) {
      unawaited(_refreshDynamicState());
    }
  }

  String _formatActiveTimeCompact(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final mins = (totalSeconds % 3600) ~/ 60;
    if (hours >= 10) return '${hours}h';
    if (hours >= 1) return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    return '${mins.clamp(1, 59)}m';
  }

  void _copyUid(String uid) {
    if (uid.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(Clipboard.setData(ClipboardData(text: uid)));
    AppNotifications.showInfo(context, 'ID de cuenta copiado al portapapeles');
  }

  Future<void> _showLogoutDialog(BuildContext context) async {
    final confirmed = await AppDialogs.showConfirm(
      context: context,
      title: '¿Cerrar sesión?',
      message:
          'Tu cuenta permanecerá guardada y podrás volver a entrar cuando quieras.',
      confirmLabel: 'Salir',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      type: AppDialogType.warning,
    );
    if (confirmed == true) {
      if (!context.mounted) return;
      final userProvider = context.read<UserProvider>();
      final channelProvider = context.read<ChannelProvider>();
      final radioProvider = context.read<RadioProvider>();
      final soccerProvider = context.read<SoccerProvider>();
      final soccerPrefsProvider = context.read<SoccerPreferencesProvider>();
      final favProvider = context.read<FavoritesProvider>();
      final activityService = context.read<AppActivityService>();

      await AuthService.logout();
      AppRemoteConfigService.clear();
      SoccerService.resetPrefetch();
      channelProvider.clearOnLogout();
      radioProvider.clearOnLogout();
      soccerProvider.clearOnLogout();
      await soccerPrefsProvider.clearOnLogout();
      favProvider.clearLocalFavorites();
      await ViewingHistoryService.clearLocalCache();
      await activityService.onUserLogout();
      await userProvider.clearUser();

      if (!context.mounted) return;
      AppNotifications.showInfo(context, 'Sesión cerrada correctamente');
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final userProvider = context.watch<UserProvider>();
    final activityService = context.watch<AppActivityService>();
    final favProvider = context.watch<FavoritesProvider>();
    final radioProvider = context.watch<RadioProvider>();
    final soccerPrefsProvider = context.watch<SoccerPreferencesProvider>();
    final soccerPrefs = soccerPrefsProvider.prefs;

    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final fullName = [
      if (user?.name.isNotEmpty == true) user!.name,
      if (user?.lastName.isNotEmpty == true) user!.lastName,
    ].join(' ').trim();
    final displayName = fullName.isNotEmpty ? fullName : 'Usuario';
    final email = user?.email ?? '';
    final initial = displayName[0].toUpperCase();

    final isVip = user?.isVip == true;
    final radioFavCount =
        radioProvider.radios.where((r) => r.isFavorite).length;
    final totalFavorites = favProvider.favoriteIds.length + radioFavCount;

    final membership = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = user?.effectiveDevices.length ?? 1;

    final topPadding = MediaQuery.paddingOf(context).top;
    final hPad = AppResponsive.horizontalPadding(context);
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);

    final memberSinceText = membership.createdAt != null
        ? MembershipTimeStatus.formatDate(membership.createdAt!)
        : activityService.getFormattedStartDate();

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              color: accent,
              backgroundColor: AppTheme.surface1(context),
              edgeOffset: topPadding + 12,
              onRefresh: _pullToRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  topPadding + 14,
                  hPad,
                  118,
                ),
                children: [
                  // ---------- Header principal unificado ----------
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Perfil',
                              style: AppFont.primary(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.7,
                                height: 1.05,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Tu cuenta, vigencia y preferencias',
                              style: AppFont.primary(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textTertiary(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      PivoteIconButton(
                        icon: Icons.verified_user_outlined,
                        tooltip: 'Mi cuenta y vigencia',
                        onTap: () => _open(const AccountMembershipScreen()),
                      ),
                      const SizedBox(width: 8),
                      PivoteIconButton(
                        icon: Icons.edit_outlined,
                        tooltip: 'Editar perfil',
                        onTap: () => _open(const EditProfileScreen()),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // ---------- 1. Hero de Identidad y Consumo ----------
                  AppAnimations.staggeredSlideIn(
                    index: 0,
                    child: PivoteDiffusedCard(
                      borderRadius: AppRadius.hero,
                      glowColor: accent,
                      secondaryGlowColor: isVip ? accent : null,
                      glowAlignment: const Alignment(-0.85, -0.75),
                      secondaryGlowAlignment: const Alignment(0.9, 0.85),
                      glowOpacity: 1.30,
                      highlighted: isVip,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                            child: Row(
                              children: [
                                ProfileAvatarWithRing(
                                  size: 72,
                                  avatarBytes: userProvider.avatarBytes,
                                  imagePath: userProvider.profileImagePath,
                                  photoUrl: user?.photoUrl,
                                  fallbackInitial: initial,
                                  onTap: () => _open(const EditProfileScreen()),
                                ),
                                const SizedBox(width: 15),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFont.primary(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.45,
                                          color: AppTheme.textPrimary(context),
                                        ),
                                      ),
                                      if (email.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          email,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFont.primary(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color:
                                                AppTheme.textTertiary(context),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 9),
                                      Wrap(
                                        spacing: 7,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          ProfilePlanBadge(
                                            isVip: isVip,
                                            plan: user?.plan,
                                          ),
                                          GestureDetector(
                                            onTap: () {
                                              unawaited(
                                                HapticFeedback.selectionClick(),
                                              );
                                              _open(const ActivityScreen());
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 4.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    AppTheme.surface2(context),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  AppRadius.pill,
                                                ),
                                                border: Border.all(
                                                  color:
                                                      AppTheme.border(context),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    activityService
                                                        .getArgentineRankEmoji(),
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4.5),
                                                  Text(
                                                    activityService
                                                        .getArgentineRank()
                                                        .replaceAll(' ⭐⭐⭐', ''),
                                                    style: AppFont.primary(
                                                      fontSize: 11.2,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppTheme
                                                          .textSecondary(
                                                        context,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (soccerPrefs.mainTeam != null ||
                                              soccerPrefs.country != null)
                                            GestureDetector(
                                              onTap: () {
                                                unawaited(
                                                  HapticFeedback.selectionClick(),
                                                );
                                                _open(
                                                  const SoccerPreferencesScreen(),
                                                );
                                              },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 4.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.accentDim(
                                                    context,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    AppRadius.pill,
                                                  ),
                                                  border: Border.all(
                                                    color: accent.withValues(
                                                      alpha: 0.34,
                                                    ),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    if ((soccerPrefs.mainTeam
                                                                ?.logoUrl ??
                                                            '')
                                                        .isNotEmpty) ...[
                                                      SizedBox(
                                                        width: 14,
                                                        height: 14,
                                                        child:
                                                            CachedNetworkImage(
                                                          imageUrl: soccerPrefs
                                                              .mainTeam!
                                                              .logoUrl!,
                                                          cacheManager:
                                                              ImageCacheHelper
                                                                  .logoCacheManager,
                                                          fit: BoxFit.contain,
                                                          errorWidget:
                                                              (_, __, ___) =>
                                                                  Icon(
                                                            Icons
                                                                .shield_rounded,
                                                            size: 12,
                                                            color: accent,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                    ] else if (soccerPrefs
                                                            .country !=
                                                        null) ...[
                                                      Text(
                                                        soccerPrefs
                                                            .country!.flag,
                                                        style: const TextStyle(
                                                          fontSize: 11.5,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                    ],
                                                    Text(
                                                      soccerPrefs.mainTeam
                                                              ?.displayName ??
                                                          soccerPrefs
                                                              .country!.name,
                                                      style: AppFont.primary(
                                                        fontSize: 11.2,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: accent,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: AppTheme.border(context),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _HeroStatCell(
                                      value: _formatActiveTimeCompact(
                                        activityService.totalActiveSeconds,
                                      ),
                                      label: 'Uso activo',
                                      highlight: true,
                                      onTap: () =>
                                          _open(const ActivityScreen()),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    thickness: 1,
                                    indent: 6,
                                    endIndent: 6,
                                    color: AppTheme.border(context),
                                  ),
                                  Expanded(
                                    child: _HeroStatCell(
                                      value: '$totalFavorites',
                                      label: 'Favoritos',
                                      onTap: () =>
                                          _open(const FavoritesScreen()),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    thickness: 1,
                                    indent: 6,
                                    endIndent: 6,
                                    color: AppTheme.border(context),
                                  ),
                                  Expanded(
                                    child: _HeroStatCell(
                                      value: '$_historyCount',
                                      label: 'Historial',
                                      onTap: () => _open(const HistoryScreen()),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    thickness: 1,
                                    indent: 6,
                                    endIndent: 6,
                                    color: AppTheme.border(context),
                                  ),
                                  Expanded(
                                    child: _HeroStatCell(
                                      value:
                                          '${activityService.sessionCount}',
                                      label: 'Sesiones',
                                      onTap: () =>
                                          _open(const ActivityScreen()),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ---------- 2. Tarjeta en Vivo de Membresía y Tiempo Restante ----------
                  AppAnimations.staggeredSlideIn(
                    index: 1,
                    child: _MembershipOverviewCard(
                      status: membership,
                      deviceModel: currentDevice?.model,
                      linkedDevices: linkedDevices,
                      maxDevices: maxDevices,
                      onTap: () => _open(const AccountMembershipScreen()),
                    ),
                  ),

                  // ---------- Sección 1: Cuenta y suscripción ----------
                  AppAnimations.staggeredSlideIn(
                    index: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ProfileSectionTitle('Cuenta y suscripción'),
                        ProfileGroupCard(
                          children: [
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.verified_user_outlined,
                                highlight: true,
                              ),
                              title: 'Estado de cuenta y vigencia',
                              subtitle: membership.isUnlimited
                                  ? 'Acceso permanente · Ficha técnica e ID'
                                  : 'Vencimiento, contador exacto e ID de usuario',
                              valueText: membership.compactBadge,
                              showChevron: true,
                              onTap: () =>
                                  _open(const AccountMembershipScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.person_outline_rounded,
                              ),
                              title: 'Editar perfil',
                              subtitle: 'Nombre, foto en la nube y contraseña',
                              showChevron: true,
                              onTap: () => _open(const EditProfileScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.shield_outlined,
                              ),
                              title: 'Privacidad y dispositivos',
                              subtitle: currentDevice?.model.isNotEmpty == true
                                  ? 'Vinculado en ${currentDevice!.model}'
                                  : 'Control de sesión y equipos autorizados',
                              valueText: '$linkedDevices / $maxDevices',
                              showChevron: true,
                              onTap: () => _open(const PrivacySecurityScreen()),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ---------- Sección 2: Preferencias ----------
                  AppAnimations.staggeredSlideIn(
                    index: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ProfileSectionTitle('Preferencias'),
                        ProfileGroupCard(
                          children: [
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.sports_soccer_rounded,
                                highlight: true,
                              ),
                              title: 'Mis preferencias de fútbol',
                              subtitle: soccerPrefs.isEmpty
                                  ? 'Elegí tu equipo favorito, país y alertas'
                                  : [
                                      if (soccerPrefs.mainTeam != null)
                                        soccerPrefs.mainTeam!.displayName,
                                      if (soccerPrefs.country != null)
                                        '${soccerPrefs.country!.flag} ${soccerPrefs.country!.name}',
                                      if (soccerPrefs.teams.isNotEmpty)
                                        '${soccerPrefs.teams.length} seguido${soccerPrefs.teams.length == 1 ? '' : 's'}',
                                    ].join(' · '),
                              valueText: soccerPrefsProvider.alertsActive
                                  ? (soccerPrefsProvider
                                          .upcomingAlerts.isNotEmpty
                                      ? '${soccerPrefsProvider.upcomingAlerts.length} avisos'
                                      : 'Activas')
                                  : (soccerPrefs.isEmpty
                                      ? 'Configurar'
                                      : 'Ver'),
                              showChevron: true,
                              onTap: () =>
                                  _open(const SoccerPreferencesScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.palette_outlined,
                              ),
                              title: 'Apariencia',
                              subtitle: 'Tema visual, animaciones y texto',
                              valueText: themeProvider.themeModeLabel,
                              showChevron: true,
                              onTap: () =>
                                  _open(const AppearanceSettingsScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.notifications_none_rounded,
                              ),
                              title: 'Notificaciones',
                              subtitle: 'Alertas en vivo y horario silencioso',
                              valueText: _notificationsEnabled
                                  ? 'Activas'
                                  : 'Pausadas',
                              showChevron: true,
                              onTap: () =>
                                  _open(const NotificationsSettingsScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.bolt_rounded,
                              ),
                              title: 'Actividad y evolución',
                              subtitle:
                                  '${activityService.channelsWatched} canales · ${activityService.radiosListened} radios reproducidas',
                              showChevron: true,
                              onTap: () => _open(const ActivityScreen()),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ---------- Sección 3: Sistema y soporte ----------
                  AppAnimations.staggeredSlideIn(
                    index: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ProfileSectionTitle('Sistema y soporte'),
                        ProfileGroupCard(
                          children: [
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.storage_rounded,
                              ),
                              title: 'Almacenamiento',
                              subtitle: 'Caché local de logos e imágenes',
                              valueText: _cacheSize,
                              showChevron: true,
                              onTap: () => _open(const StorageManagerScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.speed_rounded,
                              ),
                              title: 'Diagnóstico de red',
                              subtitle: 'Velocidad, latencia y estabilidad',
                              showChevron: true,
                              onTap: () => _open(const DiagnosticsScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.support_agent_rounded,
                              ),
                              title: 'Ayuda y soporte',
                              subtitle: 'Consultas, renovación y contacto',
                              showChevron: true,
                              onTap: () => _open(const SupportScreen()),
                            ),
                            ProfileGroupRow(
                              leading: const ProfileSettingIconBox(
                                icon: Icons.info_outline_rounded,
                              ),
                              title: 'Acerca de Pivote',
                              subtitle: 'Términos, privacidad y versión',
                              valueText: 'v1.0.0',
                              showChevron: true,
                              onTap: () => _open(const AboutScreen()),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ---------- Cerrar sesión + Pie informativo ----------
                  AppAnimations.staggeredSlideIn(
                    index: 5,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: ProfileActionButton(
                            label: 'Cerrar sesión',
                            variant: ProfileButtonVariant.danger,
                            leadingIcon: Icon(
                              Icons.logout_rounded,
                              size: 19,
                              color: danger,
                            ),
                            onTap: () => _showLogoutDialog(context),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (user != null && user.uid.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _copyUid(user.uid),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.fingerprint_rounded,
                                    size: 13.5,
                                    color: AppTheme.textTertiary(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'ID: ${MembershipTimeStatus.shortUid(user.uid)} · Miembro desde $memberSinceText',
                                    style: AppFont.mono(
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textTertiary(context),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Icon(
                                    Icons.copy_rounded,
                                    size: 11.5,
                                    color: AppTheme.textTertiary(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MembershipOverviewCard extends StatelessWidget {
  final MembershipTimeStatus status;
  final String? deviceModel;
  final int linkedDevices;
  final int maxDevices;
  final VoidCallback onTap;

  const _MembershipOverviewCard({
    required this.status,
    required this.deviceModel,
    required this.linkedDevices,
    required this.maxDevices,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final statusColor =
        (status.isExpiringSoon || status.isExpired) ? danger : accent;

    final expirationSubtitle = status.isUnlimited
        ? 'Vigencia ilimitada · Sin fecha de corte'
        : status.expiresAt != null
            ? 'Vence el ${MembershipTimeStatus.formatDateTime(status.expiresAt!)}'
            : 'Vigencia activa';

    final cleanDevice = (deviceModel ?? '').trim();

    return PivoteDiffusedCard(
      borderRadius: AppRadius.lg,
      glowColor: statusColor,
      glowAlignment: const Alignment(0.85, -0.85),
      glowOpacity: status.isExpiringSoon ? 1.25 : 0.85,
      highlighted: status.isExpiringSoon,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8.5,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: statusColor == danger
                      ? AppTheme.dangerDim(context)
                      : AppTheme.accentDim(context),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.34),
                  ),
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
                    const SizedBox(width: 5.5),
                    Text(
                      status.statusPillLabel,
                      style: AppFont.mono(
                        fontSize: 9.8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                'Ver ficha',
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: accent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.isUnlimited
                          ? 'Acceso sin vencimiento'
                          : '${status.headline} restantes',
                      style: AppFont.primary(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.45,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      expirationSubtitle,
                      style: AppFont.primary(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: 0.0,
                end: status.progressFraction,
              ),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) {
                return LinearProgressIndicator(
                  value: val,
                  minHeight: 5.5,
                  backgroundColor: AppTheme.surface3(context),
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                );
              },
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Icon(
                Icons.devices_rounded,
                size: 13.5,
                color: AppTheme.textTertiary(context),
              ),
              const SizedBox(width: 5.5),
              Expanded(
                child: Text(
                  cleanDevice.isNotEmpty
                      ? '$cleanDevice · $linkedDevices/$maxDevices disp. autorizado${maxDevices == 1 ? '' : 's'}'
                      : '$linkedDevices/$maxDevices dispositivo${maxDevices == 1 ? '' : 's'} autorizado${maxDevices == 1 ? '' : 's'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStatCell extends StatelessWidget {
  final String value;
  final String label;
  final bool highlight;
  final VoidCallback? onTap;

  const _HeroStatCell({
    required this.value,
    required this.label,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ApplePressable(
      scaleDownFactor: 0.95,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.mono(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: highlight
                    ? AppTheme.accent(context)
                    : AppTheme.textPrimary(context),
              ),
            ),
            const SizedBox(height: 2.5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
