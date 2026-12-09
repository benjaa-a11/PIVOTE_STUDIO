import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';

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

  void _showRequestAccountRemovalInfo() {
    AppDialogs.showAlert(
      context: context,
      title: 'Baja de cuenta privada',
      message:
          'Al ser una app con acceso privado administrado, la baja definitiva de cuentas se gestiona directamente con el administrador.',
      type: AppDialogType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    final maxDevices = user?.maxDispositivos ?? 1;
    final linked = user?.effectiveDevices.length ?? 0;

    return PvPage(
      title: 'Privacidad y seguridad',
      children: [
        PvGroup(
          title: 'Privacidad',
          items: [
            PvItem(
              icon: Icons.history_rounded,
              title: 'Guardar historial',
              subtitle: 'Registrar los canales que reproducís',
              switchValue: _saveHistory,
              onSwitch: (v) => _updatePref('privacy_save_history', v),
            ),
            PvItem(
              icon: Icons.visibility_off_outlined,
              title: 'Perfil privado',
              subtitle: 'Solo vos ves tus favoritos',
              switchValue: _privateProfile,
              onSwitch: (v) => _updatePref('privacy_private_profile', v),
            ),
          ],
        ),
        PvGroup(
          title: 'Seguridad',
          items: [
            PvItem(
              icon: Icons.lock_outline_rounded,
              title: 'Cambiar contraseña',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(
                  const EditProfileScreen(focusPassword: true),
                ),
              ),
            ),
            PvItem(
              icon: Icons.devices_rounded,
              title: 'Dispositivos autorizados',
              value: '$linked / $maxDevices',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const DevicesScreen()),
              ),
            ),
          ],
        ),
        PvButton(
          label: 'Solicitar baja de cuenta',
          tone: PvTone.ghost,
          onTap: _showRequestAccountRemovalInfo,
        ),
      ],
    );
  }
}

/// Pantalla "Dispositivos" del HTML: cupo en uso y dispositivo actual.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({super.key});

  IconData _platformIcon(String? platform) {
    switch ((platform ?? '').toLowerCase()) {
      case 'android':
        return Icons.phone_android_rounded;
      case 'ios':
        return Icons.phone_iphone_rounded;
      case 'windows':
      case 'macos':
      case 'linux':
        return Icons.laptop_mac_rounded;
      default:
        return Icons.devices_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 8);
    final linked = user?.effectiveDevices.length ?? 0;
    final shortId = DeviceIdentityService.shortId(
      currentDevice?.id ?? user?.deviceId,
    );
    final plural = maxDevices == 1 ? '' : 's';

    return PvPage(
      title: 'Dispositivos',
      subtitle: '$linked de $maxDevices dispositivo$plural en uso.',
      children: [
        Row(
          children: [
            for (var i = 0; i < maxDevices; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 8,
                  decoration: BoxDecoration(
                    color: i < linked
                        ? AppTheme.textPrimary(context)
                        : AppTheme.surface3(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        PvGroup(
          title: 'Autorizados',
          items: [
            PvItem(
              icon: _platformIcon(currentDevice?.platform),
              title: currentDevice?.label ?? 'Este dispositivo',
              subtitle: 'ID: $shortId · Vinculado a tu cuenta',
              value: 'Actual',
            ),
          ],
        ),
        PvGroup(
          title: 'Cambio de dispositivo',
          items: [
            PvItem(
              icon: Icons.shield_outlined,
              title: 'Si cambiás de celular',
              subtitle:
                  'Pedí al administrador que resetee tu dispositivo para liberar el cupo.',
              value: '$linked / $maxDevices',
            ),
          ],
        ),
      ],
    );
  }
}