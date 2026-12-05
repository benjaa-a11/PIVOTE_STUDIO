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
import 'package:pivote/core/services/user_preferences_sync_service.dart';
import 'package:pivote/core/services/wakelock_service.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/app_typography.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/favorites/data/services/viewing_history_service.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/screens/about_screen.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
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
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  String _cacheSize = '0 B';
  int _historyCount = 0;
  bool _notificationsEnabled = false;
  Timer? _initDeferTimer;
  Timer? _membershipTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Diferir lecturas de disco/red para no competir con el arranque de MainScreen
    _initDeferTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      unawaited(_refreshDynamicState());
      unawaited(
        context.read<UserProvider>().refreshUser().catchError((_) {}),
      );
    });
    // Actualización silenciosa periódica del tiempo restante de suscripción
    _membershipTicker = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refreshDynamicState());
      unawaited(
        context.read<UserProvider>().refreshUser().catchError((_) {}),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _initDeferTimer?.cancel();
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

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, AppAnimations.createRoute(screen));
    if (mounted) {
      unawaited(_refreshDynamicState());
    }
  }

  void _copyUid(String uid) {
    if (uid.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(Clipboard.setData(ClipboardData(text: uid)));
    AppNotifications.showInfo(context, 'ID de cuenta copiado al portapapeles');
  }

  Future<void> _showLogoutSheet(BuildContext context) async {
    final confirmed = await showV5ConfirmSheet(
      context: context,
      title: '¿Cerrar sesión?',
      message:
          'Tu cuenta y tus preferencias quedarán guardadas para cuando vuelvas a ingresar.',
      confirmLabel: 'Cerrar sesión',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      icon: Icons.logout_rounded,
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
      final themeProvider = context.read<ThemeProvider>();
      final wakelockService = context.read<WakelockService>();
      final prevUid = AuthService.currentUserId;

      // Subir cualquier preferencia pendiente ANTES de cerrar sesión (mientras el token sigue activo)
      await Future.wait<void>([
        soccerPrefsProvider.flushPendingSync(),
        ViewingHistoryService.flushPendingSync(),
        FollowedMatchesService.flushPendingSync(),
        themeProvider.flushPendingSync(),
        UserPreferencesSyncService.flushNotificationSettings(),
      ]).timeout(const Duration(seconds: 3), onTimeout: () => const <void>[]);

      await AuthService.logout();
      AppRemoteConfigService.clear();
      SoccerService.resetPrefetch();
      channelProvider.clearOnLogout();
      radioProvider.clearOnLogout();
      soccerProvider.clearOnLogout();
      await soccerPrefsProvider.clearOnLogout();
      favProvider.clearLocalFavorites();
      themeProvider.clearUserBinding();
      wakelockService.clearUserBinding();
      await FollowedMatchesService.clearOnLogout();
      await ViewingHistoryService.clearLocalCache(uid: prevUid);
      await UserPreferencesSyncService.clearLocalNotificationSyncState(prevUid);
      await activityService.onUserLogout();
      await userProvider.clearUser();

      if (!context.mounted) return;
      AppNotifications.showInfo(context, 'Sesión cerrada correctamente');
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  String _subscriptionSubtitle(MembershipTimeStatus membership) {
    if (membership.isUnlimited) {
      return 'Acceso continuo · Ficha técnica del plan';
    }
    if (membership.isExpired) {
      return 'Acceso vencido · Ver detalles y renovación';
    }
    if (membership.expiresAt != null) {
      return 'Vence el ${MembershipTimeStatus.formatDate(membership.expiresAt!)} · Ver contador exacto';
    }
    return 'Vigencia, vencimiento y datos del plan';
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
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

    final memberSinceText = membership.createdAt != null
        ? MembershipTimeStatus.formatDate(membership.createdAt!)
        : activityService.getFormattedStartDate();

    final bool subAlert = membership.isExpiringSoon || membership.isExpired;

    final listBody = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            hPad,
            topPadding + 14,
            hPad,
            118,
          ),
          children: [
            // ---------- Encabezado limpio (sin botones duplicados) ----------
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Perfil',
                  style: AppFont.display(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.55,
                    height: 1.12,
                    color: pal.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tu cuenta, suscripción y preferencias',
                  style: V5Typography.sans(
                    fontSize: 13.2,
                    fontWeight: FontWeight.w400,
                    color: pal.muted,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ---------- 1. Tarjeta de Identidad del Usuario ----------
            AppAnimations.staggeredSlideIn(
              index: 0,
              child: ProfileGroupCard(
                highlighted: true,
                glowColor: pal.accent,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
                    child: Row(
                      children: [
                        ProfileAvatarWithRing(
                          size: 68,
                          avatarBytes: userProvider.avatarBytes,
                          imagePath: userProvider.profileImagePath,
                          photoUrl: user?.photoUrl,
                          fallbackInitial: initial,
                          onTap: () => _open(const EditProfileScreen()),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: V5Typography.sans(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.45,
                                  color: pal.text,
                                ),
                              ),
                              if (email.isNotEmpty) ...[
                                const SizedBox(height: 2.5),
                                Text(
                                  email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: V5Typography.sans(
                                    fontSize: 12.6,
                                    fontWeight: FontWeight.w400,
                                    color: pal.muted,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 9),
                              Wrap(
                                spacing: 7,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  ProfilePlanBadge(
                                    isVip: isVip,
                                    plan: user?.plan,
                                  ),
                                  if (soccerPrefs.mainTeam != null ||
                                      soccerPrefs.country != null)
                                    _FavoriteClubPill(
                                      teamName: soccerPrefs.mainTeam?.displayName,
                                      teamLogoUrl: soccerPrefs.mainTeam?.logoUrl,
                                      countryName: soccerPrefs.country?.name,
                                      countryCode: soccerPrefs.country?.code,
                                      onTap: () => _open(
                                        const SoccerPreferencesScreen(),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _HeroQuickCell(
                              icon: Icons.favorite_outline_rounded,
                              value: '$totalFavorites',
                              label: 'Favoritos',
                              onTap: () => _open(const FavoritesScreen()),
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            indent: 6,
                            endIndent: 6,
                            color: pal.divider,
                          ),
                          Expanded(
                            child: _HeroQuickCell(
                              icon: Icons.history_rounded,
                              value: '$_historyCount',
                              label: 'Historial',
                              onTap: () => _open(const HistoryScreen()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ---------- 2. Suscripción (compacta -> abre subsección) ----------
            AppAnimations.staggeredSlideIn(
              index: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ProfileSectionTitle('Suscripción'),
                  ProfileGroupCard(
                    highlighted: subAlert,
                    glowColor: subAlert ? pal.danger : pal.accent,
                    children: [
                      ProfileGroupRow(
                        leading: ProfileSettingIconBox(
                          v5Icon: V5IconKind.clock,
                          highlight: !subAlert,
                          danger: subAlert,
                        ),
                        title: 'Mi suscripción',
                        subtitle: _subscriptionSubtitle(membership),
                        valueText: membership.compactBadge,
                        valueColor: subAlert ? pal.danger : pal.accent,
                        valueBgColor: subAlert ? pal.dangerBg : pal.accentSoft,
                        showChevron: true,
                        onTap: () => _open(const AccountMembershipScreen()),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ---------- 3. Cuenta ----------
            AppAnimations.staggeredSlideIn(
              index: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ProfileSectionTitle('Cuenta'),
                  ProfileGroupCard(
                    children: [
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.user,
                        ),
                        title: 'Editar perfil',
                        subtitle: 'Nombre, foto en la nube y contraseña',
                        showChevron: true,
                        onTap: () => _open(const EditProfileScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.shield,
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

            // ---------- 4. Preferencias ----------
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
                          v5Icon: V5IconKind.soccerBall,
                          highlight: true,
                        ),
                        title: 'Preferencias de fútbol',
                        subtitle: soccerPrefs.isEmpty
                            ? 'Elegí tu equipo favorito, país y alertas'
                            : [
                                if (soccerPrefs.mainTeam != null)
                                  soccerPrefs.mainTeam!.displayName,
                                if (soccerPrefs.country != null)
                                  '${soccerPrefs.country!.name} (${soccerPrefs.country!.code.toUpperCase()})',
                                if (soccerPrefs.teams.isNotEmpty)
                                  '${soccerPrefs.teams.length} seguido${soccerPrefs.teams.length == 1 ? '' : 's'}',
                              ].join(' · '),
                        valueText: soccerPrefsProvider.alertsActive
                            ? (soccerPrefsProvider.upcomingAlerts.isNotEmpty
                                ? '${soccerPrefsProvider.upcomingAlerts.length} avisos'
                                : 'Activas')
                            : (soccerPrefs.isEmpty ? 'Configurar' : 'Ver'),
                        showChevron: true,
                        onTap: () => _open(const SoccerPreferencesScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.sliders,
                        ),
                        title: 'Apariencia',
                        subtitle: 'Tema visual, animaciones y tamaño de texto',
                        valueText: themeProvider.themeModeLabel,
                        showChevron: true,
                        onTap: () => _open(const AppearanceSettingsScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.bell,
                        ),
                        title: 'Notificaciones',
                        subtitle: 'Alertas en vivo y horario silencioso',
                        valueText:
                            _notificationsEnabled ? 'Activas' : 'Pausadas',
                        showChevron: true,
                        onTap: () => _open(const NotificationsSettingsScreen()),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ---------- 5. Sistema y soporte ----------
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
                          svgString: ProfileSvgIcons.storage,
                        ),
                        title: 'Almacenamiento',
                        subtitle: 'Caché local de logos e imágenes',
                        valueText: _cacheSize,
                        showChevron: true,
                        onTap: () => _open(const StorageManagerScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          svgString: ProfileSvgIcons.diagnostics,
                        ),
                        title: 'Diagnóstico de red',
                        subtitle: 'Velocidad, latencia y estabilidad',
                        showChevron: true,
                        onTap: () => _open(const DiagnosticsScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.mail,
                        ),
                        title: 'Ayuda y soporte',
                        subtitle: 'Preguntas frecuentes y contacto directo',
                        showChevron: true,
                        onTap: () => _open(const SupportScreen()),
                      ),
                      ProfileGroupRow(
                        leading: const ProfileSettingIconBox(
                          v5Icon: V5IconKind.infoCircle,
                        ),
                        title: 'Acerca de Pivote',
                        subtitle: 'Términos, privacidad y versión',
                        valueText: 'v5.0',
                        showChevron: true,
                        onTap: () => _open(const AboutScreen()),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ---------- 6. Cerrar sesión + Pie de cuenta ----------
            AppAnimations.staggeredSlideIn(
              index: 5,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ProfileActionButton(
                      label: 'Cerrar sesión',
                      variant: ProfileButtonVariant.danger,
                      leadingIcon: ProfileSvgIcons.svg(
                        ProfileSvgIcons.logout,
                        size: 18,
                        color: pal.danger,
                      ),
                      onTap: () => _showLogoutSheet(context),
                    ),
                  ),
                  const SizedBox(height: 18),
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
                              color: pal.muted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'ID ${MembershipTimeStatus.shortUid(user.uid)} · Miembro desde $memberSinceText',
                              style: V5Typography.mono(
                                fontSize: 10.8,
                                fontWeight: FontWeight.w500,
                                color: pal.muted,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Icon(
                              Icons.copy_rounded,
                              size: 11.5,
                              color: pal.muted,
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
    );

    return Scaffold(
      backgroundColor: pal.bg,
      body: pal.isDark
          ? V5AtmosphereBackdrop(child: listBody)
          : PivoteAmbientBackdrop(child: listBody),
    );
  }
}

class _FavoriteClubPill extends StatelessWidget {
  final String? teamName;
  final String? teamLogoUrl;
  final String? countryName;
  final String? countryCode;
  final VoidCallback onTap;

  const _FavoriteClubPill({
    required this.teamName,
    required this.teamLogoUrl,
    required this.countryName,
    required this.countryCode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final label = (teamName ?? countryName ?? '').trim();
    if (label.isEmpty) return const SizedBox.shrink();

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 4),
        decoration: BoxDecoration(
          color: pal.cardElevated,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: pal.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if ((teamLogoUrl ?? '').isNotEmpty) ...[
              SizedBox(
                width: 14,
                height: 14,
                child: CachedNetworkImage(
                  imageUrl: teamLogoUrl!,
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => V5VectorIcon(
                    kind: V5IconKind.shield,
                    size: 12,
                    color: pal.accent,
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ] else if ((countryCode ?? '').isNotEmpty) ...[
              V5CountryBadge(code: countryCode!, size: 16),
              const SizedBox(width: 5),
            ] else ...[
              V5VectorIcon(
                kind: V5IconKind.soccerBall,
                size: 12,
                color: pal.accent,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: V5Typography.sans(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: pal.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroQuickCell extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final VoidCallback onTap;

  const _HeroQuickCell({
    required this.icon,
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return ApplePressable(
      scaleDownFactor: 0.96,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: pal.accent),
            const SizedBox(width: 8),
            Text(
              value,
              style: V5Typography.mono(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: pal.text,
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V5Typography.sans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: pal.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
