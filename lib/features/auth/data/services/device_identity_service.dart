import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Identidad estable del dispositivo actual generada con `device_info_plus`.
class DeviceIdentity {
  final String id;
  final List<String> legacyIds;
  final String label;
  final String platform;
  final String model;
  final String osVersion;

  const DeviceIdentity({
    required this.id,
    this.legacyIds = const [],
    required this.label,
    required this.platform,
    required this.model,
    required this.osVersion,
  });

  /// Verdadero si alguno de los IDs válidos de este equipo (actual o legado)
  /// está contenido en [authorizedIds].
  bool isAuthorizedIn(Iterable<String> authorizedIds) {
    final set = authorizedIds.toSet();
    if (set.contains(id)) return true;
    for (final legacy in legacyIds) {
      if (set.contains(legacy)) return true;
    }
    return false;
  }

  Map<String, dynamic> toMetadataMap() {
    return {
      'id': id,
      'label': label,
      'platform': platform,
      'model': model,
      'osVersion': osVersion,
    };
  }
}

/// Servicio para obtener un identificador estable y determinista del dispositivo.
///
/// No depende de un salt volátil en `SharedPreferences` ni de `info.fingerprint`
/// (que cambia con parches OTA), evitando que el mismo equipo genere IDs distintos
/// al reinstalar, borrar caché o actualizar el sistema.
class DeviceIdentityService {
  static const String _legacyInstallSaltKey = 'pivote_device_install_salt_v1';
  static const String _stableFallbackKey = 'pivote_device_stable_fallback_v1';
  static DeviceIdentity? _cached;

  /// Limpia la caché en memoria (útil en tests).
  @visibleForTesting
  static void clearMemoryCache() {
    _cached = null;
  }

  /// Construye el hash determinista de dispositivo a partir de una fuente estable.
  @visibleForTesting
  static String buildDeviceId(String prefix, String fingerprintSource) {
    final hashHex = sha256.convert(utf8.encode(fingerprintSource)).toString();
    return '${prefix}_${hashHex.substring(0, 32)}';
  }

  /// Retorna la identidad del dispositivo actual (cacheada en memoria durante la sesión).
  static Future<DeviceIdentity> getDeviceIdentity() async {
    if (_cached != null) return _cached!;

    final prefs = await SharedPreferences.getInstance();
    final existingLegacySalt = prefs.getString(_legacyInstallSaltKey);
    final plugin = DeviceInfoPlugin();

    String prefix = 'dev';
    String stableSource = '';
    String? legacySource;
    String label = 'Dispositivo desconocido';
    String platform = 'unknown';
    String model = 'Desconocido';
    String osVersion = '';

    try {
      if (kIsWeb) {
        final info = await plugin.webBrowserInfo;
        prefix = 'web';
        platform = 'web';
        final browser = info.browserName.name;
        final webPlatform = info.platform ?? 'Web';
        model = browser;
        osVersion = webPlatform;
        label = '$browser ($webPlatform)';
        // Sin `userAgent` para que las actualizaciones del navegador no cambien el ID.
        stableSource =
            '${info.vendor ?? ''}|$browser|$webPlatform|${info.hardwareConcurrency ?? ''}';
        if (existingLegacySalt != null && existingLegacySalt.isNotEmpty) {
          legacySource =
              '${info.vendor}|${info.userAgent}|${info.hardwareConcurrency}|$existingLegacySalt';
        }
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.android:
            final info = await plugin.androidInfo;
            prefix = 'and';
            platform = 'android';
            final brand = _capitalize(info.brand);
            model = '${brand.isNotEmpty ? '$brand ' : ''}${info.model}'.trim();
            osVersion = 'Android ${info.version.release}';
            label = '$model ($osVersion)';
            // Propiedades de hardware estables de fábrica (no cambian con reinstalación,
            // limpieza de caché ni actualizaciones OTA).
            stableSource =
                '${info.brand}|${info.manufacturer}|${info.model}|${info.device}|${info.hardware}|${info.product}|${info.board}';
            if (existingLegacySalt != null && existingLegacySalt.isNotEmpty) {
              legacySource =
                  '${info.brand}|${info.manufacturer}|${info.model}|${info.device}|${info.hardware}|${info.fingerprint}|$existingLegacySalt';
            }
            break;

          case TargetPlatform.iOS:
            final info = await plugin.iosInfo;
            prefix = 'ios';
            platform = 'ios';
            final vendorId = (info.identifierForVendor ?? '').trim();
            model = info.utsname.machine;
            osVersion = 'iOS ${info.systemVersion}';
            label = '${info.name} ($osVersion)';
            stableSource = vendorId.isNotEmpty
                ? '$vendorId|${info.utsname.machine}'
                : '${info.model}|${info.utsname.machine}';
            break;

          case TargetPlatform.windows:
            final info = await plugin.windowsInfo;
            prefix = 'win';
            platform = 'windows';
            model = info.computerName;
            osVersion = 'Windows ${info.displayVersion}';
            label = '$model ($osVersion)';
            stableSource = '${info.deviceId}|${info.computerName}';
            if (existingLegacySalt != null && existingLegacySalt.isNotEmpty) {
              legacySource =
                  '${info.deviceId}|${info.computerName}|$existingLegacySalt';
            }
            break;

          case TargetPlatform.macOS:
            final info = await plugin.macOsInfo;
            prefix = 'mac';
            platform = 'macos';
            model = info.model;
            osVersion = info.osRelease;
            label = '${info.computerName} (macOS)';
            stableSource = '${info.systemGUID ?? ''}|${info.model}';
            if (existingLegacySalt != null && existingLegacySalt.isNotEmpty) {
              legacySource =
                  '${info.systemGUID ?? ''}|${info.model}|$existingLegacySalt';
            }
            break;

          case TargetPlatform.linux:
            final info = await plugin.linuxInfo;
            prefix = 'lin';
            platform = 'linux';
            model = info.prettyName;
            osVersion = info.version ?? '';
            label = info.prettyName;
            stableSource = '${info.machineId ?? ''}|${info.name}';
            if (existingLegacySalt != null && existingLegacySalt.isNotEmpty) {
              legacySource =
                  '${info.machineId ?? ''}|${info.name}|$existingLegacySalt';
            }
            break;

          default:
            stableSource = await _getOrCreateFallbackToken(prefs);
        }
      }
    } catch (e) {
      debugPrint(
          '⚠️ DeviceIdentityService: Fallback por error en device_info_plus: $e');
      stableSource = await _getOrCreateFallbackToken(prefs);
    }

    if (stableSource.replaceAll('|', '').trim().isEmpty) {
      stableSource = await _getOrCreateFallbackToken(prefs);
    }

    final deviceId = buildDeviceId(prefix, stableSource);
    final legacyIds = <String>[];
    if (legacySource != null && legacySource.isNotEmpty) {
      final legacyId = buildDeviceId(prefix, legacySource);
      if (legacyId != deviceId) {
        legacyIds.add(legacyId);
      }
    }

    _cached = DeviceIdentity(
      id: deviceId,
      legacyIds: legacyIds,
      label: label,
      platform: platform,
      model: model,
      osVersion: osVersion,
    );
    return _cached!;
  }

  /// Versión abreviada segura para mostrar en la UI del perfil.
  static String shortId(String? deviceId) {
    if (deviceId == null || deviceId.isEmpty) return 'Sin vincular';
    if (deviceId.length <= 14) return deviceId;
    return '${deviceId.substring(0, 8)}…${deviceId.substring(deviceId.length - 4)}';
  }

  static Future<String> _getOrCreateFallbackToken(
      SharedPreferences prefs) async {
    final existing = prefs.getString(_stableFallbackKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated =
        '${defaultTargetPlatform.name}_${DateTime.now().microsecondsSinceEpoch}';
    await prefs.setString(_stableFallbackKey, generated);
    return generated;
  }

  static String _capitalize(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }
}
