import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persiste y notifica de forma reactiva los partidos seguidos por el usuario
/// entre `FutbolScreen` y `MatchDetailScreen`.
class FollowedMatchesService {
  FollowedMatchesService._();

  static const String _prefsKey = 'pivote_followed_matches_v1';
  static final ValueNotifier<Set<String>> followedIds =
      ValueNotifier<Set<String>>(<String>{});

  static bool _loaded = false;
  static Future<void>? _loadFuture;

  static Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    return _loadFuture ??= _doLoad();
  }

  static Future<void> _doLoad() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_prefsKey) ?? const <String>[];
      followedIds.value = Set<String>.from(stored);
      _loaded = true;
    } catch (_) {
      _loaded = true;
    } finally {
      _loadFuture = null;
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

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, list);
    } catch (_) {}

    return nowFollowed;
  }
}
