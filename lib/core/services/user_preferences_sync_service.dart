import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';

/// Coordinador central de lectura/sincronización para `users/{uid}/datos/preferencias`.
/// Evita múltiples `.get()` redundantes al iniciar sesión y gestiona las preferencias
/// de notificaciones por usuario.
class UserPreferencesSyncService {
  UserPreferencesSyncService._();

  static const String _keyNewVideos = 'notif_new_videos';
  static const String _keyLiveNow = 'notif_live_now';
  static const String _keyContinueWatching = 'notif_continue_watching';
  static const String _keyNewsReleases = 'notif_news_releases';
  static const String _keyQuietHours = 'notif_quiet_hours';

  static String _notifTsKey(String uid) => 'pivote_notif_prefs_ts_$uid';
  static String _notifPendingKey(String uid) =>
      'pivote_notif_prefs_pending_$uid';

  /// Obtiene `users/{uid}/datos/preferencias` priorizando el servidor y cayendo
  /// a caché local si no hay red.
  static Future<Map<String, dynamic>?> fetchPreferencesDoc(String uid) async {
    if (!FirebaseService.isInitialized || uid.isEmpty) return null;

    if (kIsWeb) {
      try {
        final doc = await FirebaseService.userPrefsDoc(uid)
            .get(const GetOptions(source: Source.serverAndCache))
            .timeout(const Duration(seconds: 8));
        return doc.exists ? doc.data() : null;
      } catch (e) {
        debugPrint(
            '⚠️ UserPreferencesSyncService: Error leyendo preferencias web: $e');
        return null;
      }
    }

    try {
      final doc = await FirebaseService.userPrefsDoc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      return doc.exists ? doc.data() : null;
    } catch (e) {
      try {
        final cached = await FirebaseService.userPrefsDoc(uid)
            .get(const GetOptions(source: Source.cache));
        return cached.exists ? cached.data() : null;
      } catch (_) {
        debugPrint(
            '⚠️ UserPreferencesSyncService: No se pudieron leer preferencias: $e');
        return null;
      }
    }
  }

  /// Hidrata preferencias de notificaciones desde [docData] (`notificaciones`).
  static Future<void> hydrateNotificationSettings(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final localTs = prefs.getInt(_notifTsKey(uid)) ?? 0;
      final pending = prefs.getBool(_notifPendingKey(uid)) ?? false;

      final rawNotif = docData?['notificaciones'];
      if (rawNotif is! Map) {
        if (pending || localTs > 0) {
          unawaited(_pushNotificationSettings(uid, prefs));
        }
        return;
      }

      final remote = Map<String, dynamic>.from(rawNotif);
      final remoteTs = (remote['updatedAtMs'] as num?)?.toInt() ?? 0;

      if (pending && localTs >= remoteTs) {
        unawaited(_pushNotificationSettings(uid, prefs));
        return;
      }

      if (remoteTs > localTs || localTs == 0) {
        if (remote.containsKey('newVideos')) {
          await prefs.setBool(_keyNewVideos, remote['newVideos'] != false);
        }
        if (remote.containsKey('liveNow')) {
          await prefs.setBool(_keyLiveNow, remote['liveNow'] != false);
        }
        if (remote.containsKey('continueWatching')) {
          await prefs.setBool(
            _keyContinueWatching,
            remote['continueWatching'] == true,
          );
        }
        if (remote.containsKey('newsReleases')) {
          await prefs.setBool(
            _keyNewsReleases,
            remote['newsReleases'] != false,
          );
        }
        final quietHours = remote['quietHours']?.toString();
        if (quietHours != null && quietHours.isNotEmpty) {
          await prefs.setString(_keyQuietHours, quietHours);
        }
        await prefs.setInt(
          _notifTsKey(uid),
          remoteTs > 0 ? remoteTs : DateTime.now().millisecondsSinceEpoch,
        );
        await prefs.setBool(_notifPendingKey(uid), false);
      } else if (localTs > remoteTs) {
        unawaited(_pushNotificationSettings(uid, prefs));
      }
    } catch (e) {
      debugPrint(
          '⚠️ UserPreferencesSyncService: Error hidratando notificaciones: $e');
    }
  }

  /// Guarda las preferencias de notificaciones localmente y las sincroniza con Firestore.
  static Future<void> saveNotificationSettings({
    bool? newVideos,
    bool? liveNow,
    bool? continueWatching,
    bool? newsReleases,
    String? quietHours,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (newVideos != null) await prefs.setBool(_keyNewVideos, newVideos);
      if (liveNow != null) await prefs.setBool(_keyLiveNow, liveNow);
      if (continueWatching != null) {
        await prefs.setBool(_keyContinueWatching, continueWatching);
      }
      if (newsReleases != null) {
        await prefs.setBool(_keyNewsReleases, newsReleases);
      }
      if (quietHours != null) await prefs.setString(_keyQuietHours, quietHours);

      final uid = AuthService.currentUserId;
      if (uid == null || uid.isEmpty) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(_notifTsKey(uid), now);
      await prefs.setBool(_notifPendingKey(uid), true);

      await _pushNotificationSettings(uid, prefs);
    } catch (e) {
      debugPrint(
          '⚠️ UserPreferencesSyncService: Error guardando notificaciones: $e');
    }
  }

  /// Reintenta subir preferencias de notificaciones pendientes antes de logout/pausa.
  static Future<void> flushNotificationSettings() async {
    final uid = AuthService.currentUserId;
    if (uid == null || uid.isEmpty || !FirebaseService.isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getBool(_notifPendingKey(uid)) ?? false;
      if (!pending) return;
      await _pushNotificationSettings(uid, prefs);
    } catch (_) {}
  }

  static Future<void> _pushNotificationSettings(
    String uid,
    SharedPreferences prefs,
  ) async {
    if (!FirebaseService.isInitialized || uid.isEmpty) return;
    try {
      final ts = prefs.getInt(_notifTsKey(uid)) ??
          DateTime.now().millisecondsSinceEpoch;
      await FirebaseService.userPrefsDoc(uid).set({
        'notificaciones': {
          'newVideos': prefs.getBool(_keyNewVideos) ?? true,
          'liveNow': prefs.getBool(_keyLiveNow) ?? true,
          'continueWatching': prefs.getBool(_keyContinueWatching) ?? false,
          'newsReleases': prefs.getBool(_keyNewsReleases) ?? true,
          'quietHours': prefs.getString(_keyQuietHours) ?? '23:00 – 07:00',
          'updatedAtMs': ts,
        },
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await prefs.setBool(_notifPendingKey(uid), false);
    } catch (e) {
      debugPrint(
          '⚠️ UserPreferencesSyncService: Error subiendo notificaciones: $e');
    }
  }

  /// Limpia únicamente los metadatos locales de sincronización al cerrar sesión.
  static Future<void> clearLocalNotificationSyncState(String? uid) async {
    if (uid == null || uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_notifTsKey(uid));
      await prefs.remove(_notifPendingKey(uid));
    } catch (_) {}
  }
}
