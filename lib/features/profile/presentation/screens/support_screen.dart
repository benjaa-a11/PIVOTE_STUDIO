import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/profile/presentation/screens/storage_manager_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String value) async {
    final uri = Uri.parse(value);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n');

  List<(String, String)> _faqs(int maxDevices) => [
        (
          '¿Cómo guardo favoritos?',
          'Tocá el ícono de corazón en cualquier canal o radio para sincronizarlo en tu cuenta.',
        ),
        (
          '¿Por qué hay pausas o buffering?',
          'Hacé el diagnóstico de red o limpiá la caché temporal desde Almacenamiento.',
        ),
        (
          'La transmisión se corta o se congela',
          'Con menos de 8 Mbps conviene acercarte al router o usar otra red.',
        ),
        (
          '¿Cómo cambio el tema visual?',
          'Desde Perfil > Tema y apariencia podés elegir entre Claro, Oscuro o Sistema y ajustar el tamaño del texto.',
        ),
        (
          '¿Cuántos dispositivos puedo usar?',
          'Hasta $maxDevices al mismo tiempo. Si cambiás de celular, pedí al administrador que resetee tu dispositivo.',
        ),
        (
          '¿Dónde veo mi vigencia?',
          'En Perfil, tocá Estado y acceso de cuenta para ver los días restantes y la fecha de vencimiento.',
        ),
        (
          '¿Cómo cambio mi contraseña?',
          'Desde Perfil, tocá Cambiar contraseña, ingresá tu contraseña actual y elegí la nueva.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    final maxDevices = user?.maxDispositivos ?? 1;
    final query = _norm(_search.text.trim());
    final faqs = _faqs(maxDevices)
        .where((f) => query.isEmpty || _norm('${f.$1} ${f.$2}').contains(query))
        .toList();

    return PvPage(
      title: 'Ayuda y soporte',
      children: [
        Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            color: AppTheme.surface3(context),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 20,
                color: AppTheme.textTertiary(context),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  cursorColor: AppTheme.textPrimary(context),
                  style: AppFont.primary(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary(context),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Buscar en preguntas frecuentes',
                    hintStyle: AppFont.primary(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: AppTheme.textTertiary(context),
                    ),
                    isCollapsed: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (faqs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No encontramos resultados. Escribinos y te ayudamos.',
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.5,
                color: AppTheme.textSecondary(context),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < faqs.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: _FaqTile(
                      question: faqs[i].$1,
                      answer: faqs[i].$2,
                      borderRadius: pvRadiusFor(i, faqs.length),
                    ),
                  ),
              ],
            ),
          ),
        PvGroup(
          title: 'Contacto directo',
          items: [
            PvItem(
              icon: Icons.mail_outline_rounded,
              title: 'Correo de soporte',
              value: 'soporte@pivote.com',
              chevron: true,
              onTap: () => _openUrl('mailto:soporte@pivote.com'),
            ),
            PvItem(
              icon: Icons.send_rounded,
              title: 'Telegram oficial',
              value: '@pivote_support',
              chevron: true,
              onTap: () => _openUrl('https://t.me/pivote_support'),
            ),
          ],
        ),
        PvGroup(
          title: 'Herramientas rápidas',
          items: [
            PvItem(
              icon: Icons.speed_rounded,
              title: 'Diagnóstico de red',
              subtitle: 'Comprobar velocidad, ping y calidad sugerida',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const DiagnosticsScreen()),
              ),
            ),
            PvItem(
              icon: Icons.storage_rounded,
              title: 'Gestionar almacenamiento',
              subtitle: 'Liberar caché para optimizar la reproducción',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const StorageManagerScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Pregunta que se despliega, con la flecha que gira (`.fq` del HTML).
class _FaqTile extends StatefulWidget {
  const _FaqTile({
    required this.question,
    required this.answer,
    required this.borderRadius,
  });

  final String question;
  final String answer;
  final BorderRadius borderRadius;

  @override
  State<_FaqTile> createState() => _FaqTileState();
}

class _FaqTileState extends State<_FaqTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface3(context),
      borderRadius: widget.borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: widget.borderRadius,
        highlightColor: AppTheme.surface4(context),
        splashFactory: NoSplash.splashFactory,
        onTap: () => setState(() => _open = !_open),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.question,
                        style: AppFont.primary(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.answer,
                          style: AppFont.primary(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            height: 1.6,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}