import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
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
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    await AppDialogs.showAlert(
      context: context,
      title: 'Eliminar cuenta',
      message:
          'Por seguridad, la baja definitiva de la cuenta se gestiona directamente con nuestro equipo de soporte en soporte@pivote.com.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final currentId = currentDevice?.id.trim();
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );

    final rawDevices = user?.effectiveDevices ?? const <String>[];
    final devices = <String>[
      if (currentId != null && currentId.isNotEmpty) currentId,
      ...rawDevices
          .map((d) => d.trim())
          .where((d) => d.isNotEmpty && d != currentId),
    ];

    final maxDevices = (user?.maxDispositivos ?? 4).clamp(1, 8);
    final linkedDevices = devices.length.clamp(0, maxDevices);

    return ProfileSubsectionScaffold(
      title: 'Dispositivos y privacidad',
      subtitle: '$linkedDevices de $maxDevices dispositivos en uso',
      onRefresh: () => userProvider.refreshUser(),
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: _DeviceSlotsBar(
            totalSlots: maxDevices,
            usedSlots: linkedDevices,
          ),
        ),
        const SizedBox(height: 6),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: const ProfileSectionTitle('Dispositivos vinculados'),
        ),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              if (devices.isEmpty)
                const ProfileGroupRow(
                  leading: ProfileSettingIconBox(
                    icon: Icons.smartphone_rounded,
                  ),
                  title: 'Este dispositivo',
                  subtitle: 'Sin sesión de dispositivo registrada aún',
                )
              else
                for (int i = 0; i < devices.length; i++)
                  _DeviceRow(
                    deviceId: devices[i],
                    deviceLabel: currentId != null && devices[i] == currentId
                        ? currentDevice?.label
                        : null,
                    isCurrent: currentId != null && devices[i] == currentId,
                  ),
            ],
          ),
        ),
        ProfileRise(
          index: 4,
          enabled: !reduce,
          child: const ProfileSectionTitle('Privacidad'),
        ),
        ProfileRise(
          index: 5,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.history_toggle_off_rounded,
                ),
                title: 'Guardar historial',
                subtitle: 'Recordar canales y radios reproducidas',
                trailing: ProfileSwitch(
                  value: _saveHistory,
                  onChanged: (value) {
                    setState(() => _saveHistory = value);
                    _updatePref('privacy_save_history', value);
                  },
                ),
                onTap: () {
                  final next = !_saveHistory;
                  setState(() => _saveHistory = next);
                  _updatePref('privacy_save_history', next);
                },
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.visibility_off_outlined,
                ),
                title: 'Perfil privado',
                subtitle: 'Ocultar estadísticas de uso públicas',
                trailing: ProfileSwitch(
                  value: _privateProfile,
                  onChanged: (value) {
                    setState(() => _privateProfile = value);
                    _updatePref('privacy_private_profile', value);
                  },
                ),
                onTap: () {
                  final next = !_privateProfile;
                  setState(() => _privateProfile = next);
                  _updatePref('privacy_private_profile', next);
                },
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.lock_reset_rounded,
                ),
                title: 'Cambiar contraseña',
                subtitle: 'Actualizar credencial de acceso',
                showChevron: true,
                onTap: () {
                  Navigator.of(context).push(
                    profileRoute(
                      const EditProfileScreen(focusPassword: true),
                      reduce: reduce,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 6,
          enabled: !reduce,
          child: ProfileActionButton(
            label: 'Solicitar baja de cuenta',
            variant: ProfileButtonVariant.soft,
            onTap: () => _confirmDeleteAccount(context),
          ),
        ),
      ],
    );
  }
}

class _DeviceSlotsBar extends StatelessWidget {
  final int totalSlots;
  final int usedSlots;

  const _DeviceSlotsBar({
    required this.totalSlots,
    required this.usedSlots,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final inactive = AppTheme.surface3(context);

    return Row(
      children: [
        for (int i = 0; i < totalSlots; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: kProfileRiseCurve,
              height: 12,
              decoration: BoxDecoration(
                color: i < usedSlots ? accent : inactive,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(i == 0 ? 31 : 4),
                  right: Radius.circular(i == totalSlots - 1 ? 31 : 4),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DeviceRow extends StatelessWidget {
  final String deviceId;
  final String? deviceLabel;
  final bool isCurrent;

  const _DeviceRow({
    required this.deviceId,
    this.deviceLabel,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final shortId = DeviceIdentityService.shortId(deviceId);
    final accent = AppTheme.accent(context);
    final displayTitle = isCurrent
        ? (deviceLabel != null && deviceLabel!.trim().isNotEmpty
            ? deviceLabel!.trim()
            : 'Este dispositivo')
        : 'Dispositivo $shortId';

    return ProfileGroupRow(
      leading: ProfileSettingIconBox(
        icon: isCurrent ? Icons.phone_android_rounded : Icons.devices_rounded,
        highlight: isCurrent,
      ),
      title: displayTitle,
      subtitle: 'ID · $shortId',
      trailing: isCurrent
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.accentDim(context),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Actual',
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            )
          : null,
    );
  }
}
