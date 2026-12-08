import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  int? _openIndex;

  static const _faqs = <({String q, String a})>[
    (
      q: '¿Por qué un canal tarda en cargar?',
      a: 'Algunos streams verifican la estabilidad inicial antes de iniciar. Si notas cortes, realiza una prueba en Diagnóstico de red.',
    ),
    (
      q: '¿Cómo funciona la radio en segundo plano?',
      a: 'Al bloquear o apagar la pantalla mientras escuchas una emisora, el audio continúa activo automáticamente desde los controles del sistema.',
    ),
    (
      q: '¿En cuántos dispositivos puedo usar mi cuenta?',
      a: 'Puedes gestionar tus dispositivos activos desde Dispositivos y privacidad según el límite asignado a tu código de acceso.',
    ),
    (
      q: '¿Cómo libero espacio sin borrar mis ajustes?',
      a: 'Entra en Almacenamiento y pulsa Limpiar caché: solo se eliminan imágenes y archivos temporales de reproducción.',
    ),
    (
      q: '¿Cómo activo alertas de mis equipos favoritos?',
      a: 'En Preferencias de fútbol selecciona tus ligas y clubes, y activa las alertas en Notificaciones.',
    ),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String url, String fallbackMsg) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      showProfileToast(context, fallbackMsg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final qLower = _query.trim().toLowerCase();
    final filtered = <int>[
      for (int i = 0; i < _faqs.length; i++)
        if (qLower.isEmpty ||
            _faqs[i].q.toLowerCase().contains(qLower) ||
            _faqs[i].a.toLowerCase().contains(qLower))
          i,
    ];

    return ProfileSubsectionScaffold(
      title: 'Ayuda y soporte',
      subtitle: 'Encuentra respuestas rápidas o contacta con el equipo de Pivote.',
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: ProfilePillField(
            controller: _searchCtrl,
            placeholder: 'Buscar en preguntas frecuentes...',
            textInputAction: TextInputAction.search,
            leading: Icon(
              Icons.search_rounded,
              size: 20,
              color: AppTheme.textTertiary(context),
            ),
            trailing: _query.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppTheme.textTertiary(context),
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {
                        _query = '';
                        _openIndex = null;
                      });
                    },
                  )
                : null,
            onChanged: (value) {
              setState(() {
                _query = value;
                _openIndex = null;
              });
            },
          ),
        ),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: const ProfileSectionTitle('Preguntas frecuentes'),
        ),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: filtered.isEmpty
              ? const ProfileGroupCard(
                  children: [
                    ProfileGroupRow(
                      leading: ProfileSettingIconBox(
                        icon: Icons.search_off_rounded,
                      ),
                      title: 'Sin resultados',
                      subtitle:
                          'Prueba con otras palabras como caché, radio o red.',
                    ),
                  ],
                )
              : Column(
                  children: [
                    for (int idx = 0; idx < filtered.length; idx++) ...[
                      if (idx > 0) const SizedBox(height: 4),
                      _FaqAccordionItem(
                        question: _faqs[filtered[idx]].q,
                        answer: _faqs[filtered[idx]].a,
                        expanded: _openIndex == filtered[idx],
                        isFirst: idx == 0,
                        isLast: idx == filtered.length - 1,
                        onTap: () {
                          final target = filtered[idx];
                          setState(() {
                            _openIndex = _openIndex == target ? null : target;
                          });
                        },
                      ),
                    ],
                  ],
                ),
        ),
        ProfileRise(
          index: 4,
          enabled: !reduce,
          child: const ProfileSectionTitle('Contacto'),
        ),
        ProfileRise(
          index: 5,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.mail_outline_rounded,
                ),
                title: 'Correo de soporte',
                subtitle: 'soporte@pivote.com',
                showChevron: true,
                onTap: () => _openUrl(
                  'mailto:soporte@pivote.com',
                  'No se pudo abrir la app de correo.',
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.send_rounded,
                ),
                title: 'Telegram oficial',
                subtitle: '@pivote_support',
                showChevron: true,
                onTap: () => _openUrl(
                  'https://t.me/pivote_support',
                  'No se pudo abrir Telegram.',
                ),
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 6,
          enabled: !reduce,
          child: const ProfileSectionTitle('Herramientas rápidas'),
        ),
        ProfileRise(
          index: 7,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.speed_rounded,
                ),
                title: 'Diagnóstico de red',
                subtitle: 'Comprobar velocidad y latencia en vivo',
                showChevron: true,
                onTap: () => Navigator.of(context).push(
                  profileRoute(const DiagnosticsScreen(), reduce: reduce),
                ),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.storage_rounded,
                ),
                title: 'Almacenamiento',
                subtitle: 'Revisar caché y espacio usado',
                showChevron: true,
                onTap: () => Navigator.of(context).push(
                  profileRoute(const StorageManagerScreen(), reduce: reduce),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FaqAccordionItem extends StatelessWidget {
  final String question;
  final String answer;
  final bool expanded;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  const _FaqAccordionItem({
    required this.question,
    required this.answer,
    required this.expanded,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pos = isFirst && isLast
        ? ProfileRowPosition.only
        : isFirst
            ? ProfileRowPosition.first
            : isLast
                ? ProfileRowPosition.last
                : ProfileRowPosition.middle;
    final radius = profileGroupItemRadius(pos);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: kProfileRiseCurve,
        decoration: BoxDecoration(
          color: expanded
              ? AppTheme.surface4(context)
              : AppTheme.surface3(context),
          borderRadius: radius,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    question,
                    style: AppFont.primary(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary(context),
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: kProfileRiseCurve,
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: kProfileRiseCurve,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10, right: 8),
                      child: Text(
                        answer,
                        style: AppFont.primary(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textSecondary(context),
                          height: 1.48,
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ],
        ),
      ),
    );
  }
}
