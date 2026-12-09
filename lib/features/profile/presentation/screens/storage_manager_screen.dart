import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class StorageManagerScreen extends StatefulWidget {
  const StorageManagerScreen({super.key});

  @override
  State<StorageManagerScreen> createState() => _StorageManagerScreenState();
}

class _StorageManagerScreenState extends State<StorageManagerScreen> {
  Map<String, dynamic> _stats = {};
  bool _isCleaning = false;
  bool _wifiOnly = true;
  String _downloadQuality = 'Alta';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      CacheManagerService.getCacheStatistics(),
      SharedPreferences.getInstance(),
    ]);
    if (!mounted) return;
    final stats = results[0] as Map<String, dynamic>;
    final prefs = results[1] as SharedPreferences;
    setState(() {
      _stats = stats;
      _wifiOnly = prefs.getBool('storage_wifi_only') ?? true;
      _downloadQuality = prefs.getString('storage_download_quality') ?? 'Alta';
    });
  }

  Future<void> _toggleWifiOnly(bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('storage_wifi_only', val);
    if (mounted) setState(() => _wifiOnly = val);
  }

  Future<void> _pickDownloadQuality() async {
    const options = [
      ('Alta', 'Máxima nitidez disponible'),
      ('Media', 'Balance entre calidad y datos'),
      ('Baja', 'Ahorro máximo de espacio'),
    ];

    final chosen = await AppDialogs.showModal<String>(
      context: context,
      child: Builder(
        builder: (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PivoteSheetHeader(
                  title: 'Calidad de descarga',
                  subtitle: 'Elegí la calidad predeterminada',
                  icon: Icons.high_quality_rounded,
                ),
                const SizedBox(height: 16),
                PvGroup(
                  bottom: 0,
                  items: [
                    for (final (label, desc) in options)
                      PvItem(
                        title: label,
                        subtitle: desc,
                        trailing: _downloadQuality == label
                            ? Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: AppTheme.textPrimary(ctx),
                              )
                            : null,
                        onTap: () => Navigator.pop(ctx, label),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (chosen != null && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('storage_download_quality', chosen);
      if (mounted) setState(() => _downloadQuality = chosen);
    }
  }

  Future<void> _handleClearCache() async {
    final confirmed = await AppDialogs.showConfirm(
      context: context,
      title: '¿Limpiar caché?',
      message:
          'Se liberará el espacio temporal de imágenes y búfer de reproducción.',
      confirmLabel: 'Limpiar caché',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      type: AppDialogType.warning,
    );

    if (confirmed != true || !mounted) return;

    await HapticFeedback.mediumImpact();
    setState(() => _isCleaning = true);
    await Future.delayed(const Duration(milliseconds: 350));

    await CacheManagerService.clearAllCache(clearHistory: false);
    await _loadData();

    if (mounted) {
      setState(() => _isCleaning = false);
      AppNotifications.showSuccess(context, 'Caché limpiada correctamente');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.textPrimary(context);
    final segColor1 = ink;
    final segColor2 = ink.withValues(alpha: 0.5);
    final segColor3 = AppTheme.textTertiary(context);

    final totalFormatted = (_stats['formattedTotalSize'] as String?) ?? '0 B';
    final imageFormatted = (_stats['formattedImageSize'] as String?) ?? '0 B';
    final appCacheFormatted =
        (_stats['formattedAppCacheSize'] as String?) ?? '0 B';
    final prefsFormatted = (_stats['formattedPrefsSize'] as String?) ?? '0 B';

    final imgBytes = (_stats['imageCacheSize'] as int?) ?? 0;
    final appBytes = (_stats['appCacheSize'] as int?) ?? 0;
    final prefBytes = (_stats['preferencesSize'] as int?) ?? 0;
    final totalBytes = imgBytes + appBytes + prefBytes;

    return PvPage(
      title: 'Almacenamiento',
      subtitle: 'Caché local y descargas',
      children: [
        PvCard(
          borderRadius: const BorderRadius.all(Radius.circular(kPvBig)),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: Text(
                      totalFormatted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.mono(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'en caché local',
                    style: AppFont.primary(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: SizedBox(
                  height: 11,
                  width: double.infinity,
                  child: totalBytes == 0
                      ? ColoredBox(color: AppTheme.surface1(context))
                      : Row(
                          children: [
                            if (imgBytes > 0)
                              Expanded(
                                flex: imgBytes,
                                child: ColoredBox(color: segColor1),
                              ),
                            if (appBytes > 0)
                              Expanded(
                                flex: appBytes,
                                child: ColoredBox(color: segColor2),
                              ),
                            if (prefBytes > 0)
                              Expanded(
                                flex: prefBytes,
                                child: ColoredBox(color: segColor3),
                              ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        const SizedBox(height: 24),
        PvGroup(
          items: [
            PvItem(
              leading: _Dot(color: segColor1),
              title: 'Imágenes y logos',
              value: imageFormatted,
            ),
            PvItem(
              leading: _Dot(color: segColor2),
              title: 'Caché de aplicación',
              value: appCacheFormatted,
            ),
            PvItem(
              leading: _Dot(color: segColor3),
              title: 'Preferencias y datos',
              value: prefsFormatted,
            ),
          ],
        ),
        PvGroup(
          title: 'Descargas',
          items: [
            PvItem(
              icon: Icons.wifi_rounded,
              title: 'Solo con Wi-Fi',
              subtitle: 'Evitá consumir datos móviles',
              switchValue: _wifiOnly,
              onSwitch: _toggleWifiOnly,
            ),
            PvItem(
              icon: Icons.high_quality_rounded,
              title: 'Calidad predeterminada',
              value: _downloadQuality,
              chevron: true,
              onTap: _pickDownloadQuality,
            ),
          ],
        ),
        PvButton(
          label: 'Limpiar caché · $totalFormatted',
          tone: PvTone.ghost,
          loading: _isCleaning,
          onTap: _isCleaning ? null : () => _handleClearCache(),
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
    return SizedBox(
      width: 40,
      height: 40,
      child: Center(
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}