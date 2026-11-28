import 'package:flutter/material.dart';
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
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: pal.cardElevated,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: pal.accent.withValues(alpha: 0.34),
                        ),
                        boxShadow: pal.isDark
                            ? [
                                BoxShadow(
                                  color: V5Colors.violet500
                                      .withValues(alpha: 0.28),
                                  blurRadius: 24,
                                  spreadRadius: -4,
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: CustomPaint(
                        size: const Size(34, 34),
                        painter: _AboutRingLogoPainter(
                          color: pal.isDark ? V5Colors.white : pal.accent,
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

class _AboutRingLogoPainter extends CustomPainter {
  final Color color;

  const _AboutRingLogoPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4 * scale
      ..isAntiAlias = true;

    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      8.2 * scale,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _AboutRingLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
