import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';

/// Global service to manage screen wakelock (keep screen on).
///
/// By default, the screen will never turn off while the app is active.
/// Users can toggle this off from Profile → Apariencia settings.
class WakelockService extends ChangeNotifier {
  static const String _prefKey = 'pivote_keep_screen_on';
  static const String _tsKey = 'pivote_keep_screen_on_ts';
  static const String _pendingKey = 'pivote_keep_screen_on_pending';

  bool _keepScreenOn = true;
  String? _uid;
  int _updatedAtMs = 0;
  bool _pendingSync = false;
  bool _disposed = false;

  WakelockService() {
    _init();
  }

  bool get keepScreenOn => _keepScreenOn;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Default to true — screen always on
      _keepScreenOn = prefs.getBool(_prefKey) ?? true;
      _updatedAtMs = prefs.getInt(_tsKey) ?? 0;
      _pendingSync = prefs.getBool(_pendingKey) ?? false;
      await _applyWakelock();
      _safeNotify();
    } catch (e) {
      // Fallback: enable wakelock by default
      _keepScreenOn = true;
      await _applyWakelock();
      debugPrint('⚠️ WakelockService init error: $e');
    }
  }

  /// Hidrata `keepScreenOn` desde `users/{uid}/datos/preferencias` (`apariencia`).
  Future<void> hydrateFromCloudData(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty || _disposed) return;
    _uid = uid;

    try {
      final raw = docData?['apariencia'];
      if (raw is! Map || raw['keepScreenOn'] is! bool) {
        if (_pendingSync || _updatedAtMs > 0) {
          unawaited(_pushRemote(uid));
        }
        return;
      }

      final remoteVal = raw['keepScreenOn'] as bool;
      final remoteTs = (raw['keepScreenOnUpdatedAtMs'] as num?)?.toInt() ??
          (raw['updatedAtMs'] as num?)?.toInt() ??
          0;

      if (_pendingSync && _updatedAtMs >= remoteTs) {
        unawaited(_pushRemote(uid));
        return;
      }

      if (remoteTs > _updatedAtMs || _updatedAtMs == 0) {
        _keepScreenOn = remoteVal;
        _updatedAtMs =
            remoteTs > 0 ? remoteTs : DateTime.now().millisecondsSinceEpoch;
        _pendingSync = false;
        await _applyWakelock();
        await _persist(pendingSync: false);
        _safeNotify();
      } else if (_updatedAtMs > remoteTs) {
        unawaited(_pushRemote(uid));
      }
    } catch (e) {
      debugPrint('⚠️ WakelockService hydrate error: $e');
    }
  }

  /// Toggle the keep-screen-on preference.
  Future<void> toggle() async {
    _keepScreenOn = !_keepScreenOn;
    await _onLocalChanged();
  }

  /// Explicitly set the keep-screen-on preference.
  Future<void> setKeepScreenOn(bool value) async {
    if (_keepScreenOn == value) return;
    _keepScreenOn = value;
    await _onLocalChanged();
  }

  Future<void> _onLocalChanged() async {
    _updatedAtMs = DateTime.now().millisecondsSinceEpoch;
    final uid = _uid ?? AuthService.currentUserId;
    _pendingSync = uid != null && uid.isNotEmpty;
    _safeNotify();
    await _applyWakelock();
    await _persist(pendingSync: _pendingSync);

    if (uid != null && uid.isNotEmpty) {
      _uid = uid;
      unawaited(_pushRemote(uid));
    }
  }

  Future<void> _pushRemote(String uid) async {
    if (!FirebaseService.isInitialized || uid.isEmpty) return;
    try {
      await FirebaseService.userPrefsDoc(uid).set({
        'apariencia': {
          'keepScreenOn': _keepScreenOn,
          'keepScreenOnUpdatedAtMs': _updatedAtMs,
        },
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_uid == uid) {
        _pendingSync = false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_pendingKey, false);
    } catch (e) {
      debugPrint('⚠️ WakelockService cloud sync error: $e');
    }
  }

  void clearUserBinding() {
    _uid = null;
    _updatedAtMs = 0;
    _pendingSync = false;
    unawaited(_clearSyncFlags());
  }

  Future<void> _clearSyncFlags() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tsKey);
      await prefs.remove(_pendingKey);
    } catch (_) {}
  }

  Future<void> _applyWakelock() async {
    if (kIsWeb) return;
    try {
      if (_keepScreenOn) {
        await WakelockPlus.enable();
        debugPrint('🔆 Wakelock ENABLED — screen will stay on');
      } else {
        await WakelockPlus.disable();
        debugPrint('🌙 Wakelock DISABLED — screen may turn off');
      }
    } catch (e) {
      debugPrint('⚠️ WakelockService apply error: $e');
    }
  }

  Future<void> _persist({bool pendingSync = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, _keepScreenOn);
      await prefs.setInt(_tsKey, _updatedAtMs);
      await prefs.setBool(_pendingKey, pendingSync);
    } catch (e) {
      debugPrint('⚠️ WakelockService persist error: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    // Don't disable wakelock on dispose — let the OS handle it
    super.dispose();
  }
}
