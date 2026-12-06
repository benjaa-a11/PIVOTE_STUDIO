import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';

/// Aviso de partido ya programado en el dispositivo.
class ScheduledMatchAlert {
  final int id;
  final String matchId;
  final String kind; // 'pre' | 'day'
  final String title;
  final String body;
  final int whenMs;
  final String home;
  final String away;
  final String competition;

  const ScheduledMatchAlert({
    required this.id,
    required this.matchId,
    required this.kind,
    required this.title,
    required this.body,
    required this.whenMs,
    required this.home,
    required this.away,
    required this.competition,
  });

  DateTime get when => DateTime.fromMillisecondsSinceEpoch(whenMs);

  factory ScheduledMatchAlert.fromJson(Map<String, dynamic> json) {
    return ScheduledMatchAlert(
      id: (json['id'] as num).toInt(),
      matchId: (json['matchId'] ?? '').toString(),
      kind: (json['kind'] ?? 'pre').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      whenMs: (json['whenMs'] as num).toInt(),
      home: (json['home'] ?? '').toString(),
      away: (json['away'] ?? '').toString(),
      competition: (json['competition'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'matchId': matchId,
        'kind': kind,
        'title': title,
        'body': body,
        'whenMs': whenMs,
        'home': home,
        'away': away,
        'competition': competition,
      };
}

/// Planifica notificaciones locales reales para los partidos de los equipos y el
/// país favorito del usuario, usando la agenda de la API de fútbol.
class MatchAlertService {
  MatchAlertService._();

  static const String _alertsKey = 'pivote_match_alerts_v1';
  static const String _shownKey = 'pivote_match_alerts_shown_v1';
  static const int _lookAheadDays = 3;
  static const int _maxAlerts = 60;

  static const List<String> _weekdays = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];

  // ── Utilidades puras (testeables) ──────────────────────────────────

  /// Hash FNV-1a de 32 bits (estable entre ejecuciones) acotado a un id válido.
  @visibleForTesting
  static int stableId(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return 100000 + (hash & 0x3FFFFFFF) % 2000000000;
  }

  /// Verdadero si [t] cae dentro del horario silencioso (`"23:00 – 07:00"`).
  @visibleForTesting
  static bool inQuietHours(DateTime t, String? raw) {
    if (raw == null) return false;
    final m = RegExp(r'(\d{1,2}):(\d{2})\D+(\d{1,2}):(\d{2})').firstMatch(raw);
    if (m == null) return false;
    final start = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
    final end = int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!);
    final cur = t.hour * 60 + t.minute;
    if (start == end) return false;
    return start < end ? (cur >= start && cur < end) : (cur >= start || cur < end);
  }

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// `Hoy 21:30 hs`, `Mañana 18:00 hs` o `viernes 28/11 · 20:00 hs`.
  static String formatWhen(DateTime when, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final time = '${_hhmm(when)} hs';
    if (_sameDay(when, ref)) return 'Hoy $time';
    if (_sameDay(when, ref.add(const Duration(days: 1)))) return 'Mañana $time';
    final day = _weekdays[when.weekday - 1];
    final dd = when.day.toString().padLeft(2, '0');
    final mm = when.month.toString().padLeft(2, '0');
    return '$day $dd/$mm · $time';
  }

  static String leadLabel(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes == 60) return '1 hora';
    if (minutes % 60 == 0) return '${minutes ~/ 60} horas';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  static String _dayWord(DateTime kickoff, DateTime now) {
    if (_sameDay(kickoff, now)) return 'hoy';
    if (_sameDay(kickoff, now.add(const Duration(days: 1)))) return 'mañana';
    return 'el ${_weekdays[kickoff.weekday - 1]}';
  }

  static String _competition(SoccerMatch m) {
    final parts = <String>[
      if (m.leagueData.name.isNotEmpty) m.leagueData.name,
      if (m.stageRound.isNotEmpty) m.stageRound,
    ];
    return parts.join(' · ');
  }

  static String _tvLine(SoccerMatch m) {
    final names = m.tvChannels
        .map((c) => c.name.trim())
        .where((n) => n.isNotEmpty)
        .take(3)
        .toList();
    if (names.isEmpty) return '';
    final inPivote = m.tvChannels.any((c) => c.hasAppChannelId);
    return '${names.join(' · ')}${inPivote ? ' (disponible en Pivote)' : ''}';
  }

  static String _reasonLine(MatchRelation rel, SoccerPreferences prefs) {
    if (rel.viaCountry && prefs.country != null) {
      return 'Lo recibís porque elegiste ${prefs.country!.name} como tu país.';
    }
    if (rel.isMain) {
      return 'Lo recibís porque ${rel.mineName} es tu equipo favorito.';
    }
    return 'Lo recibís porque seguís a ${rel.mineName}.';
  }

  /// Construye el contenido detallado de un aviso para un partido.
  @visibleForTesting
  static ({String title, String body, String bigText}) composeMessage({
    required SoccerMatch match,
    required MatchRelation relation,
    required SoccerPreferences prefs,
    required DateTime kickoff,
    required String kind,
    required Duration untilKickoff,
    required DateTime now,
  }) {
    final competition = _competition(match);
    final venue = match.venue?.formatted ?? '';
    final tv = _tvLine(match);
    final time = '${_hhmm(kickoff)} hs';
    final dayWord = _dayWord(kickoff, now);
    final reason = _reasonLine(relation, prefs);

    String title;
    String body;
    if (kind == 'day') {
      title = 'Hoy juega ${relation.mineName}';
      body = '${relation.mineName} vs ${relation.rivalName}'
          '${competition.isNotEmpty ? ' · $competition' : ''}. '
          'Arranca a las $time. Te avisamos ${leadLabel(prefs.leadMinutes)} antes.';
    } else {
      final mins = untilKickoff.inMinutes.clamp(1, 24 * 60);
      title = '${relation.mineName} juega en ${leadLabel(mins)}';
      body = '${relation.mineName} vs ${relation.rivalName}'
          '${competition.isNotEmpty ? ' · $competition' : ''}. '
          'Arranca a las $time.';
    }

    final lines = <String>[
      '${relation.mineName} vs ${relation.rivalName}',
      if (competition.isNotEmpty) 'Por: $competition',
      'Cuándo: $dayWord, $time',
      if (venue.isNotEmpty) 'Dónde: $venue',
      if (tv.isNotEmpty) 'Transmite: $tv',
      '',
      reason,
    ];

    return (title: title, body: body, bigText: lines.join('\n'));
  }

  // ── Persistencia ───────────────────────────────────────────────────

  static Future<List<ScheduledMatchAlert>> loadStored() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_alertsKey);
      if (raw == null) return [];
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => ScheduledMatchAlert.fromJson(Map<String, dynamic>.from(e)))
          .where((a) => a.when.isAfter(DateTime.now()))
          .toList()
        ..sort((a, b) => a.whenMs.compareTo(b.whenMs));
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _store(List<ScheduledMatchAlert> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alertsKey,
      jsonEncode(alerts.map((a) => a.toJson()).toList()),
    );
  }

  static Future<void> cancelAll({bool forgetShown = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_alertsKey);
      if (raw != null) {
        final list = (jsonDecode(raw) as List).whereType<Map>();
        for (final e in list) {
          final id = (e['id'] as num?)?.toInt();
          if (id != null) await NotificationService.cancelLocal(id);
        }
      }
      await prefs.remove(_alertsKey);
      if (forgetShown) await prefs.remove(_shownKey);
    } catch (e) {
      debugPrint('⚠️ MatchAlertService.cancelAll: $e');
    }
  }

  static Future<Set<String>> _loadShown() async {
    final prefs = await SharedPreferences.getInstance();
    final cutoff = DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    final raw = prefs.getStringList(_shownKey) ?? const <String>[];
    return raw.where((entry) {
      final parts = entry.split('@');
      final ms = parts.length >= 2 ? int.tryParse(parts[1]) : null;
      return ms != null && ms > cutoff;
    }).toSet();
  }

  static Future<void> _saveShown(Set<String> shown) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_shownKey, shown.toList());
  }

  // ── Sincronización ─────────────────────────────────────────────────

  static Future<List<SoccerMatch>?> _fetchUpcoming(SoccerService service) async {
    final now = DateTime.now();
    final results = await Future.wait<SoccerData?>([
      for (var i = 0; i < _lookAheadDays; i++)
        service
            .fetchMatches(
              date: i == 0
                  ? 'today'
                  : _dateKey(now.add(Duration(days: i))),
            )
            .then<SoccerData?>((d) => d)
            .catchError((Object _) => null),
    ]);
    if (results.every((r) => r == null)) return null;
    final byId = <String, SoccerMatch>{};
    for (final r in results) {
      if (r == null) continue;
      for (final m in r.matches) {
        if (m.id.isNotEmpty) byId[m.id] = m;
      }
    }
    return byId.values.toList();
  }

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Reprograma todos los avisos según las preferencias actuales.
  ///
  /// Solo programa si: el permiso del sistema está concedido, el usuario tiene
  /// habilitadas las notificaciones de eventos en vivo (`notif_live_now`) y las
  /// alertas de sus equipos están activas.
  static Future<List<ScheduledMatchAlert>> sync(
    SoccerPreferences preferences, {
    SoccerService? service,
  }) async {
    if (kIsWeb) return [];

    final sp = await SharedPreferences.getInstance();
    final eventsEnabled = sp.getBool('notif_live_now') ?? true;
    final canNotify = await NotificationService.areNotificationsEnabled();

    if (!preferences.matchAlerts ||
        !preferences.hasTargets ||
        !eventsEnabled ||
        !canNotify) {
      await cancelAll();
      return [];
    }

    await NotificationService.ensureLocalReady();

    final matches = await _fetchUpcoming(service ?? SoccerService());
    if (matches == null) {
      // Sin red: conservamos los avisos ya programados.
      return loadStored();
    }

    await cancelAll();

    final quiet = sp.getString('notif_quiet_hours');
    final shown = await _loadShown();
    final now = DateTime.now();
    final scheduled = <ScheduledMatchAlert>[];
    final lead = Duration(minutes: preferences.leadMinutes);

    final candidates = matches
        .where((m) => !m.isFinished && !m.isLive)
        .map((m) => (m, preferences.relationFor(m)))
        .where((e) => e.$2 != null)
        .toList()
      ..sort((a, b) {
        final ka = a.$1.startDateTime ?? now;
        final kb = b.$1.startDateTime ?? now;
        return ka.compareTo(kb);
      });

    for (final entry in candidates) {
      if (scheduled.length >= _maxAlerts) break;
      final match = entry.$1;
      final relation = entry.$2!;
      final kickoff = match.startDateTime;
      if (kickoff == null || !kickoff.isAfter(now)) continue;

      final home =
          match.homeTeamData.name.isNotEmpty ? match.homeTeamData.name : match.homeTeam;
      final away =
          match.awayTeamData.name.isNotEmpty ? match.awayTeamData.name : match.awayTeam;
      final competition = _competition(match);

      // 1) Resumen del día a las 09:00 (si el partido es por la tarde/noche)
      if (preferences.dayOfAlert) {
        final morning = DateTime(kickoff.year, kickoff.month, kickoff.day, 9);
        if (morning.isAfter(now) &&
            kickoff.difference(morning) >= const Duration(hours: 3) &&
            !inQuietHours(morning, quiet)) {
          final msg = composeMessage(
            match: match,
            relation: relation,
            prefs: preferences,
            kickoff: kickoff,
            kind: 'day',
            untilKickoff: kickoff.difference(morning),
            now: now,
          );
          final id = stableId('${match.id}@${kickoff.millisecondsSinceEpoch}@day');
          final ok = await NotificationService.scheduleLocal(
            id: id,
            title: msg.title,
            body: msg.body,
            bigText: msg.bigText,
            when: morning,
            payload: 'pvt_match:${match.id}',
          );
          if (ok) {
            scheduled.add(ScheduledMatchAlert(
              id: id,
              matchId: match.id,
              kind: 'day',
              title: msg.title,
              body: msg.body,
              whenMs: morning.millisecondsSinceEpoch,
              home: home,
              away: away,
              competition: competition,
            ));
          }
        }
      }

      // 2) Aviso previo al inicio
      var when = kickoff.subtract(lead);
      final shownKey = '${match.id}@${kickoff.millisecondsSinceEpoch}@pre';
      if (!when.isAfter(now)) {
        // Ya pasó la ventana: avisamos ahora solo si falta poco y no se avisó antes.
        if (kickoff.difference(now) > const Duration(minutes: 2) &&
            !shown.contains(shownKey) &&
            !inQuietHours(now, quiet)) {
          final msg = composeMessage(
            match: match,
            relation: relation,
            prefs: preferences,
            kickoff: kickoff,
            kind: 'pre',
            untilKickoff: kickoff.difference(now),
            now: now,
          );
          await NotificationService.showLocalNow(
            id: stableId(shownKey),
            title: msg.title,
            body: msg.body,
            bigText: msg.bigText,
            payload: 'pvt_match:${match.id}',
          );
          shown.add(shownKey);
        }
        continue;
      }

      if (inQuietHours(when, quiet)) continue;
      when = DateTime.fromMillisecondsSinceEpoch(when.millisecondsSinceEpoch);
      final msg = composeMessage(
        match: match,
        relation: relation,
        prefs: preferences,
        kickoff: kickoff,
        kind: 'pre',
        untilKickoff: lead,
        now: now,
      );
      final id = stableId(shownKey);
      final ok = await NotificationService.scheduleLocal(
        id: id,
        title: msg.title,
        body: msg.body,
        bigText: msg.bigText,
        when: when,
        payload: 'pvt_match:${match.id}',
      );
      if (ok) {
        scheduled.add(ScheduledMatchAlert(
          id: id,
          matchId: match.id,
          kind: 'pre',
          title: msg.title,
          body: msg.body,
          whenMs: when.millisecondsSinceEpoch,
          home: home,
          away: away,
          competition: competition,
        ));
      }
    }

    scheduled.sort((a, b) => a.whenMs.compareTo(b.whenMs));
    await _store(scheduled);
    await _saveShown(shown);
    return scheduled;
  }

  /// Envía una notificación de muestra con el formato real de los avisos.
  static Future<void> sendPreview(SoccerPreferences prefs) async {
    final stored = await loadStored();
    if (stored.isNotEmpty) {
      final a = stored.first;
      await NotificationService.showLocalNow(
        id: stableId('preview'),
        title: 'Vista previa · ${a.title}',
        body: a.body,
        bigText: '${a.body}\n\nAsí recibirás tus avisos de partidos.',
        payload: 'pvt_match:${a.matchId}',
      );
      return;
    }
    final mine = prefs.mainTeam?.displayName ??
        (prefs.allTeams.isNotEmpty ? prefs.allTeams.first.displayName : 'Tu equipo');
    await NotificationService.showLocalNow(
      id: stableId('preview'),
      title: '$mine juega en ${leadLabel(prefs.leadMinutes)}',
      body: '$mine vs Rival · Tu torneo favorito. Arranca a las 21:00 hs.',
      bigText: '$mine vs Rival\nPor: Tu torneo favorito\nCuándo: hoy, 21:00 hs\n'
          'Dónde: Estadio del partido\nTransmite: Canal en Pivote\n\n'
          'Así recibirás tus avisos cuando juegue tu equipo.',
    );
  }
}
