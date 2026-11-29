import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/core/services/user_preferences_sync_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/video/data/services/channel_ranking_service.dart';

/// Instantánea inmutable del historial de reproducción y orden de canales de un usuario.
class ViewingHistorySnapshot {
  final Map<String, int> viewCounts;
  final Map<String, int> lastViewed;
  final Map<String, int> firstViewed;
  final List<String> channelOrder;
  final int updatedAtMs;
  final int clearedAtMs;

  const ViewingHistorySnapshot({
    this.viewCounts = const {},
    this.lastViewed = const {},
    this.firstViewed = const {},
    this.channelOrder = const [],
    this.updatedAtMs = 0,
    this.clearedAtMs = 0,
  });

  static const ViewingHistorySnapshot empty = ViewingHistorySnapshot();

  bool get isEmpty =>
      viewCounts.isEmpty &&
      lastViewed.isEmpty &&
      firstViewed.isEmpty &&
      channelOrder.isEmpty;

  ViewingHistorySnapshot copyWith({
    Map<String, int>? viewCounts,
    Map<String, int>? lastViewed,
    Map<String, int>? firstViewed,
    List<String>? channelOrder,
    int? updatedAtMs,
    int? clearedAtMs,
  }) {
    return ViewingHistorySnapshot(
      viewCounts: viewCounts ?? this.viewCounts,
      lastViewed: lastViewed ?? this.lastViewed,
      firstViewed: firstViewed ?? this.firstViewed,
      channelOrder: channelOrder ?? this.channelOrder,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      clearedAtMs: clearedAtMs ?? this.clearedAtMs,
    );
  }
}

/// Servicio de historial de reproducción y orden dinámico de canales por usuario.
/// Persiste en caché local por `uid` y sincroniza en `users/{uid}/datos/preferencias`.
class ViewingHistoryService {
  // Claves legadas (pre-aislamiento por uid)
  static const String _legacyViewCountsKey = 'channel_view_counts';
  static const String _legacyLastViewedKey = 'channel_last_viewed';
  static const String _legacyFirstViewedKey = 'channel_first_viewed';
  static const String _legacyTotalWatchTimeKey = 'channel_total_watch_time';
  static const String _lastClearKey = 'viewing_history_last_clear';

  static String _viewCountsKey(String uid) => 'pivote_ch_view_counts_$uid';
  static String _lastViewedKey(String uid) => 'pivote_ch_last_viewed_$uid';
  static String _firstViewedKey(String uid) => 'pivote_ch_first_viewed_$uid';
  static String _orderKey(String uid) => 'pivote_ch_order_$uid';
  static String _updatedAtKey(String uid) => 'pivote_ch_updated_at_$uid';
  static String _clearedAtKey(String uid) => 'pivote_ch_cleared_at_$uid';
  static String _pendingSyncKey(String uid) => 'pivote_ch_pending_sync_$uid';

  static String? _activeUid;
  static ViewingHistorySnapshot _memorySnapshot = ViewingHistorySnapshot.empty;
  static bool _memoryLoaded = false;
  static bool _pendingSync = false;
  static Timer? _syncDebounce;

  static Map<String, int> _parseIntMap(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return {};
    try {
      final decoded = json.decode(rawJson);
      if (decoded is! Map) return {};
      final result = <String, int>{};
      decoded.forEach((k, v) {
        final key = k.toString().trim();
        final val = (v as num?)?.toInt() ?? 0;
        if (key.isNotEmpty && val > 0) {
          result[key] = val;
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  static Map<String, int> _parseDynamicIntMap(dynamic raw) {
    if (raw is! Map) return {};
    final result = <String, int>{};
    raw.forEach((k, v) {
      final key = k.toString().trim();
      final val = (v as num?)?.toInt() ?? 0;
      if (key.isNotEmpty && val > 0) {
        result[key] = val;
      }
    });
    return result;
  }

  static List<String> _parseOrderList(dynamic raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      final id = item?.toString().trim() ?? '';
      if (id.isNotEmpty && seen.add(id)) {
        result.add(id);
      }
    }
    return result;
  }

  /// Fusiona de forma determinista el historial local y el remoto, respetando
  /// vaciados explícitos (`clearedAtMs`) y recalculando el orden de canales.
  @visibleForTesting
  static ViewingHistorySnapshot mergeSnapshots({
    required ViewingHistorySnapshot local,
    required ViewingHistorySnapshot remote,
  }) {
    if (remote.clearedAtMs > local.updatedAtMs &&
        remote.clearedAtMs >= local.clearedAtMs) {
      return ViewingHistorySnapshot(
        viewCounts: const {},
        lastViewed: const {},
        firstViewed: const {},
        channelOrder: const [],
        updatedAtMs: math.max(remote.updatedAtMs, remote.clearedAtMs),
        clearedAtMs: remote.clearedAtMs,
      );
    }

    if (local.clearedAtMs > remote.updatedAtMs &&
        local.clearedAtMs > remote.clearedAtMs) {
      return ViewingHistorySnapshot(
        viewCounts: const {},
        lastViewed: const {},
        firstViewed: const {},
        channelOrder: const [],
        updatedAtMs: math.max(local.updatedAtMs, local.clearedAtMs),
        clearedAtMs: local.clearedAtMs,
      );
    }

    final mergedCounts = <String, int>{};
    for (final entry in local.viewCounts.entries) {
      if (entry.value > 0) mergedCounts[entry.key] = entry.value;
    }
    for (final entry in remote.viewCounts.entries) {
      if (entry.value > (mergedCounts[entry.key] ?? 0)) {
        mergedCounts[entry.key] = entry.value;
      }
    }

    final mergedLast = <String, int>{};
    for (final entry in local.lastViewed.entries) {
      if (entry.value > 0) mergedLast[entry.key] = entry.value;
    }
    for (final entry in remote.lastViewed.entries) {
      if (entry.value > (mergedLast[entry.key] ?? 0)) {
        mergedLast[entry.key] = entry.value;
      }
    }

    final mergedFirst = <String, int>{};
    for (final entry in local.firstViewed.entries) {
      if (entry.value > 0) mergedFirst[entry.key] = entry.value;
    }
    for (final entry in remote.firstViewed.entries) {
      final val = entry.value;
      if (val > 0 &&
          (!mergedFirst.containsKey(entry.key) ||
              val < mergedFirst[entry.key]!)) {
        mergedFirst[entry.key] = val;
      }
    }

    List<String> mergedOrder;
    if (mergedCounts.isNotEmpty) {
      mergedOrder = ChannelRankingService.buildPersistedOrder(
        viewCounts: mergedCounts,
        lastViewed: mergedLast,
      );
    } else if (remote.channelOrder.isNotEmpty &&
        remote.updatedAtMs >= local.updatedAtMs) {
      mergedOrder = List<String>.from(remote.channelOrder);
    } else if (local.channelOrder.isNotEmpty) {
      mergedOrder = List<String>.from(local.channelOrder);
    } else {
      mergedOrder = List<String>.from(remote.channelOrder);
    }

    return ViewingHistorySnapshot(
      viewCounts: mergedCounts,
      lastViewed: mergedLast,
      firstViewed: mergedFirst,
      channelOrder: mergedOrder,
      updatedAtMs: math.max(local.updatedAtMs, remote.updatedAtMs),
      clearedAtMs: math.max(local.clearedAtMs, remote.clearedAtMs),
    );
  }

  static String? _resolveUid([String? uid]) {
    final explicit = uid?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (_activeUid != null && _activeUid!.isNotEmpty) return _activeUid;
    final authUid = AuthService.currentUserId;
    if (authUid != null && authUid.isNotEmpty) return authUid;
    return null;
  }

  static Future<ViewingHistorySnapshot> _readLocalSnapshot(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final hasScoped = prefs.containsKey(_viewCountsKey(uid)) ||
        prefs.containsKey(_lastViewedKey(uid)) ||
        prefs.containsKey(_orderKey(uid)) ||
        prefs.containsKey(_updatedAtKey(uid)) ||
        prefs.containsKey(_clearedAtKey(uid));

    if (!hasScoped) {
      final hasLegacy = prefs.containsKey(_legacyViewCountsKey) ||
          prefs.containsKey(_legacyLastViewedKey) ||
          prefs.containsKey(_legacyFirstViewedKey);
      if (hasLegacy) {
        final legacyCounts =
            _parseIntMap(prefs.getString(_legacyViewCountsKey));
        final legacyLast = _parseIntMap(prefs.getString(_legacyLastViewedKey));
        final legacyFirst =
            _parseIntMap(prefs.getString(_legacyFirstViewedKey));
        final now = DateTime.now().millisecondsSinceEpoch;
        final migrated = ViewingHistorySnapshot(
          viewCounts: legacyCounts,
          lastViewed: legacyLast,
          firstViewed: legacyFirst,
          channelOrder: ChannelRankingService.buildPersistedOrder(
            viewCounts: legacyCounts,
            lastViewed: legacyLast,
          ),
          updatedAtMs: legacyCounts.isNotEmpty ? now : 0,
        );
        await _writeLocalSnapshot(
          uid,
          migrated,
          pendingSync: legacyCounts.isNotEmpty,
          prefs: prefs,
        );
        await prefs.remove(_legacyViewCountsKey);
        await prefs.remove(_legacyLastViewedKey);
        await prefs.remove(_legacyFirstViewedKey);
        await prefs.remove(_legacyTotalWatchTimeKey);
        return migrated;
      }
      return ViewingHistorySnapshot.empty;
    }

    final counts = _parseIntMap(prefs.getString(_viewCountsKey(uid)));
    final last = _parseIntMap(prefs.getString(_lastViewedKey(uid)));
    final first = _parseIntMap(prefs.getString(_firstViewedKey(uid)));
    final order = prefs.getStringList(_orderKey(uid)) ?? const <String>[];
    final updatedAtMs = prefs.getInt(_updatedAtKey(uid)) ?? 0;
    final clearedAtMs = prefs.getInt(_clearedAtKey(uid)) ?? 0;
    _pendingSync = prefs.getBool(_pendingSyncKey(uid)) ?? false;

    return ViewingHistorySnapshot(
      viewCounts: counts,
      lastViewed: last,
      firstViewed: first,
      channelOrder: order.isNotEmpty
          ? order
          : ChannelRankingService.buildPersistedOrder(
              viewCounts: counts,
              lastViewed: last,
            ),
      updatedAtMs: updatedAtMs,
      clearedAtMs: clearedAtMs,
    );
  }

  static Future<void> _writeLocalSnapshot(
    String uid,
    ViewingHistorySnapshot snapshot, {
    required bool pendingSync,
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    await sp.setString(_viewCountsKey(uid), json.encode(snapshot.viewCounts));
    await sp.setString(_lastViewedKey(uid), json.encode(snapshot.lastViewed));
    await sp.setString(_firstViewedKey(uid), json.encode(snapshot.firstViewed));
    await sp.setStringList(_orderKey(uid), snapshot.channelOrder);
    await sp.setInt(_updatedAtKey(uid), snapshot.updatedAtMs);
    await sp.setInt(_clearedAtKey(uid), snapshot.clearedAtMs);
    await sp.setBool(_pendingSyncKey(uid), pendingSync);
  }

  static Future<ViewingHistorySnapshot> _ensureLoaded(String uid) async {
    if (_activeUid == uid && _memoryLoaded) {
      return _memorySnapshot;
    }
    final snapshot = await _readLocalSnapshot(uid);
    _activeUid = uid;
    _memorySnapshot = snapshot;
    _memoryLoaded = true;
    return snapshot;
  }

  /// Carga inmediatamente el historial local del usuario [uid].
  static Future<void> loadLocalForUser(String uid) async {
    if (uid.isEmpty) return;
    try {
      await _ensureLoaded(uid);
    } catch (e) {
      debugPrint('⚠️ ViewingHistoryService: Error cargando caché local: $e');
    }
  }

  /// Registra la reproducción de un canal (actualiza local + programa sync a la nube).
  static Future<void> trackChannelView(
    String channelId, {
    String? uid,
  }) async {
    final cleanId = channelId.trim();
    final targetUid = _resolveUid(uid);
    if (cleanId.isEmpty || targetUid == null) return;

    try {
      final current = await _ensureLoaded(targetUid);
      final now = DateTime.now().millisecondsSinceEpoch;

      final nextCounts = Map<String, int>.from(current.viewCounts);
      nextCounts[cleanId] = (nextCounts[cleanId] ?? 0) + 1;

      final nextLast = Map<String, int>.from(current.lastViewed);
      nextLast[cleanId] = now;

      final nextFirst = Map<String, int>.from(current.firstViewed);
      nextFirst.putIfAbsent(cleanId, () => now);

      final nextOrder = ChannelRankingService.buildPersistedOrder(
        viewCounts: nextCounts,
        lastViewed: nextLast,
      );

      final nextSnapshot = ViewingHistorySnapshot(
        viewCounts: nextCounts,
        lastViewed: nextLast,
        firstViewed: nextFirst,
        channelOrder: nextOrder,
        updatedAtMs: now,
        clearedAtMs: current.clearedAtMs,
      );

      _activeUid = targetUid;
      _memorySnapshot = nextSnapshot;
      _memoryLoaded = true;
      _pendingSync = true;

      await _writeLocalSnapshot(targetUid, nextSnapshot, pendingSync: true);

      _syncDebounce?.cancel();
      _syncDebounce = Timer(const Duration(milliseconds: 500), () {
        unawaited(syncToCloud(uid: targetUid));
      });

      debugPrint(
        '📊 View tracked ($targetUid): $cleanId (Total: ${nextCounts[cleanId]})',
      );
    } catch (e) {
      debugPrint('❌ Error tracking view: $e');
    }
  }

  /// Sube el historial y orden actual a `users/{uid}/datos/preferencias`.
  static Future<void> syncToCloud({
    String? uid,
    Map<String, int>? viewCounts,
    Map<String, int>? lastViewed,
    Map<String, int>? firstViewed,
    List<String>? channelOrder,
  }) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null || !FirebaseService.isInitialized) return;

    try {
      final current = await _ensureLoaded(targetUid);
      final counts = viewCounts ?? current.viewCounts;
      final last = lastViewed ?? current.lastViewed;
      final first = firstViewed ?? current.firstViewed;
      final order = channelOrder ??
          (counts.isNotEmpty
              ? ChannelRankingService.buildPersistedOrder(
                  viewCounts: counts,
                  lastViewed: last,
                )
              : current.channelOrder);

      await FirebaseService.userPrefsDoc(targetUid).set({
        'viewingHistory': {
          'viewCounts': counts,
          'lastViewed': last,
          'firstViewed': first,
          'updatedAtMs': current.updatedAtMs,
          'clearedAtMs': current.clearedAtMs,
        },
        'channelOrder': order,
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_activeUid == targetUid) {
        _pendingSync = false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_pendingSyncKey(targetUid), false);
    } catch (e) {
      debugPrint(
          '⚠️ ViewingHistoryService: Error sincronizando a la nube: $e');
    }
  }

  /// Sincroniza inmediatamente cualquier cambio pendiente antes de pausar o cerrar sesión.
  static Future<void> flushPendingSync({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null || !FirebaseService.isInitialized) return;
    final hadTimer = _syncDebounce?.isActive == true;
    _syncDebounce?.cancel();
    _syncDebounce = null;

    if (hadTimer || _pendingSync) {
      await syncToCloud(uid: targetUid)
          .timeout(const Duration(seconds: 3), onTimeout: () {});
    }
  }

  /// Restaura y fusiona el historial desde un documento ya descargado de Firestore.
  static Future<void> syncFromCloudData(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty) return;
    try {
      final local = await _ensureLoaded(uid);
      final prefs = await SharedPreferences.getInstance();
      final hadPending =
          _pendingSync || (prefs.getBool(_pendingSyncKey(uid)) ?? false);

      final rawHistory = docData?['viewingHistory'];
      final rawOrder = docData?['channelOrder'];

      if (rawHistory is! Map && rawOrder is! List) {
        if (!local.isEmpty || hadPending) {
          unawaited(syncToCloud(uid: uid));
        }
        return;
      }

      final historyMap = rawHistory is Map
          ? Map<String, dynamic>.from(rawHistory)
          : const <String, dynamic>{};

      final remoteCounts = _parseDynamicIntMap(historyMap['viewCounts']);
      final remoteLast = _parseDynamicIntMap(historyMap['lastViewed']);
      final remoteFirst = _parseDynamicIntMap(historyMap['firstViewed']);
      final remoteOrder = _parseOrderList(rawOrder);
      final remoteUpdatedAtMs =
          (historyMap['updatedAtMs'] as num?)?.toInt() ?? 0;
      final remoteClearedAtMs =
          (historyMap['clearedAtMs'] as num?)?.toInt() ?? 0;

      final remote = ViewingHistorySnapshot(
        viewCounts: remoteCounts,
        lastViewed: remoteLast,
        firstViewed: remoteFirst,
        channelOrder: remoteOrder.isNotEmpty
            ? remoteOrder
            : ChannelRankingService.buildPersistedOrder(
                viewCounts: remoteCounts,
                lastViewed: remoteLast,
              ),
        updatedAtMs: remoteUpdatedAtMs,
        clearedAtMs: remoteClearedAtMs,
      );

      final merged = mergeSnapshots(local: local, remote: remote);
      final shouldPush = hadPending ||
          merged.updatedAtMs > remote.updatedAtMs ||
          merged.viewCounts.length > remote.viewCounts.length ||
          (remoteOrder.isEmpty && merged.channelOrder.isNotEmpty);

      _activeUid = uid;
      _memorySnapshot = merged;
      _memoryLoaded = true;
      _pendingSync = shouldPush;

      await _writeLocalSnapshot(
        uid,
        merged,
        pendingSync: shouldPush,
        prefs: prefs,
      );

      if (shouldPush) {
        unawaited(syncToCloud(uid: uid));
      }

      debugPrint(
        '✅ ViewingHistoryService: Historial fusionado ($uid, ${merged.viewCounts.length} canales)',
      );
    } catch (e) {
      debugPrint(
          '⚠️ ViewingHistoryService: Error fusionando historial desde la nube: $e');
    }
  }

  /// Restaura y fusiona el historial desde `users/{uid}/datos/preferencias`.
  static Future<void> syncFromCloud({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null || !FirebaseService.isInitialized) return;
    final docData =
        await UserPreferencesSyncService.fetchPreferencesDoc(targetUid);
    await syncFromCloudData(targetUid, docData);
  }

  /// Limpia solo el caché local al cerrar sesión (NO borra el historial en la nube).
  static Future<void> clearLocalCache({String? uid}) async {
    _syncDebounce?.cancel();
    _syncDebounce = null;
    final targetUid = uid ?? _activeUid ?? AuthService.currentUserId;
    _activeUid = null;
    _memorySnapshot = ViewingHistorySnapshot.empty;
    _memoryLoaded = false;
    _pendingSync = false;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (targetUid != null && targetUid.isNotEmpty) {
        await prefs.remove(_viewCountsKey(targetUid));
        await prefs.remove(_lastViewedKey(targetUid));
        await prefs.remove(_firstViewedKey(targetUid));
        await prefs.remove(_orderKey(targetUid));
        await prefs.remove(_updatedAtKey(targetUid));
        await prefs.remove(_clearedAtKey(targetUid));
        await prefs.remove(_pendingSyncKey(targetUid));
      }
      await prefs.remove(_legacyViewCountsKey);
      await prefs.remove(_legacyLastViewedKey);
      await prefs.remove(_legacyFirstViewedKey);
      await prefs.remove(_legacyTotalWatchTimeKey);
    } catch (e) {
      debugPrint('⚠️ ViewingHistoryService: Error limpiando caché local: $e');
    }
  }

  /// Get all view counts for active/specified user.
  static Future<Map<String, int>> getAllViewCounts({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null) return {};
    try {
      final snapshot = await _ensureLoaded(targetUid);
      return Map<String, int>.from(snapshot.viewCounts);
    } catch (e) {
      debugPrint('❌ Error loading view counts: $e');
      return {};
    }
  }

  /// Get all last viewed timestamps for active/specified user.
  static Future<Map<String, int>> getAllLastViewed({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null) return {};
    try {
      final snapshot = await _ensureLoaded(targetUid);
      return Map<String, int>.from(snapshot.lastViewed);
    } catch (e) {
      debugPrint('❌ Error loading last viewed: $e');
      return {};
    }
  }

  /// Get persisted channel order for active/specified user.
  static Future<List<String>> getPersistedChannelOrder({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null) return const [];
    try {
      final snapshot = await _ensureLoaded(targetUid);
      return List<String>.from(snapshot.channelOrder);
    } catch (e) {
      debugPrint('❌ Error loading persisted channel order: $e');
      return const [];
    }
  }

  /// Get view count for a specific channel.
  static Future<int> getViewCount(String channelId, {String? uid}) async {
    final viewCounts = await getAllViewCounts(uid: uid);
    return viewCounts[channelId] ?? 0;
  }

  static Future<Map<String, int>> _getLastViewed({String? uid}) async {
    return getAllLastViewed(uid: uid);
  }

  static Future<Map<String, int>> _getFirstViewed({String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null) return {};
    try {
      final snapshot = await _ensureLoaded(targetUid);
      return Map<String, int>.from(snapshot.firstViewed);
    } catch (e) {
      debugPrint('❌ Error loading first viewed: $e');
      return {};
    }
  }

  /// Get last viewed timestamp for a specific channel.
  static Future<DateTime?> getLastViewedTime(
    String channelId, {
    String? uid,
  }) async {
    final lastViewed = await _getLastViewed(uid: uid);
    final timestamp = lastViewed[channelId];
    return timestamp != null
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : null;
  }

  /// Get viewing statistics for a channel.
  static Future<Map<String, dynamic>> getChannelStats(
    String channelId, {
    String? uid,
  }) async {
    final viewCount = await getViewCount(channelId, uid: uid);
    final lastViewed = await _getLastViewed(uid: uid);
    final firstViewed = await _getFirstViewed(uid: uid);

    return {
      'viewCount': viewCount,
      'lastViewed': lastViewed[channelId],
      'firstViewed': firstViewed[channelId],
      'hasViewed': viewCount > 0,
    };
  }

  /// Get top N most viewed channels (effectively unlimited by default).
  static Future<List<String>> getTopChannels({
    int limit = 1000,
    String? uid,
  }) async {
    final viewCounts = await getAllViewCounts(uid: uid);
    final lastViewed = await _getLastViewed(uid: uid);

    final sorted = ChannelRankingService.buildPersistedOrder(
      viewCounts: viewCounts,
      lastViewed: lastViewed,
      maxItems: limit,
    );
    return sorted;
  }

  /// Get total number of channels viewed.
  static Future<int> getTotalChannelsViewed({String? uid}) async {
    final viewCounts = await getAllViewCounts(uid: uid);
    return viewCounts.length;
  }

  /// Get history count (alias for getTotalChannelsViewed).
  static Future<int> getHistoryCount({String? uid}) async {
    return await getTotalChannelsViewed(uid: uid);
  }

  /// Get total view count across all channels.
  static Future<int> getTotalViews({String? uid}) async {
    final viewCounts = await getAllViewCounts(uid: uid);
    return viewCounts.values.fold<int>(0, (int sum, int count) => sum + count);
  }

  /// Clear all viewing history (local y nube, cuando el usuario lo pide).
  static Future<void> clearHistory({String? uid}) async {
    final targetUid = _resolveUid(uid);
    _syncDebounce?.cancel();
    _syncDebounce = null;

    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastClearKey, now);

      if (targetUid != null) {
        final cleared = ViewingHistorySnapshot(
          viewCounts: const {},
          lastViewed: const {},
          firstViewed: const {},
          channelOrder: const [],
          updatedAtMs: now,
          clearedAtMs: now,
        );
        _activeUid = targetUid;
        _memorySnapshot = cleared;
        _memoryLoaded = true;
        _pendingSync = true;

        await _writeLocalSnapshot(
          targetUid,
          cleared,
          pendingSync: true,
          prefs: prefs,
        );

        await syncToCloud(
          uid: targetUid,
          viewCounts: const {},
          lastViewed: const {},
          firstViewed: const {},
          channelOrder: const [],
        );
      }

      debugPrint('🗑️ Viewing history cleared');
    } catch (e) {
      debugPrint('❌ Error clearing history: $e');
    }
  }

  /// Get viewing history summary.
  static Future<Map<String, dynamic>> getHistorySummary({String? uid}) async {
    final totalChannels = await getTotalChannelsViewed(uid: uid);
    final totalViews = await getTotalViews(uid: uid);
    final topChannels = await getTopChannels(limit: 5, uid: uid);

    return {
      'totalChannelsViewed': totalChannels,
      'totalViews': totalViews,
      'topChannels': topChannels,
      'hasHistory': totalChannels > 0,
    };
  }

  /// Export viewing history as JSON.
  static Future<String> exportHistory({String? uid}) async {
    final viewCounts = await getAllViewCounts(uid: uid);
    final lastViewed = await _getLastViewed(uid: uid);
    final firstViewed = await _getFirstViewed(uid: uid);
    final channelOrder = await getPersistedChannelOrder(uid: uid);

    final export = {
      'exportDate': DateTime.now().toIso8601String(),
      'viewCounts': viewCounts,
      'lastViewed': lastViewed,
      'firstViewed': firstViewed,
      'channelOrder': channelOrder,
    };

    return json.encode(export);
  }

  /// Import viewing history from JSON.
  static Future<bool> importHistory(String jsonData, {String? uid}) async {
    final targetUid = _resolveUid(uid);
    if (targetUid == null) return false;
    try {
      final data = json.decode(jsonData) as Map<String, dynamic>;
      final viewCounts = _parseDynamicIntMap(data['viewCounts']);
      final lastViewed = _parseDynamicIntMap(data['lastViewed']);
      final firstViewed = _parseDynamicIntMap(data['firstViewed']);
      final parsedOrder = _parseOrderList(data['channelOrder']);
      final order = parsedOrder.isNotEmpty
          ? parsedOrder
          : ChannelRankingService.buildPersistedOrder(
              viewCounts: viewCounts,
              lastViewed: lastViewed,
            );
      final now = DateTime.now().millisecondsSinceEpoch;
      final snapshot = ViewingHistorySnapshot(
        viewCounts: viewCounts,
        lastViewed: lastViewed,
        firstViewed: firstViewed,
        channelOrder: order,
        updatedAtMs: now,
      );

      _activeUid = targetUid;
      _memorySnapshot = snapshot;
      _memoryLoaded = true;
      _pendingSync = true;

      await _writeLocalSnapshot(targetUid, snapshot, pendingSync: true);
      unawaited(syncToCloud(uid: targetUid));

      debugPrint('✅ Viewing history imported successfully');
      return true;
    } catch (e) {
      debugPrint('❌ Error importing history: $e');
      return false;
    }
  }

  /// Get last time history was cleared.
  static Future<DateTime?> getLastClearTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final timestamp = prefs.getInt(_lastClearKey);
      return timestamp != null
          ? DateTime.fromMillisecondsSinceEpoch(timestamp)
          : null;
    } catch (e) {
      debugPrint('❌ Error getting last clear time: $e');
      return null;
    }
  }

  /// Check if a channel has been viewed recently (within last 24 hours).
  static Future<bool> isRecentlyViewed(
    String channelId, {
    String? uid,
  }) async {
    final lastViewed = await getLastViewedTime(channelId, uid: uid);
    if (lastViewed == null) return false;

    final now = DateTime.now();
    final difference = now.difference(lastViewed);
    return difference.inHours < 24;
  }

  /// Get channels viewed in the last N days.
  static Future<List<String>> getRecentChannels({
    int days = 7,
    String? uid,
  }) async {
    final lastViewed = await _getLastViewed(uid: uid);
    final cutoffTime =
        DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;

    return lastViewed.entries
        .where((entry) => entry.value >= cutoffTime)
        .map((entry) => entry.key)
        .toList();
  }
}
