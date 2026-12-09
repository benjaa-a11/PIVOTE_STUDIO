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
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/screens/about_screen.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
import 'package:pivote/features/profile/presentation/screens/appearance_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/screens/notifications_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/privacy_security_screen.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _notificationsEnabled = true;
  String _cacheSize = '...';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait<dynamic>([
        NotificationService.areNotificationsEnabled(),
        CacheManagerService.getFormattedCacheSize(),
      ]);
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = results[0] as bool;
        _cacheSize = results[1] as String;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _notificationsEnabled = false;
          _cacheSize = '0 B';
        });
      }
    }
  }

  Future<void> _pullToRefresh() async {
    try {
      if (!mounted) return;
      await context.read<UserProvider>().refreshUser();
      if (!mounted) return;
      await context.read<SoccerPreferencesProvider>().refreshSystemStatus();
    } catch (_) {}
    await _loadData();
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, AppAnimations.createRoute(page));
    if (mounted) await _loadData();
  }

  Future<void> _copyUid(String uid) async {
    if (uid.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: uid));
    if (!mounted) return;
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    AppNotifications.showSuccess(context, 'ID copiado');
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final radioProvider = context.watch<RadioProvider>();
    final soccerPrefs = context.watch<SoccerPreferencesProvider>();
    final activityService = context.watch<AppActivityService>();
    final favProvider = context.watch<FavoritesProvider>();

    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = user?.effectiveDevices.length ?? 1;

    final membership = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    DateTime? fallbackSince;
    {
      final raw = activityService.getFormattedStartDate().trim();
      final parts = raw.split('/');
      if (parts.length == 3) {
        final d = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final y = int.tryParse(parts[2]);
        if (d != null && m != null && y != null) {
          fallbackSince = DateTime(y, m, d);
        }
      }
      fallbackSince = fallbackSince ?? DateTime.tryParse(raw);
    }
    final DateTime? memberSince = user?.creadoEn ?? fallbackSince;
    final memberSinceText = memberSince != null
        ? MembershipTimeStatus.formatDate(memberSince)
        : activityService.getFormattedStartDate();

    final favTeam = soccerPrefs.prefs.mainTeam;
    final country = soccerPrefs.prefs.country;
    final soccerConfigured = soccerPrefs.prefs.hasTeams || soccerPrefs.prefs.hasNationalTarget || country != null;
    final soccerSubtitle = soccerConfigured
        ? [
            if (favTeam != null) favTeam.displayName,
            if (country != null) country.name,
          ].join(' · ').isNotEmpty
            ? [
                if (favTeam != null) favTeam.displayName,
                if (country != null) country.name,
              ].join(' · ')
            : 'Preferencias configuradas'
        : 'Elegí tu equipo favorito, país y alertas';
    final soccerValue = soccerConfigured ? 'Activo' : 'Configurar';

    final radioFavCount = radioProvider.radios.where((r) => r.isFavorite).length;
    final totalFavorites = favProvider.favoriteIds.length + radioFavCount;

    final displayName =
        (user?.nombre.trim().isNotEmpty == true) ? user!.nombre.trim() : 'Usuario Pivote';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'P';
    final isAdmin = (user?.plan ?? '').toLowerCase() == 'admin';
    final planLabel = user == null
        ? 'Cuenta'
        : (isAdmin ? 'Administrador' : (user.isVip ? 'Miembro VIP' : 'Plan estándar'));

    return PvPage(
      title: 'Mi perfil',
      onRefresh: _pullToRefresh,
      trailing: PvIconButton(
        icon: Icons.verified_user_outlined,
        tooltip: 'Mi cuenta y vigencia',
        onTap: () => _open(const AccountMembershipScreen()),
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PvAvatar(
              size: 86,
              avatarBytes: userProvider.avatarBytes,
              imagePath: userProvider.profileImagePath,
              photoUrl: user?.photoUrl,
              fallbackInitial: initial,
              onTap: () => _open(const EditProfileScreen()),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.56,
                        height: 1.15,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      planLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chip(context, label: membership.compactBadge, dot: true),
                        if (favTeam != null)
                          _chip(
                            context,
                            label: favTeam.displayName,
                            leading: _teamLeading(context, favTeam.logoUrl, null),
                          )
                        else if (country != null)
                          _chip(context, label: ' '.trim())
                        else
                          _chip(context, label: 'Fútbol sin configurar'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                value: '$totalFavorites',
                label: 'Favoritos',
                borderRadius: pvHorizontalRadiusFor(0, 3),
                onTap: () => _open(const FavoritesScreen()),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _StatTile(
                value: '$linkedDevices/$maxDevices',
                label: 'Dispositivos',
                borderRadius: pvHorizontalRadiusFor(1, 3),
                onTap: () => _open(const DevicesScreen()),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _StatTile(
                value: '${activityService.sessionCount}',
                label: 'Sesiones',
                borderRadius: pvHorizontalRadiusFor(2, 3),
                onTap: () => _open(const AccountMembershipScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _MembershipCard(
            status: membership,
            deviceModel: currentDevice?.model,
            linkedDevices: linkedDevices,
            maxDevices: maxDevices,
            onTap: () => _open(const AccountMembershipScreen()),
          ),
        ),
        PvGroup(
          title: 'Cuenta',
          items: [
            PvItem(
              icon: Icons.person_outline_rounded,
              title: 'Editar perfil',
              subtitle: 'Nombre, foto y datos de acceso',
              chevron: true,
              onTap: () => _open(const EditProfileScreen()),
            ),
            PvItem(
              icon: Icons.lock_outline_rounded,
              title: 'Cambiar contraseña',
              chevron: true,
              onTap: () => _open(const EditProfileScreen(focusPassword: true)),
            ),
            PvItem(
              icon: Icons.verified_user_outlined,
              title: 'Estado y acceso de cuenta',
              subtitle: membership.isUnlimited
                  ? 'Acceso permanente · Ficha e ID'
                  : 'Vencimiento y contador exacto',
              value: membership.compactBadge,
              chevron: true,
              onTap: () => _open(const AccountMembershipScreen()),
            ),
            PvItem(
              icon: Icons.devices_rounded,
              title: 'Dispositivos',
              value: '$linkedDevices / $maxDevices',
              chevron: true,
              onTap: () => _open(const DevicesScreen()),
            ),
          ],
        ),
        PvGroup(
          title: 'Preferencias',
          items: [
            PvItem(
              icon: Icons.sports_soccer_rounded,
              title: 'Mis preferencias de fútbol',
              subtitle: soccerSubtitle,
              value: soccerValue,
              chevron: true,
              onTap: () => _open(const SoccerPreferencesScreen()),
            ),
            PvItem(
              icon: Icons.palette_outlined,
              title: 'Tema y apariencia',
              value: themeProvider.themeModeLabel,
              chevron: true,
              onTap: () => _open(const AppearanceSettingsScreen()),
            ),
            PvItem(
              icon: Icons.notifications_none_rounded,
              title: 'Notificaciones',
              subtitle: 'Alertas en vivo y horario silencioso',
              value: _notificationsEnabled ? 'Activas' : 'Pausadas',
              chevron: true,
              onTap: () => _open(const NotificationsSettingsScreen()),
            ),
          ],
        ),
        PvGroup(
          title: 'Sistema',
          items: [
            PvItem(
              icon: Icons.storage_rounded,
              title: 'Almacenamiento',
              subtitle: 'Caché local de logos e imágenes',
              value: _cacheSize,
              chevron: true,
              onTap: () => _open(const StorageManagerScreen()),
            ),
            PvItem(
              icon: Icons.speed_rounded,
              title: 'Diagnóstico de red',
              subtitle: 'Velocidad, latencia y estabilidad',
              chevron: true,
              onTap: () => _open(const DiagnosticsScreen()),
            ),
          ],
        ),
        PvGroup(
          title: 'Información',
          items: [
            PvItem(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacidad y seguridad',
              subtitle: 'Perfil privado y dispositivos',
              chevron: true,
              onTap: () => _open(const PrivacySecurityScreen()),
            ),
            PvItem(
              icon: Icons.support_agent_rounded,
              title: 'Ayuda y soporte',
              subtitle: 'Consultas, renovación y contacto',
              chevron: true,
              onTap: () => _open(const SupportScreen()),
            ),
            PvItem(
              icon: Icons.info_outline_rounded,
              title: 'Acerca de Pivote',
              value: 'v1.0.0',
              chevron: true,
              onTap: () => _open(const AboutScreen()),
            ),
          ],
        ),
        PvButton(
          label: 'Cerrar sesión',
          tone: PvTone.danger,
          icon: Icons.logout_rounded,
          onTap: () => _open(const _LogoutPage()),
        ),
        const SizedBox(height: 18),
        if (user != null && user.uid.isNotEmpty)
          _UidFooter(
            uid: user.uid,
            since: memberSinceText,
            onTap: () => _copyUid(user.uid),
          ),
      ],
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    Widget? leading,
    bool dot = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: AppTheme.textPrimary(context),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (leading != null) ...[
            leading,
            const SizedBox(width: 6),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _teamLeading(BuildContext context, String? logoUrl, String? flag) {
    if (logoUrl != null && logoUrl.isNotEmpty) {
      return SizedBox(
        width: 16,
        height: 16,
        child: CachedNetworkImage(
          imageUrl: logoUrl,
          cacheManager: ImageCacheHelper.logoCacheManager,
          fit: BoxFit.contain,
          errorWidget: (_, __, ___) => Icon(
            Icons.shield_rounded,
            size: 14,
            color: AppTheme.textSecondary(context),
          ),
        ),
      );
    }
    if (flag != null && flag.isNotEmpty) {
      return Text(flag, style: const TextStyle(fontSize: 13));
    }
    return null;
  }
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({
    required this.status,
    required this.deviceModel,
    required this.linkedDevices,
    required this.maxDevices,
    required this.onTap,
  });

  final MembershipTimeStatus status;
  final String? deviceModel;
  final int linkedDevices;
  final int maxDevices;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final danger = AppTheme.danger(context);
    final ink = AppTheme.textPrimary(context);
    final highlight = (status.isExpiringSoon || status.isExpired) ? danger : ink;

    final expirationSubtitle = status.isUnlimited
        ? 'Vigencia ilimitada · Sin fecha de corte'
        : status.expiresAt != null
            ? 'Vence el ${MembershipTimeStatus.formatDateTime(status.expiresAt!)}'
            : 'Vigencia activa';

    final cleanDevice = (deviceModel ?? '').trim();
    final plural = maxDevices == 1 ? '' : 's';

    return PvCard(
      borderRadius: BorderRadius.circular(kPvBig),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.surface1(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(color: highlight, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      status.statusPillLabel,
                      style: AppFont.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: highlight,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                'Ver ficha',
                style: AppFont.primary(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary(context),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.textTertiary(context)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            status.isUnlimited ? 'Acceso sin vencimiento' : '${status.headline} restantes',
            style: AppFont.primary(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.44,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            expirationSubtitle,
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: status.progressFraction),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) => LinearProgressIndicator(
                value: val,
                minHeight: 6,
                backgroundColor: AppTheme.surface1(context),
                valueColor: AlwaysStoppedAnimation<Color>(highlight),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            cleanDevice.isNotEmpty
                ? '$cleanDevice · $linkedDevices/$maxDevices disp. autorizado$plural'
                : '$linkedDevices/$maxDevices dispositivo$plural autorizado$plural',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.borderRadius,
    required this.onTap,
  });

  final String value;
  final String label;
  final BorderRadius borderRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PvCard(
      borderRadius: borderRadius,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.mono(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _UidFooter extends StatelessWidget {
  const _UidFooter({required this.uid, required this.since, required this.onTap});

  final String uid;
  final String since;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.fingerprint_rounded, size: 14, color: AppTheme.textTertiary(context)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'ID: ${MembershipTimeStatus.shortUid(uid)} · Miembro desde $since',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFont.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textTertiary(context),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.copy_rounded, size: 12, color: AppTheme.textTertiary(context)),
          ],
        ),
      ),
    );
  }
}

class _LogoutPage extends StatefulWidget {
  const _LogoutPage();

  @override
  State<_LogoutPage> createState() => _LogoutPageState();
}

class _LogoutPageState extends State<_LogoutPage> {
  bool _busy = false;

  Future<void> _logout() async {
    if (_busy) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _busy = true);

    final userProvider = context.read<UserProvider>();
    final channelProvider = context.read<ChannelProvider>();
    final radioProvider = context.read<RadioProvider>();
    final soccerProvider = context.read<SoccerProvider>();
    final soccerPrefsProvider = context.read<SoccerPreferencesProvider>();
    final favProvider = context.read<FavoritesProvider>();
    final activityService = context.read<AppActivityService>();

    try {
      await AuthService.logout();
      AppRemoteConfigService.clear();
      SoccerService.resetPrefetch();
      channelProvider.clearOnLogout();
      radioProvider.clearOnLogout();
      soccerProvider.clearOnLogout();
      await soccerPrefsProvider.clearOnLogout();
      favProvider.clearLocalFavorites();
      await activityService.onUserLogout();
      await userProvider.clearUser();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        AppNotifications.showError(context, AuthService.getErrorMessage(e));
      }
      return;
    }

    if (!mounted) return;
    AppNotifications.showInfo(context, 'Sesión cerrada correctamente');
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return PvPage(
      title: 'Cerrar sesión',
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 26),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.textPrimary(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.logout_rounded,
                  size: 34,
                  color: AppTheme.surface1(context),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '¿Cerrar sesión?',
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Tu cuenta permanecerá guardada y podrás volver a entrar cuando quieras.',
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  height: 1.55,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
        PvButton(
          label: 'Cerrar sesión',
          icon: Icons.logout_rounded,
          loading: _busy,
          onTap: _logout,
        ),
        const SizedBox(height: 8),
        PvButton(
          label: 'Cancelar',
          tone: PvTone.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}









