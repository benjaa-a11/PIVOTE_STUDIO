import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';

class SoccerCatalog {
  final List<PrefTeam> teams;
  final List<PrefLeague> leagues;
  final DateTime loadedAt;

  const SoccerCatalog({
    required this.teams,
    required this.leagues,
    required this.loadedAt,
  });
}

/// Construye el catálogo de equipos y ligas a partir de la propia API de fútbol
/// (ventana de ayer a +6 días) y lo cachea localmente para abrir al instante.
class SoccerCatalogService {
  SoccerCatalogService._();

  static const String _cacheKey = 'pivote_soccer_catalog_v1';
  static const Duration _ttl = Duration(hours: 12);

  static SoccerCatalog? _memory;
  static Future<SoccerCatalog>? _inFlight;

  static void clear() {
    _memory = null;
    _inFlight = null;
  }

  static String _dateKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static Future<SoccerCatalog> load({bool force = false, SoccerData? seed}) {
    if (!force && _memory != null) {
      if (DateTime.now().difference(_memory!.loadedAt) < _ttl) {
        return Future.value(_memory!);
      }
    }
    return _inFlight ??= _doLoad(force: force, seed: seed).whenComplete(() {
      _inFlight = null;
    });
  }

  static Future<SoccerCatalog> _doLoad({
    required bool force,
    SoccerData? seed,
  }) async {
    final cached = await _readCache();
    if (!force && cached != null) {
      if (DateTime.now().difference(cached.loadedAt) < _ttl) {
        _memory = cached;
        return cached;
      }
    }

    final service = SoccerService();
    final now = DateTime.now();
    final results = await Future.wait<SoccerData?>([
      for (var i = -1; i <= 6; i++)
        service
            .fetchMatches(date: _dateKey(now.add(Duration(days: i))))
            .then<SoccerData?>((d) => d)
            .catchError((Object _) => null),
    ]);

    final teams = <String, PrefTeam>{};
    final leagues = <String, PrefLeague>{};

    void absorb(SoccerData data) {
      for (final l in data.leagues) {
        if (l.id.isNotEmpty && l.name.isNotEmpty) {
          leagues.putIfAbsent(l.id, () => PrefLeague.fromSoccerLeague(l));
        }
      }
      for (final m in data.matches) {
        final leagueName = m.leagueData.name;
        for (final t in [m.homeTeamData, m.awayTeamData]) {
          if (t.id.isEmpty || t.name.isEmpty) continue;
          teams.putIfAbsent(
            t.id,
            () => PrefTeam.fromSoccerTeam(t, leagueName: leagueName),
          );
        }
        if (m.leagueData.id.isNotEmpty && m.leagueData.name.isNotEmpty) {
          leagues.putIfAbsent(
            m.leagueData.id,
            () => PrefLeague.fromSoccerLeague(m.leagueData),
          );
        }
      }
    }

    var fetched = 0;
    for (final r in results) {
      if (r != null) {
        fetched++;
        absorb(r);
      }
    }
    if (seed != null) absorb(seed);

    if (teams.isEmpty && leagues.isEmpty) {
      if (cached != null) {
        _memory = cached;
        return cached;
      }
      throw Exception(
        fetched == 0
            ? 'No se pudo conectar con la agenda de fútbol.'
            : 'La agenda no devolvió equipos todavía.',
      );
    }

    final catalog = SoccerCatalog(
      teams: teams.values.toList()
        ..sort((a, b) => normalizeSoccerText(a.name)
            .compareTo(normalizeSoccerText(b.name))),
      leagues: leagues.values.toList()
        ..sort((a, b) => normalizeSoccerText(a.name)
            .compareTo(normalizeSoccerText(b.name))),
      loadedAt: DateTime.now(),
    );
    _memory = catalog;
    unawaited(_writeCache(catalog));
    return catalog;
  }

  static Future<SoccerCatalog?> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SoccerCatalog(
        teams: (json['teams'] as List)
            .whereType<Map>()
            .map((e) => PrefTeam.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        leagues: (json['leagues'] as List)
            .whereType<Map>()
            .map((e) => PrefLeague.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        loadedAt:
            DateTime.fromMillisecondsSinceEpoch((json['ts'] as num).toInt()),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeCache(SoccerCatalog catalog) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({
          'ts': catalog.loadedAt.millisecondsSinceEpoch,
          'teams': catalog.teams.map((t) => t.toJson()).toList(),
          'leagues': catalog.leagues.map((l) => l.toJson()).toList(),
        }),
      );
    } catch (e) {
      debugPrint('⚠️ No se pudo cachear el catálogo de fútbol: $e');
    }
  }
}
