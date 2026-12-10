import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
    } else if (mounted) {
      showPvToast(context, 'No se pudo abrir el enlace');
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
          '¿Dónde encuentro mi código de acceso?',
          'Lo ves, enmascarado, en Estado y acceso de cuenta. Puedes mostrarlo o copiarlo desde ahí.',
        ),
        (
          '¿Cuántos dispositivos puedo usar?',
          'Hasta $maxDevices al mismo tiempo. Si necesitas cambiar de equipo, contáctanos para liberar tu cupo.',
        ),
        (
          'La transmisión se corta o se congela',
          'Haz el Diagnóstico de red. Con menos de 8 Mbps conviene acercarte al router o usar otra red.',
        ),
        (
          '¿Cómo guardo mis favoritos?',
          'Toca el ícono de corazón en cualquier canal o radio para sincronizarlo en tu cuenta.',
        ),
        (
          '¿Cómo cambio mi contraseña?',
          'Desde Mi perfil, entra en Cambiar contraseña, ingresa tu clave actual y define una nueva.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final maxDevices = context.select<UserProvider, int>(
      (u) => u.user?.maxDispositivos ?? 1,
    );
    final query = _norm(_search.text.trim());
    final faqs = _faqs(maxDevices)
        .where((f) => query.isEmpty || _norm('${f.$1} ${f.$2}').contains(query))
        .toList();

    return PvPage(
      title: 'Ayuda y soporte',
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: PvField(
            controller: _search,
            hint: 'Buscar en preguntas frecuentes',
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            prefix: Icon(Icons.search_rounded, size: 20, color: p.ink3),
            suffix: _search.text.isNotEmpty
                ? PvPress(
                    scale: 0.9,
                    onTap: () => setState(() => _search.clear()),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(Icons.close_rounded, size: 18, color: p.ink3),
                    ),
                  )
                : null,
          ),
        ),
        if (faqs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No encontramos resultados. Escríbenos y te ayudamos.',
              textAlign: TextAlign.center,
              style: pvFont(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: p.ink2,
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
          title: 'Contacto',
          items: [
            PvItem(
              icon: Icons.mail_outline_rounded,
              title: 'Escribir a soporte',
              subtitle: 'soporte@pivote.com',
              chevron: true,
              onTap: () => _openUrl('mailto:soporte@pivote.com'),
            ),
            PvItem(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Telegram oficial',
              subtitle: '@pivote_support',
              chevron: true,
              onTap: () => _openUrl('https://t.me/pivote_support'),
            ),
          ],
        ),
        PvGroup(
          title: 'Herramientas',
          bottom: 0,
          items: [
            PvItem(
              icon: Icons.wifi_rounded,
              title: 'Diagnóstico de red',
              subtitle: 'Comprobar velocidad y latencia',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                pvRoute(const DiagnosticsScreen(), context: context),
              ),
            ),
            PvItem(
              icon: Icons.storage_rounded,
              title: 'Almacenamiento',
              subtitle: 'Liberar caché de imágenes',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                pvRoute(const StorageManagerScreen(), context: context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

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
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);

    return Material(
      color: p.bg3,
      borderRadius: widget.borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: widget.borderRadius,
        hoverColor: p.bg4,
        highlightColor: p.bg4,
        splashFactory: NoSplash.splashFactory,
        onTap: () => setState(() => _open = !_open),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.question,
                        style: pvFont(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: calm
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: p.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration:
                  calm ? Duration.zero : const Duration(milliseconds: 300),
              curve: kPvRise,
              alignment: Alignment.topCenter,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.answer,
                          style: pvFont(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            height: 1.6,
                            color: p.ink2,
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
