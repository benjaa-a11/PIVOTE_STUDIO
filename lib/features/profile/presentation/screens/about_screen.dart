import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _showLegalModal(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    AppDialogs.showModal<void>(
      context: context,
      child: Builder(
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PivoteSheetHeader(
                  title: title,
                  icon: Icons.description_outlined,
                ),
                const SizedBox(height: 14),
                Text(
                  body,
                  style: AppFont.primary(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    height: 1.55,
                    color: AppTheme.textSecondary(ctx),
                  ),
                ),
                const SizedBox(height: 18),
                PvButton(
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

  @override
  Widget build(BuildContext context) {
    return PvPage(
      title: 'Acerca de',
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 24),
          child: Column(
            children: [
              Container(
                width: 96,
                height: 96,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.surface3(context),
                  borderRadius: BorderRadius.circular(32),
                ),
                child: SvgPicture.asset('assets/logo.svg', fit: BoxFit.contain),
              ),
              const SizedBox(height: 18),
              Text(
                'Pivote',
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'TV y deportes en vivo, en un solo lugar.',
                textAlign: TextAlign.center,
                style: AppFont.primary(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
        PvGroup(
          items: [
            const PvItem(title: 'Versión', value: '1.0.0 (build 1)'),
            const PvItem(title: 'Titular', value: 'Pivote Studio'),
            PvItem(
              title: 'Licencias',
              value: 'Código abierto',
              chevron: true,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Pivote',
                applicationVersion: '1.0.0 (build 1)',
                applicationLegalese: '© 2026 Pivote Studio',
              ),
            ),
          ],
        ),
        PvGroup(
          title: 'Legal y ayuda',
          items: [
            PvItem(
              icon: Icons.gavel_rounded,
              title: 'Términos y condiciones',
              chevron: true,
              onTap: () => _showLegalModal(
                context,
                title: 'Términos y condiciones',
                body:
                    'El uso de Pivote Studio está sujeto a las normas de uso personal y no comercial. Las señales en vivo, eventos deportivos y emisoras pertenecen a sus respectivos titulares.',
              ),
            ),
            PvItem(
              icon: Icons.privacy_tip_outlined,
              title: 'Política de privacidad',
              chevron: true,
              onTap: () => _showLegalModal(
                context,
                title: 'Política de privacidad',
                body:
                    'Pivote Studio protege tus credenciales mediante cifrado de extremo a extremo. No vendemos ni compartimos tus datos personales con terceros.',
              ),
            ),
            PvItem(
              icon: Icons.support_agent_rounded,
              title: 'Ayuda y soporte',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const SupportScreen()),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '© 2026 Pivote Studio',
            textAlign: TextAlign.center,
            style: AppFont.primary(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ),
      ],
    );
  }
}