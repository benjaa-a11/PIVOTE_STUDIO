import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/cache_manager_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';

class StorageManagerScreen extends StatefulWidget {
  const StorageManagerScreen({super.key});

  @override
  State<StorageManagerScreen> createState() => _StorageManagerScreenState();
}

class _StorageManagerScreenState extends State<StorageManagerScreen> {
  bool _loading = true;
  bool _clearing = false;

  int _totalSize = 0;
  int _imageSize = 0;
  int _appCacheSize = 0;
  int _prefsSize = 0;

  String _formattedTotal = '0 B';
  String _formattedImage = '0 B';
  String _formattedAppCache = '0 B';
  String _formattedPrefs = '0 B';

  bool _wifiOnly = true;
  String _quality = 'Automática (adaptativa)';

  static const _qualityOptions = <String>[
    'Automática (adaptativa)',
    'Alta (1080p)',
    'Estándar (720p)',
    'Ahorro de datos',
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadPrefs(), _loadStats()]);
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _wifiOnly = prefs.getBool('storage_wifi_only') ?? true;
      _quality =
          prefs.getString('storage_download_quality') ??
          'Automática (adaptativa)';
    });
  }

  Future<void> _loadStats() async {
    final stats = await CacheManagerService.getCacheStatistics();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _totalSize = (stats['totalSize'] as int?) ?? 0;
      _imageSize = (stats['imageCacheSize'] as int?) ?? 0;
      _appCacheSize = (stats['appCacheSize'] as int?) ?? 0;
      _prefsSize = (stats['preferencesSize'] as int?) ?? 0;
      _formattedTotal = (stats['formattedTotalSize'] as String?) ?? '0 B';
      _formattedImage = (stats['formattedImageSize'] as String?) ?? '0 B';
      _formattedAppCache =
          (stats['formattedAppCacheSize'] as String?) ?? '0 B';
      _formattedPrefs = (stats['formattedPrefsSize'] as String?) ?? '0 B';
    });
  }

  Future<void> _saveWifiOnly(bool value) async {
    setState(() => _wifiOnly = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('storage_wifi_only', value);
  }

  Future<void> _pickQuality() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface1(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      builder: (ctx) {
        final bottom = MediaQuery.paddingOf(ctx).bottom;
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 18, 24, bottom + 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.border(ctx),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Calidad predeterminada',
                  style: AppFont.primary(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                ProfileGroupCard(
                  children: [
                    for (final option in _qualityOptions)
                      ProfileGroupRow(
                        title: option,
                        trailing: _quality == option
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: AppTheme.accent(ctx),
                                size: 22,
                              )
                            : null,
                        onTap: () => Navigator.of(ctx).pop(option),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _quality = selected);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('storage_download_quality', selected);
    }
  }

  Future<void> _clearImages() async {
    setState(() => _clearing = true);
    await CacheManagerService.clearImageCache();
    await _loadStats();
    if (!mounted) return;
    setState(() => _clearing = false);
    showProfileToast(context, 'Caché de imágenes liberada');
  }

  Future<void> _clearAppCache() async {
    setState(() => _clearing = true);
    await CacheManagerService.clearAppCache();
    await _loadStats();
    if (!mounted) return;
    setState(() => _clearing = false);
    showProfileToast(context, 'Caché de aplicación liberada');
  }

  Future<void> _clearAll() async {
    setState(() => _clearing = true);
    await CacheManagerService.clearAllCache(clearHistory: false);
    await _loadStats();
    if (!mounted) return;
    setState(() => _clearing = false);
    showProfileToast(context, 'Caché local optimizada');
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.select<ThemeProvider, bool>(
      (p) => p.reduceAnimations,
    );
    final accent = AppTheme.accent(context);
    final cleanableBytes = _imageSize + _appCacheSize;

    return ProfileSubsectionScaffold(
      title: 'Almacenamiento',
      subtitle: _loading
          ? 'Calculando uso de caché local...'
          : 'Pivote usa $_formattedTotal en caché local',
      onRefresh: _loadStats,
      children: [
        ProfileRise(
          index: 1,
          enabled: !reduce,
          child: _StorageSegmentedBar(
            totalBytes: _totalSize,
            imageBytes: _imageSize,
            appCacheBytes: _appCacheSize,
            prefsBytes: _prefsSize,
          ),
        ),
        const SizedBox(height: 6),
        ProfileRise(
          index: 2,
          enabled: !reduce,
          child: const ProfileSectionTitle('Desglose local'),
        ),
        ProfileRise(
          index: 3,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: _StorageDotBox(color: accent),
                title: 'Imágenes y logos',
                subtitle: _formattedImage,
                trailing: _imageSize > 0
                    ? ProfileMiniPillButton(
                        label: 'Borrar',
                        onTap: _clearing ? () {} : _clearImages,
                      )
                    : null,
              ),
              ProfileGroupRow(
                leading: _StorageDotBox(color: accent.withValues(alpha: 0.6)),
                title: 'Caché de aplicación',
                subtitle: _formattedAppCache,
                trailing: _appCacheSize > 0
                    ? ProfileMiniPillButton(
                        label: 'Borrar',
                        onTap: _clearing ? () {} : _clearAppCache,
                      )
                    : null,
              ),
              ProfileGroupRow(
                leading: _StorageDotBox(color: accent.withValues(alpha: 0.3)),
                title: 'Preferencias y datos',
                subtitle: 'Ajustes guardados en el dispositivo',
                valueText: _formattedPrefs,
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 4,
          enabled: !reduce,
          child: const ProfileSectionTitle('Reproducción y datos'),
        ),
        ProfileRise(
          index: 5,
          enabled: !reduce,
          child: ProfileGroupCard(
            children: [
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(icon: Icons.wifi_rounded),
                title: 'Solo con Wi-Fi',
                subtitle: 'Limitar precarga de alta definición a Wi-Fi',
                trailing: ProfileSwitch(
                  value: _wifiOnly,
                  onChanged: _saveWifiOnly,
                ),
                onTap: () => _saveWifiOnly(!_wifiOnly),
              ),
              ProfileGroupRow(
                leading: const ProfileSettingIconBox(
                  icon: Icons.tune_rounded,
                ),
                title: 'Calidad predeterminada',
                valueText: _quality,
                showChevron: true,
                onTap: _pickQuality,
              ),
            ],
          ),
        ),
        ProfileRise(
          index: 6,
          enabled: !reduce,
          child: ProfileActionButton(
            label: 'Limpiar caché',
            variant: ProfileButtonVariant.soft,
            loading: _clearing,
            enabled: cleanableBytes > 0,
            onTap: cleanableBytes > 0 ? _clearAll : null,
          ),
        ),
      ],
    );
  }
}

class _StorageSegmentedBar extends StatelessWidget {
  final int totalBytes;
  final int imageBytes;
  final int appCacheBytes;
  final int prefsBytes;

  const _StorageSegmentedBar({
    required this.totalBytes,
    required this.imageBytes,
    required this.appCacheBytes,
    required this.prefsBytes,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final segments = <({int flex, Color color})>[
      if (imageBytes > 0)
        (
          flex: math.max(1, ((imageBytes / math.max(totalBytes, 1)) * 100).round()),
          color: accent,
        ),
      if (appCacheBytes > 0)
        (
          flex: math.max(
            1,
            ((appCacheBytes / math.max(totalBytes, 1)) * 100).round(),
          ),
          color: accent.withValues(alpha: 0.6),
        ),
      if (prefsBytes > 0)
        (
          flex: math.max(1, ((prefsBytes / math.max(totalBytes, 1)) * 100).round()),
          color: accent.withValues(alpha: 0.3),
        ),
    ];

    if (segments.isEmpty) {
      return Container(
        height: 16,
        decoration: BoxDecoration(
          color: AppTheme.surface3(context),
          borderRadius: BorderRadius.circular(999),
        ),
      );
    }

    return SizedBox(
      height: 16,
      child: Row(
        children: [
          for (int i = 0; i < segments.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              flex: segments[i].flex,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 380),
                curve: kProfileRiseCurve,
                decoration: BoxDecoration(
                  color: segments[i].color,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(i == 0 ? 999 : 4),
                    right: Radius.circular(i == segments.length - 1 ? 999 : 4),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StorageDotBox extends StatelessWidget {
  final Color color;

  const _StorageDotBox({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.surface1(context),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
