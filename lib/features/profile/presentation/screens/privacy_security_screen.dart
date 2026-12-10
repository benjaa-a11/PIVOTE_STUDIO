import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

/// Pantalla "Dispositivos" fiel al prototipo HTML (`.slots`, `.lead`, lista de dispositivos).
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
    final p = PvPalette.of(context);
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 8);
    final effective = user?.effectiveDevices ?? const <String>[];
    final linked = effective.isEmpty ? 1 : effective.length;
    final calm = pvReduceMotion(context);
    final plural = maxDevices == 1 ? '' : 's';

    final currentId = currentDevice?.id ?? user?.deviceId ?? '';
    final otherIds = effective.where((id) => id != currentId).toList();

    return PvPage(
      title: 'Dispositivos',
      children: [
        // .slots del HTML
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            children: [
              for (var i = 0; i < maxDevices; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration:
                        calm ? Duration.zero : const Duration(milliseconds: 300),
                    height: 8,
                    decoration: BoxDecoration(
                      color: i < linked ? p.acc : p.bg3,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        PvLead('$linked de $maxDevices dispositivo$plural en uso.'),
        PvGroup(
          items: [
            PvItem(
              icon: _platformIcon(currentDevice?.platform),
              title: (currentDevice?.model.isNotEmpty == true)
                  ? currentDevice!.model
                  : 'Este dispositivo',
              subtitle: [
                if (currentDevice?.osVersion.isNotEmpty == true)
                  currentDevice!.osVersion,
                'activo ahora',
              ].join(' · '),
              value: 'Actual',
            ),
            for (var i = 0; i < otherIds.length; i++)
              PvItem(
                icon: Icons.devices_other_rounded,
                title: 'Dispositivo ${i + 2}',
                subtitle: 'ID ${DeviceIdentityService.shortId(otherIds[i])}',
                value: 'Autorizado',
              ),
          ],
        ),
        PvGroup(
          title: 'Cambio de equipo',
          bottom: 0,
          items: [
            PvItem(
              icon: Icons.help_outline_rounded,
              title: '¿Cambiaste de dispositivo?',
              subtitle:
                  'Si necesitas liberar un cupo, escríbenos desde soporte para desvincularlo.',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                pvRoute(const SupportScreen(), context: context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Alias mantenido solo si se navega desde alguna ruta heredada.
class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  @override
  Widget build(BuildContext context) => const DevicesScreen();
}
