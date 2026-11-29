import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyLegacyDark = 'isDarkMode';
  static const String _keyTextScaleStep = 'text_scale_step';
  static const String _keyReduceAnimations = 'reduce_animations';
  static const String _keyUpdatedAtMs = 'theme_updated_at_ms';
  static const String _keyPendingSync = 'theme_pending_sync';

  ThemeMode _themeMode = ThemeMode.dark;
  int _textScaleStep = 3; // 1..5 (default 3 = 1.0x)
  bool _reduceAnimations = false;

  String? _uid;
  int _updatedAtMs = 0;
  bool _pendingSync = false;
  bool _disposed = false;
  Timer? _pushDebounce;

  ThemeProvider({SharedPreferences? initialPrefs}) {
    if (initialPrefs != null) {
      _applyPrefs(initialPrefs);
    } else {
      _loadPreferences();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  ThemeMode get themeMode => _themeMode;
  int get textScaleStep => _textScaleStep;
  bool get reduceAnimations => _reduceAnimations;

  double get textScaleFactor {
    switch (_textScaleStep) {
      case 1:
        return 0.90;
      case 2:
        return 0.95;
      case 3:
        return 1.00;
      case 4:
        return 1.06;
      case 5:
        return 1.12;
      default:
        return 1.00;
    }
  }

  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      final platformBrightness =
          SchedulerBinding.instance.platformDispatcher.platformBrightness;
      return platformBrightness == Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }

  String get themeModeLabel {
    switch (_themeMode) {
      case ThemeMode.light:
        return 'Claro';
      case ThemeMode.dark:
        return 'Oscuro';
      case ThemeMode.system:
        return 'Sistema';
    }
  }

  String get _themeModeString {
    return _themeMode == ThemeMode.light
        ? 'light'
        : _themeMode == ThemeMode.system
            ? 'system'
            : 'dark';
  }

  static ThemeMode _parseThemeMode(String? raw) {
    if (raw == 'light') return ThemeMode.light;
    if (raw == 'system') return ThemeMode.system;
    return ThemeMode.dark;
  }

  Future<void> toggleTheme() async {
    _themeMode = isDarkMode ? ThemeMode.light : ThemeMode.dark;
    await _onLocalChanged();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _onLocalChanged();
  }

  Future<void> setTextScaleStep(int step) async {
    final clamped = step.clamp(1, 5);
    if (_textScaleStep == clamped) return;
    _textScaleStep = clamped;
    await _onLocalChanged();
  }

  Future<void> setReduceAnimations(bool value) async {
    if (_reduceAnimations == value) return;
    _reduceAnimations = value;
    await _onLocalChanged();
  }

  Future<void> _onLocalChanged() async {
    _updatedAtMs = DateTime.now().millisecondsSinceEpoch;
    _pendingSync = (_uid ?? AuthService.currentUserId) != null;
    _safeNotify();
    await _savePreferences(pendingSync: _pendingSync);

    final uid = _uid ?? AuthService.currentUserId;
    if (uid != null && uid.isNotEmpty) {
      _uid = uid;
      _pushDebounce?.cancel();
      _pushDebounce = Timer(const Duration(milliseconds: 400), () {
        unawaited(_pushRemote());
      });
    }
  }

  /// Hidrata apariencia desde `users/{uid}/datos/preferencias` (`apariencia`).
  Future<void> hydrateFromCloudData(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty || _disposed) return;
    _uid = uid;

    try {
      final raw = docData?['apariencia'];
      if (raw is! Map) {
        if (_pendingSync || _updatedAtMs > 0) {
          unawaited(_pushRemote());
        }
        return;
      }

      final remote = Map<String, dynamic>.from(raw);
      final hasRemoteAppearance = remote.containsKey('themeMode') ||
          remote.containsKey('textScaleStep') ||
          remote.containsKey('reduceAnimations');
      if (!hasRemoteAppearance) {
        if (_pendingSync || _updatedAtMs > 0) {
          unawaited(_pushRemote());
        }
        return;
      }

      final remoteTs = (remote['updatedAtMs'] as num?)?.toInt() ?? 0;

      if (_pendingSync && _updatedAtMs >= remoteTs) {
        unawaited(_pushRemote());
        return;
      }

      if (remoteTs > _updatedAtMs || _updatedAtMs == 0) {
        if (remote['themeMode'] is String) {
          _themeMode = _parseThemeMode(remote['themeMode'] as String);
        }
        if (remote['textScaleStep'] is num) {
          _textScaleStep = (remote['textScaleStep'] as num).toInt().clamp(1, 5);
        }
        if (remote['reduceAnimations'] is bool) {
          _reduceAnimations = remote['reduceAnimations'] as bool;
        }
        _updatedAtMs =
            remoteTs > 0 ? remoteTs : DateTime.now().millisecondsSinceEpoch;
        _pendingSync = false;
        await _savePreferences(pendingSync: false);
        _safeNotify();
      } else if (_updatedAtMs > remoteTs) {
        unawaited(_pushRemote());
      }
    } catch (e) {
      debugPrint('⚠️ ThemeProvider: Error hidratando apariencia: $e');
    }
  }

  Future<void> _pushRemote() async {
    final uid = _uid ?? AuthService.currentUserId;
    if (uid == null || uid.isEmpty || !FirebaseService.isInitialized) return;
    _uid = uid;

    try {
      await FirebaseService.userPrefsDoc(uid).set({
        'apariencia': {
          'themeMode': _themeModeString,
          'textScaleStep': _textScaleStep,
          'reduceAnimations': _reduceAnimations,
          'updatedAtMs': _updatedAtMs,
        },
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_uid == uid) {
        _pendingSync = false;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_keyPendingSync, false);
      }
    } catch (e) {
      debugPrint('⚠️ ThemeProvider: Error guardando apariencia en la nube: $e');
    }
  }

  Future<void> flushPendingSync() async {
    final uid = _uid ?? AuthService.currentUserId;
    if (uid == null || uid.isEmpty || !FirebaseService.isInitialized) return;
    final hadTimer = _pushDebounce?.isActive == true;
    _pushDebounce?.cancel();
    _pushDebounce = null;
    if (hadTimer) {
      _pendingSync = true;
    }
    if (!_pendingSync) return;
    await _pushRemote().timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// Desvincula la sesión actual sin alterar el tema visual en pantalla.
  void clearUserBinding() {
    _pushDebounce?.cancel();
    _pushDebounce = null;
    _uid = null;
    _pendingSync = false;
    _updatedAtMs = 0;
    unawaited(_clearSyncFlags());
  }

  Future<void> _clearSyncFlags() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyUpdatedAtMs);
      await prefs.remove(_keyPendingSync);
    } catch (_) {}
  }

  void _applyPrefs(SharedPreferences prefs) {
    final modeStr = prefs.getString(_keyThemeMode);
    if (modeStr == 'light') {
      _themeMode = ThemeMode.light;
    } else if (modeStr == 'system') {
      _themeMode = ThemeMode.system;
    } else if (modeStr == 'dark') {
      _themeMode = ThemeMode.dark;
    } else {
      final legacyDark = prefs.getBool(_keyLegacyDark) ?? true;
      _themeMode = legacyDark ? ThemeMode.dark : ThemeMode.light;
    }

    _textScaleStep = (prefs.getInt(_keyTextScaleStep) ?? 3).clamp(1, 5);
    _reduceAnimations = prefs.getBool(_keyReduceAnimations) ?? false;
    _updatedAtMs = prefs.getInt(_keyUpdatedAtMs) ?? 0;
    _pendingSync = prefs.getBool(_keyPendingSync) ?? false;
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _applyPrefs(prefs);
      _safeNotify();
    } catch (e) {
      _themeMode = ThemeMode.dark;
      debugPrint('Error loading theme preferences: $e');
    }
  }

  Future<void> _savePreferences({bool pendingSync = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyThemeMode, _themeModeString);
      await prefs.setBool(_keyLegacyDark, isDarkMode);
      await prefs.setInt(_keyTextScaleStep, _textScaleStep);
      await prefs.setBool(_keyReduceAnimations, _reduceAnimations);
      await prefs.setInt(_keyUpdatedAtMs, _updatedAtMs);
      await prefs.setBool(_keyPendingSync, pendingSync);
    } catch (e) {
      debugPrint('Error saving theme preferences: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pushDebounce?.cancel();
    super.dispose();
  }
}
