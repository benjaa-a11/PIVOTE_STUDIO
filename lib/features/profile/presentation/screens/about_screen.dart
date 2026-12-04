import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _openLegal(BuildContext context, V5LegalTab tab) {
    V5LegalModal.show(
      context: context,
      initialTab: tab,
      onAccepted: () {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);

    return ProfileSubsectionScaffold(
      title: 'Acerca de Pivote',
      subtitle: 'Información de la aplicación y documentos legales',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: ProfileGroupCard(
            highlighted: true,
            glowColor: pal.accent,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            children: [
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        boxShadow: pal.isDark
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF2C5BEE)
                                      .withValues(alpha: 0.36),
                                  blurRadius: 26,
                                  spreadRadius: -4,
                                ),
                              ]
                            : null,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(19),
                        child: SvgPicture.asset(
                          'assets/logo.svg',
                          width: 82,
                          height: 82,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Pivote',
                      style: V5Typography.sans(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.55,
                        color: pal.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: pal.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: pal.accent.withValues(alpha: 0.32),
                        ),
                      ),
                      child: Text(
                        'Versión 5.0',
                        style: V5Typography.mono(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                          color: pal.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Televisión en vivo, fútbol y emisoras en una experiencia rápida y privada.',
                      textAlign: TextAlign.center,
                      style: V5Typography.sans(
                        fontSize: 13,
                        height: 1.5,
                        color: pal.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Legal y privacidad'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.fileText,
                      highlight: true,
                    ),
                    title: 'Términos de servicio',
                    subtitle: 'Condiciones de uso, membresía y dispositivos',
                    showChevron: true,
                    onTap: () => _openLegal(context, V5LegalTab.terms),
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.shield,
                    ),
                    title: 'Política de privacidad',
                    subtitle: 'Protección de datos, cifrado e historial',
                    showChevron: true,
                    onTap: () => _openLegal(context, V5LegalTab.privacy),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Text(
              '© 2026 Pivote Studio · Todos los derechos reservados',
              textAlign: TextAlign.center,
              style: V5Typography.sans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: pal.muted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
