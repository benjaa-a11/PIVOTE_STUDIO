import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';

/// Persiste y notifica de forma reactiva los partidos seguidos por el usuario
/// entre `FutbolScreen` y `MatchDetailScreen`, sincronizando con Firestore.
class FollowedMatchesService {
  FollowedMatchesService._();

  static const String _legacyPrefsKey = 'pivote_followed_matches_v1';

  static String _prefsKey(String uid) => 'pivote_followed_matches_v2_$uid';
  static String _tsKey(String uid) => 'pivote_followed_matches_ts_$uid';
  static String _pendingKey(String uid) =>
      'pivote_followed_matches_pending_$uid';

  static final ValueNotifier<Set<String>> followedIds =
      ValueNotifier<Set<String>>(<String>{});

  static String? _activeUid;
  static bool _loaded = false;
  static int _updatedAtMs = 0;
  static bool _pendingSync = false;
  static Future<void>? _loadFuture;
  static Timer? _pushDebounce;

  static Future<void> ensureLoaded() {
    final currentUid = _activeUid ?? AuthService.currentUserId;
    if (_loaded && (_activeUid == currentUid || currentUid == null)) {
      return Future.value();
    }
    return _loadFuture ??= _doLoad(currentUid);
  }

  static Future<void> loadLocalForUser(String uid) async {
    if (uid.isEmpty) return;
    if (_loaded && _activeUid == uid) return;
    await _doLoad(uid);
  }

  static Future<void> _doLoad(String? uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != null && uid.isNotEmpty) {
        final hasScoped = prefs.containsKey(_prefsKey(uid)) ||
            prefs.containsKey(_tsKey(uid));
        List<String> stored;
        if (hasScoped) {
          stored = prefs.getStringList(_prefsKey(uid)) ?? const <String>[];
          _updatedAtMs = prefs.getInt(_tsKey(uid)) ?? 0;
          _pendingSync = prefs.getBool(_pendingKey(uid)) ?? false;
        } else if (prefs.containsKey(_legacyPrefsKey)) {
          stored = prefs.getStringList(_legacyPrefsKey) ?? const <String>[];
          _updatedAtMs =
              stored.isNotEmpty ? DateTime.now().millisecondsSinceEpoch : 0;
          _pendingSync = stored.isNotEmpty;
          await prefs.setStringList(_prefsKey(uid), stored);
          await prefs.setInt(_tsKey(uid), _updatedAtMs);
          await prefs.setBool(_pendingKey(uid), _pendingSync);
          await prefs.remove(_legacyPrefsKey);
        } else {
          stored = const <String>[];
          _updatedAtMs = 0;
          _pendingSync = false;
        }
        _activeUid = uid;
        followedIds.value = Set<String>.from(stored);
      } else {
        final stored = prefs.getStringList(_legacyPrefsKey) ?? const <String>[];
        followedIds.value = Set<String>.from(stored);
      }
      _loaded = true;
    } catch (_) {
      _loaded = true;
    } finally {
      _loadFuture = null;
    }
  }

  /// Hidrata y fusiona partidos seguidos desde el documento de preferencias.
  static Future<void> syncFromCloudData(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty) return;
    await loadLocalForUser(uid);
    if (_activeUid != uid) return;

    try {
      final rawList = docData?['followedMatches'];
      final remoteTs =
          (docData?['followedMatchesUpdatedAtMs'] as num?)?.toInt() ?? 0;

      if (rawList is! List) {
        if (_pendingSync || followedIds.value.isNotEmpty) {
          unawaited(_pushRemote(uid));
        }
        return;
      }

      final remoteSet = rawList
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      final cappedRemote = remoteSet.length > 120
          ? remoteSet.sublist(remoteSet.length - 120)
          : remoteSet;

      if (_pendingSync && _updatedAtMs >= remoteTs) {
        unawaited(_pushRemote(uid));
        return;
      }

      if (remoteTs > _updatedAtMs ||
          (_updatedAtMs == 0 && cappedRemote.isNotEmpty)) {
        _updatedAtMs =
            remoteTs > 0 ? remoteTs : DateTime.now().millisecondsSinceEpoch;
        _pendingSync = false;
        followedIds.value = Set<String>.from(cappedRemote);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(_prefsKey(uid), cappedRemote);
        await prefs.setInt(_tsKey(uid), _updatedAtMs);
        await prefs.setBool(_pendingKey(uid), false);
      } else if (_updatedAtMs > remoteTs || _pendingSync) {
        unawaited(_pushRemote(uid));
      }
    } catch (e) {
      debugPrint('⚠️ FollowedMatchesService: Error sincronizando nube: $e');
    }
  }

  static bool isFollowed(String matchId) {
    if (matchId.isEmpty) return false;
    return followedIds.value.contains(matchId);
  }

  /// Alterna el seguimiento del partido y retorna `true` si quedó seguido.
  static Future<bool> toggle(String matchId) async {
    if (matchId.isEmpty) return false;
    await ensureLoaded();

    final next = Set<String>.from(followedIds.value);
    final nowFollowed = next.add(matchId);
    if (!nowFollowed) {
      next.remove(matchId);
    }

    // Evita crecimiento ilimitado conservando los últimos 120 partidos seguidos
    final list = next.toList();
    if (list.length > 120) {
      list.removeRange(0, list.length - 120);
    }
    followedIds.value = Set<String>.from(list);

    final uid = _activeUid ?? AuthService.currentUserId;
    final now = DateTime.now().millisecondsSinceEpoch;
    _updatedAtMs = now;
    _pendingSync = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != null && uid.isNotEmpty) {
        _activeUid = uid;
        await prefs.setStringList(_prefsKey(uid), list);
        await prefs.setInt(_tsKey(uid), now);
        await prefs.setBool(_pendingKey(uid), true);

        _pushDebounce?.cancel();
        _pushDebounce = Timer(const Duration(milliseconds: 400), () {
          unawaited(_pushRemote(uid));
        });
      } else {
        await prefs.setStringList(_legacyPrefsKey, list);
      }
    } catch (_) {}

    return nowFollowed;
  }

  static Future<void> _pushRemote(String uid) async {
    if (!FirebaseService.isInitialized || uid.isEmpty) return;
    try {
      await FirebaseService.userPrefsDoc(uid).set({
        'followedMatches': followedIds.value.toList(),
        'followedMatchesUpdatedAtMs': _updatedAtMs,
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_activeUid == uid) {
        _pendingSync = false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_pendingKey(uid), false);
    } catch (e) {
      debugPrint('⚠️ FollowedMatchesService: Error guardando en la nube: $e');
    }
  }

  static Future<void> flushPendingSync() async {
    final uid = _activeUid ?? AuthService.currentUserId;
    if (uid == null || uid.isEmpty || !FirebaseService.isInitialized) return;
    final hadTimer = _pushDebounce?.isActive == true;
    _pushDebounce?.cancel();
    _pushDebounce = null;
    if (hadTimer || _pendingSync) {
      await _pushRemote(uid)
          .timeout(const Duration(seconds: 3), onTimeout: () {});
    }
  }

  static Future<void> clearOnLogout() async {
    _pushDebounce?.cancel();
    _pushDebounce = null;
    final uid = _activeUid;
    _activeUid = null;
    _loaded = false;
    _updatedAtMs = 0;
    _pendingSync = false;
    followedIds.value = <String>{};

    if (uid != null && uid.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_prefsKey(uid));
        await prefs.remove(_tsKey(uid));
        await prefs.remove(_pendingKey(uid));
      } catch (_) {}
    }
  }
}
