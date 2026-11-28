import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _saveHistory = true;
  bool _privateProfile = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _saveHistory = prefs.getBool('privacy_save_history') ?? true;
      _privateProfile = prefs.getBool('privacy_private_profile') ?? false;
    });
  }

  Future<void> _updatePref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (!mounted) return;
    setState(() {
      if (key == 'privacy_save_history') _saveHistory = value;
      if (key == 'privacy_private_profile') _privateProfile = value;
    });
  }

  void _showConnectedDevicesSheet() {
    final userProvider = context.read<UserProvider>();
    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final maxDevices = user?.maxDispositivos ?? 1;
    final linkedCount = user?.effectiveDevices.length ?? 0;
    final deviceTitle = currentDevice?.label ?? 'Este dispositivo';
    final shortId = DeviceIdentityService.shortId(
      currentDevice?.id ?? user?.deviceId,
    );

    showV5ProfileSheet<void>(
      context: context,
      title: 'Dispositivos autorizados',
      subtitle:
          'Uso actual: $linkedCount / $maxDevices dispositivo${maxDevices == 1 ? '' : 's'} habilitado${maxDevices == 1 ? '' : 's'}',
      v5Icon: V5IconKind.devices,
      builder: (ctx) {
        final pal = ProfilePalette.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ProfileGroupCard(
              children: [
                ProfileGroupRow(
                  leading: const ProfileSettingIconBox(
                    icon: Icons.smartphone_rounded,
                    highlight: true,
                  ),
                  title: deviceTitle,
                  subtitle: 'ID $shortId · Vinculado a tu cuenta',
                  valueText: 'Actual',
                  valueColor: pal.emerald,
                  valueBgColor: pal.emeraldBg,
                ),
                ProfileGroupRow(
                  leading: const ProfileSettingIconBox(
                    v5Icon: V5IconKind.shield,
                  ),
                  title: 'Cambio de dispositivo',
                  subtitle:
                      'Si cambiás de celular, pedile al administrador que restablezca la vinculación.',
                  valueText: '$linkedCount / $maxDevices',
                ),
              ],
            ),
            const SizedBox(height: 4),
            ProfileActionButton(
              label: 'Entendido',
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        );
      },
    );
  }

  void _showRequestAccountRemovalInfo() {
    showV5InfoSheet(
      context: context,
      title: 'Baja de cuenta privada',
      message:
          'Al ser una aplicación con acceso privado administrado, la eliminación definitiva de la cuenta se solicita directamente con el administrador o desde Ayuda y soporte.',
      v5Icon: V5IconKind.shield,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    final maxDevices = user?.maxDispositivos ?? 1;

    return ProfileSubsectionScaffold(
      title: 'Privacidad y dispositivos',
      subtitle: 'Control de historial, contraseña y equipos vinculados',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Privacidad', first: true),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    title: 'Guardar historial',
                    subtitle: 'Registrar los canales que reproducís',
                    onTap: () =>
                        _updatePref('privacy_save_history', !_saveHistory),
                    trailing: ProfileSwitch(
                      value: _saveHistory,
                      onChanged: (v) => _updatePref('privacy_save_history', v),
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Perfil privado',
                    subtitle: 'Mantener tus favoritos ocultos en sesiones compartidas',
                    onTap: () => _updatePref(
                      'privacy_private_profile',
                      !_privateProfile,
                    ),
                    trailing: ProfileSwitch(
                      value: _privateProfile,
                      onChanged: (v) =>
                          _updatePref('privacy_private_profile', v),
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
              const ProfileSectionTitle('Seguridad'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.lock,
                    ),
                    title: 'Cambiar contraseña',
                    subtitle: 'Actualizá tu clave de ingreso',
                    showChevron: true,
                    onTap: () {
                      Navigator.push(
                        context,
                        AppAnimations.createRoute(
                          const EditProfileScreen(focusPassword: true),
                        ),
                      );
                    },
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.devices,
                      highlight: true,
                    ),
                    title: 'Dispositivos autorizados',
                    subtitle: 'Equipos con acceso habilitado a tu cuenta',
                    valueText:
                        '${user?.effectiveDevices.length ?? 0} / $maxDevices',
                    showChevron: true,
                    onTap: _showConnectedDevicesSheet,
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: ProfileActionButton(
            label: 'Solicitar baja de cuenta',
            variant: ProfileButtonVariant.soft,
            onTap: _showRequestAccountRemovalInfo,
          ),
        ),
      ],
    );
  }
}
