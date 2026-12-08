import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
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
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  String _cacheSize = '0 B';
  bool _notificationsEnabled = false;
  Timer? _membershipTicker;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _refreshDynamicState();
    _membershipTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _membershipTicker?.cancel();
    super.dispose();
  }

  Future<void> _refreshDynamicState() async {
    try {
      final results = await Future.wait<dynamic>([
        CacheManagerService.getFormattedCacheSize(),
        NotificationService.areNotificationsEnabled(),
      ]);
      if (mounted) {
        setState(() {
          _cacheSize = results[0] as String;
          _notificationsEnabled = results[1] as bool;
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
    final reduce = context.read<ThemeProvider>().reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);
    await Navigator.push<void>(context, profileRoute(screen, reduce: reduce));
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

  void _showTermsSheet() {
    AppDialogs.showModal<void>(
      context: context,
      child: Builder(
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PivoteSheetHeader(
                  title: 'Términos de Servicio',
                  subtitle: 'Condiciones de uso de Pivote',
                  icon: Icons.description_outlined,
                ),
                const SizedBox(height: 16),
                Text(
                  'Tu cuenta de Pivote es personal e intransferible. El acceso está sujeto a la vigencia de tu suscripción activa y al límite de dispositivos autorizados en tu plan.',
                  style: AppFont.primary(
                    fontSize: 14.5,
                    height: 1.55,
                    color: AppTheme.textSecondary(ctx),
                  ),
                ),
                ProfileActionButton(
                  label: 'Entendido',
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _performLogout(BuildContext rootContext) async {
    final userProvider = rootContext.read<UserProvider>();
    final channelProvider = rootContext.read<ChannelProvider>();
    final radioProvider = rootContext.read<RadioProvider>();
    final soccerProvider = rootContext.read<SoccerProvider>();
    final soccerPrefsProvider = rootContext.read<SoccerPreferencesProvider>();
    final favProvider = rootContext.read<FavoritesProvider>();
    final activityService = rootContext.read<AppActivityService>();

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

    if (!rootContext.mounted) return;
    AppNotifications.showInfo(rootContext, 'Sesión cerrada correctamente');
    Navigator.of(rootContext).popUntil((route) => route.isFirst);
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

    final reduce = themeProvider.reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);

    if (reduce && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    } else if (!reduce && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    }

    final user = userProvider.user;
    final fullName = [
      if (user?.name.isNotEmpty == true) user!.name,
      if (user?.lastName.isNotEmpty == true) user!.lastName,
    ].join(' ').trim();
    final displayName = fullName.isNotEmpty ? fullName : 'Usuario';
    final email = user?.email ?? '';
    final initial = displayName[0].toUpperCase();

    final radioFavCount =
        radioProvider.radios.where((r) => r.isFavorite).length;
    final totalFavorites = favProvider.favoriteIds.length + radioFavCount;

    final membership = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = user?.effectiveDevices.length ?? 1;

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final surface1 = AppTheme.surface1(context);
    final surface3 = AppTheme.surface3(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isCard = constraints.maxWidth > 540;
          final effTop = isCard ? 16.0 : topInset;
          final heroHeight = effTop + 178.0;
          final sheetTop = heroHeight - 54.0;
          final sheetRadius = isCard ? 54.0 : 46.0;

          final scrollBody = RefreshIndicator(
            color: accent,
            backgroundColor: surface3,
            edgeOffset: effTop + 12,
            onRefresh: _pullToRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: isCard
                      ? math.max(0.0, constraints.maxHeight - 40)
                      : constraints.maxHeight,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: heroHeight,
                      child: ProfileHeroHeader(
                        title: 'Mi perfil',
                        topInset: effTop,
                        isHub: true,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: sheetTop),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: surface1,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(sheetRadius),
                              ),
                            ),
                            padding: EdgeInsets.fromLTRB(
                              24,
                              68,
                              24,
                              math.max(116.0, bottomInset + 102.0),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Identidad (nombre, email y badge)
                                ProfileRise(
                                  index: 0,
                                  enabled: !reduce,
                                  child: Column(
                                    children: [
                                      Text(
                                        displayName,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFont.primary(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.25,
                                          color: AppTheme.textPrimary(context),
                                        ),
                                      ),
                                      if (email.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          email,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppFont.primary(
                                            fontSize: 15,
                                            color:
                                                AppTheme.textSecondary(context),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: surface3,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                AnimatedBuilder(
                                                  animation: _pulseCtrl,
                                                  builder: (context, _) {
                                                    final alpha = reduce
                                                        ? 1.0
                                                        : 0.35 +
                                                            0.65 *
                                                                _pulseCtrl.value;
                                                    return Opacity(
                                                      opacity: alpha,
                                                      child: Container(
                                                        width: 8,
                                                        height: 8,
                                                        decoration:
                                                            BoxDecoration(
                                                          color: accent,
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  membership.isActive
                                                      ? 'Cuenta activa'
                                                      : membership.compactBadge,
                                                  style: AppFont.primary(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: AppTheme.textPrimary(
                                                      context,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          ProfilePlanBadge(
                                            isVip: user?.isVip == true,
                                            plan: user?.plan,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 22),

                                // Estadísticas 3-up segmentadas (.stats)
                                ProfileRise(
                                  index: 1,
                                  enabled: !reduce,
                                  child: _ProfileSegmentedStats(
                                    devicesValue: '$linkedDevices',
                                    daysValue: membership.isUnlimited
                                        ? '∞'
                                        : '${membership.days}',
                                    favoritesValue: '$totalFavorites',
                                    onDevicesTap: () =>
                                        _open(const PrivacySecurityScreen()),
                                    onDaysTap: () =>
                                        _open(const AccountMembershipScreen()),
                                    onFavoritesTap: () =>
                                        _open(const FavoritesScreen()),
                                  ),
                                ),

                                // Cuenta
                                ProfileRise(
                                  index: 2,
                                  enabled: !reduce,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const ProfileSectionTitle('Cuenta'),
                                      ProfileGroupCard(
                                        children: [
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon:
                                                  Icons.person_outline_rounded,
                                            ),
                                            title: 'Editar perfil',
                                            subtitle: email.isNotEmpty
                                                ? email
                                                : 'Nombre y foto de perfil',
                                            showChevron: true,
                                            onTap: () =>
                                                _open(const EditProfileScreen()),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.vpn_key_outlined,
                                            ),
                                            title: 'Cambiar contraseña',
                                            showChevron: true,
                                            onTap: () => _open(
                                              const EditProfileScreen(
                                                focusPassword: true,
                                              ),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon:
                                                  Icons.verified_user_outlined,
                                              highlight: true,
                                            ),
                                            title: 'Estado y acceso de cuenta',
                                            valueText: membership.isActive
                                                ? 'Activo'
                                                : membership.compactBadge,
                                            showChevron: true,
                                            onTap: () => _open(
                                              const AccountMembershipScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.smartphone_rounded,
                                            ),
                                            title: 'Dispositivos',
                                            valueText:
                                                '$linkedDevices de $maxDevices',
                                            showChevron: true,
                                            onTap: () => _open(
                                              const PrivacySecurityScreen(),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // Preferencias
                                ProfileRise(
                                  index: 3,
                                  enabled: !reduce,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const ProfileSectionTitle('Preferencias'),
                                      ProfileGroupCard(
                                        children: [
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.sports_soccer_rounded,
                                              highlight: true,
                                            ),
                                            title: 'Mis preferencias de fútbol',
                                            subtitle: soccerPrefs.isEmpty
                                                ? 'Elegí tu equipo favorito y alertas'
                                                : [
                                                    if (soccerPrefs.mainTeam !=
                                                        null)
                                                      soccerPrefs
                                                          .mainTeam!.displayName,
                                                    if (soccerPrefs.country !=
                                                        null)
                                                      '${soccerPrefs.country!.flag} ${soccerPrefs.country!.name}',
                                                  ].join(' · '),
                                            valueText:
                                                soccerPrefsProvider.alertsActive
                                                    ? 'Activas'
                                                    : null,
                                            showChevron: true,
                                            onTap: () => _open(
                                              const SoccerPreferencesScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.dark_mode_outlined,
                                            ),
                                            title: 'Tema y apariencia',
                                            valueText:
                                                themeProvider.themeModeLabel,
                                            showChevron: true,
                                            onTap: () => _open(
                                              const AppearanceSettingsScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons
                                                  .notifications_none_rounded,
                                            ),
                                            title: 'Notificaciones',
                                            valueText: _notificationsEnabled
                                                ? 'Activadas'
                                                : 'Pausadas',
                                            showChevron: true,
                                            onTap: () => _open(
                                              const NotificationsSettingsScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.bolt_rounded,
                                            ),
                                            title: 'Actividad y rango',
                                            subtitle:
                                                '${activityService.channelsWatched} canales · ${activityService.radiosListened} radios',
                                            valueText: _formatActiveTimeCompact(
                                              activityService
                                                  .totalActiveSeconds,
                                            ),
                                            showChevron: true,
                                            onTap: () =>
                                                _open(const ActivityScreen()),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // Sistema
                                ProfileRise(
                                  index: 4,
                                  enabled: !reduce,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const ProfileSectionTitle('Sistema'),
                                      ProfileGroupCard(
                                        children: [
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.wifi_rounded,
                                            ),
                                            title: 'Diagnóstico de red',
                                            subtitle: 'Velocidad y estabilidad',
                                            showChevron: true,
                                            onTap: () => _open(
                                              const DiagnosticsScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.storage_rounded,
                                            ),
                                            title: 'Almacenamiento',
                                            valueText: _cacheSize,
                                            showChevron: true,
                                            onTap: () => _open(
                                              const StorageManagerScreen(),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // Información
                                ProfileRise(
                                  index: 5,
                                  enabled: !reduce,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const ProfileSectionTitle('Información'),
                                      ProfileGroupCard(
                                        children: [
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.lock_outline_rounded,
                                            ),
                                            title: 'Privacidad',
                                            showChevron: true,
                                            onTap: () => _open(
                                              const PrivacySecurityScreen(),
                                            ),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.description_outlined,
                                            ),
                                            title: 'Términos de Servicio',
                                            showChevron: true,
                                            onTap: _showTermsSheet,
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.help_outline_rounded,
                                            ),
                                            title: 'Ayuda y soporte',
                                            showChevron: true,
                                            onTap: () =>
                                                _open(const SupportScreen()),
                                          ),
                                          ProfileGroupRow(
                                            leading:
                                                const ProfileSettingIconBox(
                                              icon: Icons.info_outline_rounded,
                                            ),
                                            title: 'Acerca de',
                                            valueText: 'v1.0.0',
                                            showChevron: true,
                                            onTap: () =>
                                                _open(const AboutScreen()),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // Botón Cerrar sesión
                                ProfileRise(
                                  index: 6,
                                  enabled: !reduce,
                                  child: ProfileActionButton(
                                    label: 'Cerrar sesión',
                                    variant: ProfileButtonVariant.soft,
                                    leadingIcon: Icon(
                                      Icons.logout_rounded,
                                      size: 20,
                                      color: AppTheme.textPrimary(context),
                                    ),
                                    onTap: () => _open(
                                      _LogoutConfirmScreen(
                                        onConfirmLogout: () =>
                                            _performLogout(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Avatar 112px superpuesto sobre el borde de la hoja
                          Positioned(
                            top: -56,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: SizedBox(
                                width: 112,
                                height: 112,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    ProfileAvatarWithRing(
                                      size: 112,
                                      avatarBytes: userProvider.avatarBytes,
                                      imagePath: userProvider.profileImagePath,
                                      photoUrl: user?.photoUrl,
                                      fallbackInitial: initial,
                                      onTap: () =>
                                          _open(const EditProfileScreen()),
                                    ),
                                    Positioned(
                                      right: -2,
                                      bottom: 2,
                                      child: ProfilePressScale(
                                        pressedScale: 0.9,
                                        onTap: () =>
                                            _open(const EditProfileScreen()),
                                        child: Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: accent,
                                            border: Border.all(
                                              color: surface1,
                                              width: 3,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: onAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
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
          );

          if (!isCard) return scrollBody;

          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(54),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surface1,
                      borderRadius: BorderRadius.circular(54),
                      border: Border.all(color: AppTheme.border(context)),
                    ),
                    child: scrollBody,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileSegmentedStats extends StatelessWidget {
  final String devicesValue;
  final String daysValue;
  final String favoritesValue;
  final VoidCallback onDevicesTap;
  final VoidCallback onDaysTap;
  final VoidCallback onFavoritesTap;

  const _ProfileSegmentedStats({
    required this.devicesValue,
    required this.daysValue,
    required this.favoritesValue,
    required this.onDevicesTap,
    required this.onDaysTap,
    required this.onFavoritesTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatPillCell(
            value: devicesValue,
            label: 'Dispositivos',
            radius: const BorderRadius.only(
              topLeft: Radius.circular(31),
              bottomLeft: Radius.circular(31),
              topRight: Radius.circular(8),
              bottomRight: Radius.circular(8),
            ),
            onTap: onDevicesTap,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _StatPillCell(
            value: daysValue,
            label: 'Días de acceso',
            radius: BorderRadius.circular(8),
            onTap: onDaysTap,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _StatPillCell(
            value: favoritesValue,
            label: 'Favoritos',
            radius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              bottomLeft: Radius.circular(8),
              topRight: Radius.circular(31),
              bottomRight: Radius.circular(31),
            ),
            onTap: onFavoritesTap,
          ),
        ),
      ],
    );
  }
}

class _StatPillCell extends StatefulWidget {
  final String value;
  final String label;
  final BorderRadius radius;
  final VoidCallback onTap;

  const _StatPillCell({
    required this.value,
    required this.label,
    required this.radius,
    required this.onTap,
  });

  @override
  State<_StatPillCell> createState() => _StatPillCellState();
}

class _StatPillCellState extends State<_StatPillCell> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
          decoration: BoxDecoration(
            color: _pressed
                ? AppTheme.surface4(context)
                : AppTheme.surface3(context),
            borderRadius: widget.radius,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 12.2,
                  color: AppTheme.textTertiary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subpantalla de confirmación de cierre de sesión (#s-salir).
class _LogoutConfirmScreen extends StatefulWidget {
  final Future<void> Function() onConfirmLogout;

  const _LogoutConfirmScreen({required this.onConfirmLogout});

  @override
  State<_LogoutConfirmScreen> createState() => _LogoutConfirmScreenState();
}

class _LogoutConfirmScreenState extends State<_LogoutConfirmScreen> {
  bool _closeAllDevices = false;
  bool _loggingOut = false;

  Future<void> _submit() async {
    if (_loggingOut) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _loggingOut = true);
    try {
      await widget.onConfirmLogout();
    } catch (_) {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return ProfileSubsectionScaffold(
      title: 'Cerrar sesión',
      children: [
        ProfileRise(
          index: 0,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.logout_rounded,
                    size: 34,
                    color: onAccent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '¿Cerrar sesión?',
                  textAlign: TextAlign.center,
                  style: AppFont.primary(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    'Tendrás que ingresar tu correo y contraseña de nuevo para ver Pivote en este dispositivo.',
                    textAlign: TextAlign.center,
                    style: AppFont.primary(
                      fontSize: 16,
                      height: 1.55,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ProfileRise(
          index: 1,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.smartphone_rounded,
                ),
                title: 'Cerrar en este dispositivo',
                subtitle: 'Tu cuenta seguirá segura en la nube',
                trailing: ProfileSwitch(
                  value: _closeAllDevices,
                  onChanged: (v) => setState(() => _closeAllDevices = v),
                ),
                onTap: () =>
                    setState(() => _closeAllDevices = !_closeAllDevices),
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 2,
          child: ProfileActionButton(
            label: 'Cerrar sesión',
            loading: _loggingOut,
            leadingIcon: Icon(
              Icons.logout_rounded,
              size: 20,
              color: onAccent,
            ),
            onTap: _submit,
          ),
        ),
        ProfileRise(
          index: 3,
          child: Padding(
            padding: const EdgeInsets.only(top: 0),
            child: ProfileActionButton(
              label: 'Cancelar',
              variant: ProfileButtonVariant.soft,
              onTap: _loggingOut ? null : () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ],
    );
  }
}
