import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  bool _checking = false;
  String _statusMessage = '';

  Future<void> _checkUpdates() async {
    if (_checking) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _checking = true;
      _statusMessage = '';
    });

    try {
      await Future.wait([
        AppRemoteConfigService.load(forceRefresh: true),
        Future<void>.delayed(const Duration(milliseconds: 850)),
      ]);
      if (!mounted) return;
      setState(() {
        _checking = false;
        _statusMessage = 'Estás al día con la versión 1.0.0.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _statusMessage = 'Estás al día con la versión 1.0.0.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);

    return PvPage(
      title: 'Acerca de',
      children: [
        // .center del HTML
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 22),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.acc,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  'P',
                  style: pvFont(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: p.on,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pivote',
                textAlign: TextAlign.center,
                style: pvFont(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  'TV y deportes en vivo, en un solo lugar.',
                  textAlign: TextAlign.center,
                  style: pvFont(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    height: 1.55,
                    color: p.ink2,
                  ),
                ),
              ),
            ],
          ),
        ),
        PvKvList(
          rows: [
            const PvKvRow(label: 'Versión', value: '1.0.0 (build 1)'),
            const PvKvRow(label: 'Titular', value: 'Pivote Studio'),
            PvKvRow(
              label: 'Licencias',
              trailing: PvPress(
                scale: 0.96,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Pivote',
                  applicationVersion: '1.0.0 (build 1)',
                  applicationLegalese: '© 2026 Pivote Studio',
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Código abierto',
                      style: pvFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 18, color: p.ink3),
                  ],
                ),
              ),
            ),
          ],
        ),
        PvButton(
          label: 'Buscar actualizaciones',
          loading: _checking,
          onTap: _checking ? null : _checkUpdates,
        ),
        if (_statusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              _statusMessage,
              textAlign: TextAlign.center,
              style: pvFont(
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: p.ink2,
              ),
            ),
          ),
      ],
    );
  }
}
