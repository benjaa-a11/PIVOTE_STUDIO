import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class StorageManagerScreen extends StatefulWidget {
  const StorageManagerScreen({super.key});

  @override
  State<StorageManagerScreen> createState() => _StorageManagerScreenState();
}

class _StorageManagerScreenState extends State<StorageManagerScreen> {
  int _imageBytes = 0;
  int _otherCacheBytes = 0;
  int _prefsBytes = 0;
  bool _loading = true;
  String? _busyKey;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final stats = await CacheManagerService.getCacheStatistics();
    if (!mounted) return;
    final img = (stats['imageCacheSize'] as int?) ?? 0;
    final appTotal = (stats['appCacheSize'] as int?) ?? 0;
    final prefs = (stats['preferencesSize'] as int?) ?? 0;
    final other = (appTotal - img).clamp(0, appTotal);

    setState(() {
      _imageBytes = img;
      _otherCacheBytes = other;
      _prefsBytes = prefs;
      _loading = false;
    });
  }

  String _fmt(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _clearCategory(String key) async {
    if (_busyKey != null) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _busyKey = key);

    if (key == 'images') {
      await CacheManagerService.clearImageCache();
    } else if (key == 'app') {
      await CacheManagerService.clearAppCache();
    }

    await _loadData();
    if (!mounted) return;
    setState(() => _busyKey = null);
    showPvToast(context, 'Espacio liberado');
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final total = _imageBytes + _otherCacheBytes + _prefsBytes;
    final safeTotal = total > 0 ? total : 1;

    final segments = <(int bytes, double opacity)>[
      (_imageBytes, 1.0),
      (_otherCacheBytes, 0.6),
      (_prefsBytes, 0.3),
    ];

    return PvPage(
      title: 'Almacenamiento',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 22),
          child: Text.rich(
            TextSpan(
              style: pvFont(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                height: 1.55,
                color: p.ink2,
              ),
              children: [
                const TextSpan(text: 'Pivote usa '),
                TextSpan(
                  text: _loading ? '…' : _fmt(total),
                  style: pvFont(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const TextSpan(text: ' en este dispositivo.'),
              ],
            ),
          ),
        ),
        // .seg del HTML (16px height, gap 3px, radios 8/4)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 16,
              width: double.infinity,
              child: total == 0
                  ? ColoredBox(color: p.bg3)
                  : Row(
                      children: [
                        for (var i = 0; i < segments.length; i++)
                          if (segments[i].$1 > 0) ...[
                            if (i > 0 &&
                                segments
                                    .sublist(0, i)
                                    .any((e) => e.$1 > 0))
                              const SizedBox(width: 3),
                            Expanded(
                              flex: ((segments[i].$1 / safeTotal) * 1000)
                                  .round()
                                  .clamp(1, 1000),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.acc.withValues(alpha: segments[i].$2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                      ],
                    ),
            ),
          ),
        ),
        PvGroup(
          bottom: 0,
          items: [
            PvItem(
              leading: _Dot(color: p.acc),
              title: 'Caché de imágenes',
              subtitle: _fmt(_imageBytes),
              trailing: _imageBytes > 0
                  ? PvPill(
                      label: _busyKey == 'images' ? 'Borrando…' : 'Borrar',
                      onTap: () => _clearCategory('images'),
                    )
                  : null,
            ),
            PvItem(
              leading: _Dot(color: p.acc.withValues(alpha: 0.6)),
              title: 'Caché de aplicación',
              subtitle: _fmt(_otherCacheBytes),
              trailing: _otherCacheBytes > 0
                  ? PvPill(
                      label: _busyKey == 'app' ? 'Borrando…' : 'Borrar',
                      onTap: () => _clearCategory('app'),
                    )
                  : null,
            ),
            PvItem(
              leading: _Dot(color: p.acc.withValues(alpha: 0.3)),
              title: 'Preferencias y datos',
              subtitle: _fmt(_prefsBytes),
            ),
          ],
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
