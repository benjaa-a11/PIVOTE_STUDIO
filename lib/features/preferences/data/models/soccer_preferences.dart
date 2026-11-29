import 'package:pivote/features/soccer/data/models/soccer_models.dart';

/// Normaliza texto para comparar sin tildes, mayúsculas ni espacios duplicados.
String normalizeSoccerText(String input) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final idx = from.indexOf(ch);
    buffer.write(idx >= 0 ? to[idx] : ch);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

class PrefTeam {
  final String id;
  final String name;
  final String shortName;
  final String? logoUrl;
  final String leagueName;

  const PrefTeam({
    required this.id,
    required this.name,
    this.shortName = '',
    this.logoUrl,
    this.leagueName = '',
  });

  String get displayName => shortName.isNotEmpty ? shortName : name;

  factory PrefTeam.fromSoccerTeam(SoccerTeam team, {String leagueName = ''}) {
    return PrefTeam(
      id: team.id,
      name: team.name,
      shortName: team.shortName == team.name ? '' : team.shortName,
      logoUrl: team.logoUrl,
      leagueName: leagueName,
    );
  }

  factory PrefTeam.fromJson(Map<String, dynamic> json) {
    return PrefTeam(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      shortName: (json['shortName'] ?? '').toString(),
      logoUrl: json['logoUrl']?.toString(),
      leagueName: (json['leagueName'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'shortName': shortName,
        'logoUrl': logoUrl,
        'leagueName': leagueName,
      };

  @override
  bool operator ==(Object other) => other is PrefTeam && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class PrefLeague {
  final String id;
  final String name;
  final String country;
  final String? logoUrl;

  const PrefLeague({
    required this.id,
    required this.name,
    this.country = '',
    this.logoUrl,
  });

  factory PrefLeague.fromSoccerLeague(SoccerLeague league) {
    return PrefLeague(
      id: league.id,
      name: league.name,
      country: league.country,
      logoUrl: league.logoUrl,
    );
  }

  factory PrefLeague.fromJson(Map<String, dynamic> json) {
    return PrefLeague(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      country: (json['country'] ?? '').toString(),
      logoUrl: json['logoUrl']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'country': country,
        'logoUrl': logoUrl,
      };

  @override
  bool operator ==(Object other) => other is PrefLeague && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class PrefCountry {
  final String code;
  final String name;
  final String flag;
  final List<String> aliases;

  const PrefCountry({
    required this.code,
    required this.name,
    required this.flag,
    this.aliases = const [],
  });

  factory PrefCountry.fromJson(Map<String, dynamic> json) {
    return PrefCountry(
      code: (json['code'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      flag: (json['flag'] ?? '').toString(),
      aliases: (json['aliases'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'flag': flag,
        'aliases': aliases,
      };

  Set<String> get normalizedNames => {
        normalizeSoccerText(name),
        ...aliases.map(normalizeSoccerText),
      };
}

/// Relación entre un partido y las preferencias del usuario.
class MatchRelation {
  final bool homeIsMine;
  final bool isMain;
  final bool viaCountry;
  final String mineName;
  final String rivalName;

  const MatchRelation({
    required this.homeIsMine,
    required this.isMain,
    required this.viaCountry,
    required this.mineName,
    required this.rivalName,
  });
}

class SoccerPreferences {
  static const Object _unset = Object();

  final PrefTeam? mainTeam;
  final List<PrefTeam> teams;
  final PrefCountry? country;
  final List<PrefLeague> leagues;
  final bool matchAlerts;
  final int leadMinutes;
  final bool dayOfAlert;
  final bool includeNationalTeam;
  final bool nudgeDismissed;
  final int updatedAtMs;

  const SoccerPreferences({
    this.mainTeam,
    this.teams = const [],
    this.country,
    this.leagues = const [],
    this.matchAlerts = true,
    this.leadMinutes = 30,
    this.dayOfAlert = true,
    this.includeNationalTeam = true,
    this.nudgeDismissed = false,
    this.updatedAtMs = 0,
  });

  static const SoccerPreferences empty = SoccerPreferences();

  /// Equipo principal + equipos seguidos, sin duplicados (principal primero).
  List<PrefTeam> get allTeams {
    final result = <PrefTeam>[];
    final seen = <String>{};
    if (mainTeam != null && seen.add(mainTeam!.id)) result.add(mainTeam!);
    for (final t in teams) {
      if (seen.add(t.id)) result.add(t);
    }
    return result;
  }

  Set<String> get teamIds => allTeams.map((t) => t.id).toSet();

  bool get hasTeams => allTeams.isNotEmpty;

  bool get hasNationalTarget => country != null && includeNationalTeam;

  bool get hasTargets => hasTeams || hasNationalTarget;

  bool get isEmpty =>
      mainTeam == null && teams.isEmpty && country == null && leagues.isEmpty;

  bool followsLeague(String leagueId, {String leagueName = ''}) {
    if (leagueId.isNotEmpty && leagues.any((l) => l.id == leagueId)) {
      return true;
    }
    if (leagueName.isNotEmpty) {
      final norm = normalizeSoccerText(leagueName);
      if (norm.isNotEmpty &&
          leagues.any((l) => normalizeSoccerText(l.name) == norm)) {
        return true;
      }
    }
    return false;
  }

  SoccerPreferences copyWith({
    Object? mainTeam = _unset,
    List<PrefTeam>? teams,
    Object? country = _unset,
    List<PrefLeague>? leagues,
    bool? matchAlerts,
    int? leadMinutes,
    bool? dayOfAlert,
    bool? includeNationalTeam,
    bool? nudgeDismissed,
    int? updatedAtMs,
  }) {
    return SoccerPreferences(
      mainTeam: identical(mainTeam, _unset)
          ? this.mainTeam
          : mainTeam as PrefTeam?,
      teams: teams ?? this.teams,
      country: identical(country, _unset)
          ? this.country
          : country as PrefCountry?,
      leagues: leagues ?? this.leagues,
      matchAlerts: matchAlerts ?? this.matchAlerts,
      leadMinutes: leadMinutes ?? this.leadMinutes,
      dayOfAlert: dayOfAlert ?? this.dayOfAlert,
      includeNationalTeam: includeNationalTeam ?? this.includeNationalTeam,
      nudgeDismissed: nudgeDismissed ?? this.nudgeDismissed,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  /// 0 = no coincide · 1 = equipo seguido · 2 = equipo principal · 3 = país.
  int _reasonFor(String teamId, String teamName) {
    if (teamId.isNotEmpty) {
      if (mainTeam?.id == teamId) return 2;
      if (teamIds.contains(teamId)) return 1;
    }
    final normName = teamName.isNotEmpty ? normalizeSoccerText(teamName) : '';
    if (normName.isNotEmpty) {
      if (mainTeam != null && normalizeSoccerText(mainTeam!.name) == normName) {
        return 2;
      }
      if (allTeams.any((t) => normalizeSoccerText(t.name) == normName)) {
        return 1;
      }
      if (hasNationalTarget && country!.normalizedNames.contains(normName)) {
        return 3;
      }
    }
    return 0;
  }

  MatchRelation? relationFor(SoccerMatch m) {
    final homeName =
        m.homeTeamData.name.isNotEmpty ? m.homeTeamData.name : m.homeTeam;
    final awayName =
        m.awayTeamData.name.isNotEmpty ? m.awayTeamData.name : m.awayTeam;
    final homeReason = _reasonFor(m.homeTeamData.id, homeName);
    final awayReason = _reasonFor(m.awayTeamData.id, awayName);
    if (homeReason == 0 && awayReason == 0) return null;

    final homeMine = homeReason >= awayReason;
    final reason = homeMine ? homeReason : awayReason;
    return MatchRelation(
      homeIsMine: homeMine,
      isMain: reason == 2,
      viaCountry: reason == 3,
      mineName: homeMine ? homeName : awayName,
      rivalName: homeMine ? awayName : homeName,
    );
  }

  bool involves(SoccerMatch m) => relationFor(m) != null;

  factory SoccerPreferences.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) parser,
    ) {
      if (raw is! List) return <T>[];
      return raw
          .whereType<Map>()
          .map((e) => parser(Map<String, dynamic>.from(e)))
          .toList();
    }

    return SoccerPreferences(
      mainTeam: json['mainTeam'] is Map
          ? PrefTeam.fromJson(Map<String, dynamic>.from(json['mainTeam'] as Map))
          : null,
      teams: parseList(json['teams'], PrefTeam.fromJson)
          .where((t) => t.id.isNotEmpty)
          .toList(),
      country: json['country'] is Map
          ? PrefCountry.fromJson(Map<String, dynamic>.from(json['country'] as Map))
          : null,
      leagues: parseList(json['leagues'], PrefLeague.fromJson)
          .where((l) => l.id.isNotEmpty)
          .toList(),
      matchAlerts: json['matchAlerts'] != false,
      leadMinutes: (json['leadMinutes'] as num?)?.toInt() ?? 30,
      dayOfAlert: json['dayOfAlert'] != false,
      includeNationalTeam: json['includeNationalTeam'] != false,
      nudgeDismissed: json['nudgeDismissed'] == true,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'mainTeam': mainTeam?.toJson(),
        'teams': teams.map((t) => t.toJson()).toList(),
        'country': country?.toJson(),
        'leagues': leagues.map((l) => l.toJson()).toList(),
        'matchAlerts': matchAlerts,
        'leadMinutes': leadMinutes,
        'dayOfAlert': dayOfAlert,
        'includeNationalTeam': includeNationalTeam,
        'nudgeDismissed': nudgeDismissed,
        'updatedAtMs': updatedAtMs,
      };
}
