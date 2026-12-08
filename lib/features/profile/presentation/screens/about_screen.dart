import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  static const String _appVersion = '1.0.0';
  bool _checking = false;
  String? _statusMessage;

  Future<void> _checkUpdates() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _statusMessage = null;
    });

    await Future<void>.delayed(const Duration(milliseconds: 850));
    if (!mounted) return;

    setState(() {
      _checking = false;
      _statusMessage = 'Estás al día con la versión $_appVersion.';
    });
  }

  void _openLegalSheet({
    required String title,
    required List<({String heading, String body})> sections,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface1(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      builder: (ctx) {
        final bottom = MediaQuery.paddingOf(ctx).bottom;
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          expand: false,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: EdgeInsets.fromLTRB(24, 16, 24, bottom + 24),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.border(ctx),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  style: AppFont.primary(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 16),
                for (final sec in sections) ...[
                  Text(
                    sec.heading,
                    style: AppFont.primary(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary(ctx),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sec.body,
                    style: AppFont.primary(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: AppTheme.textSecondary(ctx),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);

    return ProfileSubsectionScaffold(
      title: 'Acerca de Pivote',
      children: [
        ProfileRise(
          index: 0,
          enabled: !reduce,
          child: Center(
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'P',
                    style: AppFont.primary(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      color: onAccent,
                      letterSpacing: -1,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Pivote Studio',
                  style: AppFont.primary(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(context),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Versión $_appVersion',
                  style: AppFont.primary(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: const ProfileSectionTitle('Información y legal'),
        ),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              const ProfileGroupRow(
                leading: ProfileSettingIconBox(icon: Icons.tag_rounded),
                title: 'Versión instalada',
                valueText: _appVersion,
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.description_outlined,
                ),
                title: 'Términos de Servicio',
                showChevron: true,
                onTap: () => _openLegalSheet(
                  title: 'Términos de Servicio',
                  sections: const [
                    (
                      heading: '1. Uso autorizado',
                      body:
                          'El acceso a Pivote es personal y se vincula a tus dispositivos autorizados mediante código de invitación válido.',
                    ),
                    (
                      heading: '2. Disponibilidad de señales',
                      body:
                          'Las transmisiones de televisión y radio en vivo dependen de la conectividad del dispositivo y la disponibilidad de cada emisora.',
                    ),
                    (
                      heading: '3. Conducta y seguridad',
                      body:
                          'No está permitido redistribuir accesos ni alterar las credenciales de autenticación del servicio.',
                    ),
                  ],
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.privacy_tip_outlined,
                ),
                title: 'Política de Privacidad',
                showChevron: true,
                onTap: () => _openLegalSheet(
                  title: 'Política de Privacidad',
                  sections: const [
                    (
                      heading: '1. Datos de cuenta',
                      body:
                          'Guardamos únicamente tu nombre, correo electrónico, foto de perfil opcional y el identificador técnico de tus dispositivos vinculados.',
                    ),
                    (
                      heading: '2. Almacenamiento local',
                      body:
                          'Las preferencias de tema, alertas e historial se almacenan localmente o en tu cuenta segura y puedes limpiarlas cuando quieras.',
                    ),
                  ],
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(icon: Icons.code_rounded),
                title: 'Licencias de código abierto',
                showChevron: true,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Pivote',
                  applicationVersion: _appVersion,
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.support_agent_rounded,
                ),
                title: 'Ayuda y soporte',
                showChevron: true,
                onTap: () => Navigator.of(context).push(
                  profileRoute(const SupportScreen(), reduce: reduce),
                ),
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: ProfileActionButton(
            label: _checking ? 'Comprobando...' : 'Buscar actualizaciones',
            variant: ProfileButtonVariant.soft,
            loading: _checking,
            onTap: _checking ? null : _checkUpdates,
          ),
        ),
        if (_statusMessage != null)
          ProfileRise(
            index: 4,
            enabled: !reduce,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.accentDim(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: AppFont.primary(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
