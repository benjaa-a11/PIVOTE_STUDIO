import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/legal_document_screen.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/screens/about_screen.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
import 'package:pivote/features/profile/presentation/screens/appearance_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/change_password_screen.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/screens/notifications_settings_screen.dart';
import 'package:pivote/features/profile/presentation/screens/privacy_security_screen.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _notificationsEnabled = true;
  String _cacheSize = '0 MB';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait<dynamic>([
        NotificationService.areNotificationsEnabled(),
        CacheManagerService.getTotalCacheSize(),
      ]);
      if (!mounted) return;
      final bytes = results[1] as int;
      final mb = (bytes / (1024 * 1024));
      setState(() {
        _notificationsEnabled = results[0] as bool;
        _cacheSize = mb >= 1
            ? '${mb.round()} MB'
            : '${(bytes / 1024).round()} KB';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _notificationsEnabled = false;
          _cacheSize = '0 MB';
        });
      }
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, pvRoute(page, context: context));
    if (mounted) await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final userProvider = context.watch<UserProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final radioProvider = context.watch<RadioProvider>();
    final soccerPrefs = context.watch<SoccerPreferencesProvider>();
    final activityService = context.watch<AppActivityService>();
    final favProvider = context.watch<FavoritesProvider>();

    final user = userProvider.user;
    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = (user?.effectiveDevices.length ?? 0) > 0
        ? user!.effectiveDevices.length
        : 1;

    final membership = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    final firstName = (user?.nombre ?? '').trim();
    final lastName = (user?.apellido ?? '').trim();
    final fullName = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    final displayName = fullName.isNotEmpty ? fullName : 'Usuario Pivote';
    final email = (user?.email ?? '').trim();

    final initials = ((firstName.isNotEmpty ? firstName[0] : '') +
            (lastName.isNotEmpty ? lastName[0] : ''))
        .toUpperCase();
    final fallbackInitial = initials.isEmpty ? 'P' : initials;

    final favTeam = soccerPrefs.prefs.mainTeam;
    final country = soccerPrefs.prefs.country;
    final soccerConfigured = soccerPrefs.prefs.hasTeams ||
        soccerPrefs.prefs.hasNationalTarget ||
        country != null;
    final soccerParts = <String>[
      if (favTeam != null) favTeam.displayName,
      if (country != null && country.name.trim().isNotEmpty) country.name,
    ];
    final soccerSubtitle = soccerConfigured
        ? (soccerParts.isNotEmpty ? soccerParts.join(' · ') : 'Configurado')
        : 'Equipo favorito y país';

    final radioFavCount = radioProvider.radios.where((r) => r.isFavorite).length;
    final totalFavorites = favProvider.favoriteIds.length + radioFavCount;

    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final bottomReserve = isWide ? 104.0 : 96.0;

    final badgeColor = (membership.isExpired || membership.isExpiringSoon)
        ? p.danger
        : p.acc;

    return PvPage(
      title: 'Mi perfil',
      isHub: true,
      bottomExtra: bottomReserve,
      headerOverlay: Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(
          children: [
            // .avw (112x112) + .edb (38x38) con área táctil completa
            SizedBox(
              width: 116,
              height: 114,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: PvAvatar(
                      size: 112,
                      avatarBytes: userProvider.avatarBytes,
                      imagePath: userProvider.profileImagePath,
                      photoUrl: user?.photoUrl,
                      fallbackInitial: fallbackInitial,
                      onTap: () => _open(const EditProfileScreen()),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: PvPress(
                      scale: 0.9,
                      onTap: () => _open(const EditProfileScreen()),
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.acc,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.bg1, width: 3),
                        ),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: p.on,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              displayName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: pvFont(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.24,
                color: p.ink,
              ),
            ),
            if (email.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                email,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: pvFont(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: p.ink2,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: p.bg3,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PvPulseDot(size: 8, color: badgeColor),
                  const SizedBox(width: 8),
                  Text(
                    membership.statusPillLabel,
                    style: pvFont(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      children: [
        // .stats del HTML
        Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: Row(
            children: [
              Expanded(
                child: _StatTile(
                  value: '$linkedDevices',
                  label: 'Dispositivos',
                  borderRadius: pvHorizontalRadiusFor(0, 3),
                  onTap: () => _open(const DevicesScreen()),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StatTile(
                  value: membership.isUnlimited ? '∞' : '${membership.days}',
                  label: 'Días de acceso',
                  borderRadius: pvHorizontalRadiusFor(1, 3),
                  onTap: () => _open(const AccountMembershipScreen()),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StatTile(
                  value: '$totalFavorites',
                  label: 'Favoritos',
                  borderRadius: pvHorizontalRadiusFor(2, 3),
                  onTap: () => _open(const FavoritesScreen()),
                ),
              ),
            ],
          ),
        ),
        PvGroup(
          title: 'Cuenta',
          items: [
            PvItem(
              icon: Icons.person_outline_rounded,
              title: 'Editar perfil',
              subtitle: displayName,
              chevron: true,
              onTap: () => _open(const EditProfileScreen()),
            ),
            PvItem(
              icon: Icons.vpn_key_outlined,
              title: 'Cambiar contraseña',
              chevron: true,
              onTap: () => _open(const ChangePasswordScreen()),
            ),
            PvItem(
              icon: Icons.verified_user_outlined,
              title: 'Estado y acceso de cuenta',
              value: membership.isUnlimited ? 'Activo' : membership.compactBadge,
              chevron: true,
              onTap: () => _open(const AccountMembershipScreen()),
            ),
            PvItem(
              icon: Icons.smartphone_rounded,
              title: 'Dispositivos',
              value: '$linkedDevices de $maxDevices',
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
              title: 'Fútbol y alertas',
              subtitle: soccerSubtitle,
              value: soccerConfigured ? 'Activo' : 'Configurar',
              chevron: true,
              onTap: () => _open(const SoccerPreferencesScreen()),
            ),
            PvItem(
              icon: Icons.dark_mode_outlined,
              title: 'Tema y apariencia',
              value: themeProvider.themeModeLabel,
              chevron: true,
              onTap: () => _open(const AppearanceSettingsScreen()),
            ),
            PvItem(
              icon: Icons.notifications_none_rounded,
              title: 'Notificaciones',
              value: _notificationsEnabled ? 'Activadas' : 'Desactivadas',
              chevron: true,
              onTap: () => _open(const NotificationsSettingsScreen()),
            ),
          ],
        ),
        PvGroup(
          title: 'Sistema',
          items: [
            PvItem(
              icon: Icons.wifi_rounded,
              title: 'Diagnóstico de red',
              subtitle: 'Velocidad y estabilidad',
              chevron: true,
              onTap: () => _open(const DiagnosticsScreen()),
            ),
            PvItem(
              icon: Icons.storage_rounded,
              title: 'Almacenamiento',
              value: _cacheSize,
              chevron: true,
              onTap: () => _open(const StorageManagerScreen()),
            ),
          ],
        ),
        PvGroup(
          title: 'Información',
          items: [
            PvItem(
              icon: Icons.lock_outline_rounded,
              title: 'Privacidad',
              chevron: true,
              onTap: () => _open(LegalDocumentScreen.privacy()),
            ),
            PvItem(
              icon: Icons.description_outlined,
              title: 'Términos de Servicio',
              chevron: true,
              onTap: () => _open(LegalDocumentScreen.terms()),
            ),
            PvItem(
              icon: Icons.help_outline_rounded,
              title: 'Ayuda y soporte',
              chevron: true,
              onTap: () => _open(const SupportScreen()),
            ),
            PvItem(
              icon: Icons.info_outline_rounded,
              title: 'Acerca de',
              value: 'v1.0.0',
              chevron: true,
              onTap: () => _open(const AboutScreen()),
            ),
          ],
        ),
        PvButton(
          label: 'Cerrar sesión',
          tone: PvTone.ghost,
          icon: Icons.logout_rounded,
          marginTop: 0,
          onTap: () => _open(const _LogoutPage()),
        ),
      ],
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
    final p = PvPalette.of(context);
    return PvPress(
      scale: 0.98,
      onTap: onTap,
      child: PvCard(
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
              style: pvFont(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pvFont(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                color: p.ink3,
              ),
            ),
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
        showPvToast(context, AuthService.getErrorMessage(e));
      }
      return;
    }

    if (!mounted) return;
    showPvToast(context, 'Sesión cerrada');
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPage(
      title: 'Cerrar sesión',
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.acc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.logout_rounded,
                  size: 34,
                  color: p.on,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '¿Cerrar sesión?',
                textAlign: TextAlign.center,
                style: pvFont(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  'Tendrás que ingresar tu correo y contraseña de nuevo para ver Pivote en este dispositivo.',
                  textAlign: TextAlign.center,
                  style: pvFont(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    height: 1.55,
                    color: p.ink2,
                  ),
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
        PvButton(
          label: 'Cancelar',
          tone: PvTone.ghost,
          marginTop: 8,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
