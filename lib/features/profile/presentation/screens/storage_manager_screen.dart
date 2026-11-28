import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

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
    final options = [
      ('Alta', 'Máxima nitidez disponible'),
      ('Media', 'Balance entre calidad y datos'),
      ('Baja', 'Ahorro máximo de espacio'),
    ];

    final chosen = await showV5ProfileSheet<String>(
      context: context,
      title: 'Calidad de descarga',
      subtitle: 'Elegí la calidad predeterminada para caché y recursos',
      v5Icon: V5IconKind.sliders,
      builder: (ctx) {
        final pal = ProfilePalette.of(ctx);
        return ProfileGroupCard(
          children: [
            for (final (label, desc) in options)
              ProfileGroupRow(
                title: label,
                subtitle: desc,
                trailing: _downloadQuality == label
                    ? Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: pal.accentSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: pal.accent.withValues(alpha: 0.40),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: V5VectorIcon(
                          kind: V5IconKind.check,
                          size: 13,
                          strokeWidth: 2.2,
                          color: pal.accent,
                        ),
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, label),
              ),
          ],
        );
      },
    );

    if (chosen != null && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('storage_download_quality', chosen);
      if (mounted) setState(() => _downloadQuality = chosen);
    }
  }

  Future<void> _handleClearCache() async {
    final confirmed = await showV5ConfirmSheet(
      context: context,
      title: '¿Limpiar caché?',
      message:
          'Se liberará el espacio temporal de imágenes y búfer de reproducción sin borrar tu cuenta ni favoritos.',
      confirmLabel: 'Limpiar caché',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      v5Icon: V5IconKind.trash,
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

  Widget _buildSegmentDot(Color color) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final segColor1 = pal.accent;
    final segColor2 = pal.accent.withValues(alpha: 0.48);
    final segColor3 = pal.muted;

    final totalFormatted =
        (_stats['formattedTotalSize'] as String?) ?? '0 B';
    final imageFormatted =
        (_stats['formattedImageSize'] as String?) ?? '0 B';
    final appCacheFormatted =
        (_stats['formattedAppCacheSize'] as String?) ?? '0 B';
    final prefsFormatted =
        (_stats['formattedPrefsSize'] as String?) ?? '0 B';

    final imgBytes = (_stats['imageCacheSize'] as int?) ?? 0;
    final appBytes = (_stats['appCacheSize'] as int?) ?? 0;
    final prefBytes = (_stats['preferencesSize'] as int?) ?? 0;
    final totalBytes = imgBytes + appBytes + prefBytes;

    final double seg1 = totalBytes == 0
        ? 0.025
        : ((imgBytes / (64 * 1024 * 1024)).clamp(0.05, 0.28));
    final double seg2 = totalBytes == 0
        ? 0.015
        : ((appBytes / (64 * 1024 * 1024)).clamp(0.035, 0.22));
    final double seg3 = totalBytes == 0
        ? 0.01
        : ((prefBytes / (64 * 1024 * 1024)).clamp(0.02, 0.12));

    return ProfileSubsectionScaffold(
      title: 'Almacenamiento',
      subtitle: 'Caché local de logos, imágenes y recursos',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: ProfileGroupCard(
            highlighted: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          totalFormatted,
                          style: V5Typography.mono(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.7,
                            color: pal.text,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'en caché local',
                          style: V5Typography.sans(
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                            color: pal.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 9.5,
                        width: double.infinity,
                        color: pal.cardElevated,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final maxW = constraints.maxWidth;
                            return Row(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  width: maxW * seg1,
                                  height: 9.5,
                                  color: segColor1,
                                ),
                                const SizedBox(width: 2),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  width: maxW * seg2,
                                  height: 9.5,
                                  color: segColor2,
                                ),
                                const SizedBox(width: 2),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  width: maxW * seg3,
                                  height: 9.5,
                                  color: segColor3,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ProfileGroupRow(
                leading: _buildSegmentDot(segColor1),
                title: 'Imágenes y logos',
                valueText: imageFormatted,
              ),
              ProfileGroupRow(
                leading: _buildSegmentDot(segColor2),
                title: 'Caché de aplicación',
                valueText: appCacheFormatted,
              ),
              ProfileGroupRow(
                leading: _buildSegmentDot(segColor3),
                title: 'Preferencias y datos',
                valueText: prefsFormatted,
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Descargas y datos'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    title: 'Solo con Wi-Fi',
                    subtitle: 'Evitá consumir datos móviles al precargar recursos',
                    onTap: () => _toggleWifiOnly(!_wifiOnly),
                    trailing: ProfileSwitch(
                      value: _wifiOnly,
                      onChanged: _toggleWifiOnly,
                    ),
                  ),
                  ProfileGroupRow(
                    title: 'Calidad predeterminada',
                    valueText: _downloadQuality,
                    showChevron: true,
                    onTap: _pickDownloadQuality,
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: ProfileActionButton(
            label: 'Limpiar caché · $totalFormatted',
            variant: ProfileButtonVariant.soft,
            loading: _isCleaning,
            onTap: _handleClearCache,
          ),
        ),
      ],
    );
  }
}
