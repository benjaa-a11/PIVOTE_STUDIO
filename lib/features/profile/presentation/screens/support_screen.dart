import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  int? _expandedFaq = 0;

  static const List<({String q, String a})> _faqs = [
    (
      q: '¿Cómo renuevo mi suscripción o amplío el cupo de equipos?',
      a: 'Contactá al equipo de soporte por Telegram o correo indicando el correo electrónico o UID de tu cuenta (podés copiarlo desde Mi suscripción). La acreditación se refleja automáticamente en tu perfil.',
    ),
    (
      q: '¿Qué hago si cambié de dispositivo?',
      a: 'Cada cuenta tiene un límite de dispositivos vinculados por seguridad. Si cambiaste de teléfono, escribinos por soporte para restablecer la vinculación anterior.',
    ),
    (
      q: '¿Cómo guardo mis canales, radios y equipos favoritos?',
      a: 'Tocá el ícono de favorito en cualquier canal o emisora, o configurá tus clubes y alertas en Perfil → Preferencias de fútbol. Todo se sincroniza en tu cuenta.',
    ),
    (
      q: '¿Por qué un canal puede tardar en iniciar o pausarse?',
      a: 'Si notás cortes, verificá la estabilidad de tu conexión Wi-Fi o tocá el botón EN VIVO en el reproductor para volver al borde directo de la señal.',
    ),
  ];

  Future<void> _openContact({
    required String url,
    required String copyFallback,
    required String label,
  }) async {
    unawaited(HapticFeedback.selectionClick());
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    unawaited(Clipboard.setData(ClipboardData(text: copyFallback)));
    if (mounted) {
      AppNotifications.showInfo(context, '$label copiado al portapapeles');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);

    return ProfileSubsectionScaffold(
      title: 'Ayuda y soporte',
      subtitle: 'Respuestas rápidas y canales oficiales de atención',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Preguntas frecuentes', first: true),
              ProfileGroupCard(
                children: [
                  for (int i = 0; i < _faqs.length; i++)
                    _FaqAccordionRow(
                      question: _faqs[i].q,
                      answer: _faqs[i].a,
                      expanded: _expandedFaq == i,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _expandedFaq = _expandedFaq == i ? null : i;
                        });
                      },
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
              const ProfileSectionTitle('Contacto directo'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.mail,
                      highlight: true,
                    ),
                    title: 'Correo de soporte',
                    subtitle: 'Consultas de cuenta y facturación',
                    valueText: 'soporte@pivote.com',
                    showChevron: true,
                    onTap: () => _openContact(
                      url: 'mailto:soporte@pivote.com',
                      copyFallback: 'soporte@pivote.com',
                      label: 'Correo de soporte',
                    ),
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      icon: Icons.send_rounded,
                    ),
                    title: 'Telegram oficial',
                    subtitle: 'Atención rápida y renovaciones',
                    valueText: '@pivote_support',
                    showChevron: true,
                    onTap: () => _openContact(
                      url: 'https://t.me/pivote_support',
                      copyFallback: '@pivote_support',
                      label: 'Usuario de Telegram',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              'Nuestro equipo responde consultas de cuentas activas y renovaciones todos los días.',
              textAlign: TextAlign.center,
              style: V5Typography.sans(
                fontSize: 12.2,
                height: 1.48,
                color: pal.muted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FaqAccordionRow extends StatelessWidget {
  final String question;
  final String answer;
  final bool expanded;
  final VoidCallback onTap;

  const _FaqAccordionRow({
    required this.question,
    required this.answer,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    question,
                    style: V5Typography.sans(
                      fontSize: 14.2,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                      color: expanded ? pal.accent : pal.text,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: V5Motion.springOut,
                  child: V5VectorIcon(
                    kind: V5IconKind.chevronDown,
                    size: 16,
                    strokeWidth: 1.9,
                    color: expanded ? pal.accent : pal.chevron,
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: V5Motion.springOut,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.only(top: 9, right: 16),
                      child: Text(
                        answer,
                        style: V5Typography.sans(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w400,
                          height: 1.52,
                          color: pal.textSecondary,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
