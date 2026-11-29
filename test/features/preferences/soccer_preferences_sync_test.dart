import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';

SoccerMatch _makeMatch({
  required String homeId,
  required String homeName,
  required String awayId,
  required String awayName,
  String leagueId = 'liga_ar',
  String leagueName = 'Liga Profesional',
}) {
  return SoccerMatch.fromJson({
    'id': 'm_${homeId}_$awayId',
    'timeLocalAr': '21:00',
    'league': {
      'id': leagueId,
      'name': leagueName,
      'countryName': 'Argentina',
    },
    'status': {
      'state': 'SCHEDULED',
      'label': 'Programado',
      'isLive': false,
      'isFinished': false,
    },
    'home': {
      'id': homeId,
      'name': homeName,
      'shortName': homeName,
    },
    'away': {
      'id': awayId,
      'name': awayName,
      'shortName': awayName,
    },
  });
}

void main() {
  group('SoccerPreferences serialización y matching', () {
    test('serializa y deserializa club principal, equipos, país, ligas y alertas',
        () {
      const prefs = SoccerPreferences(
        mainTeam: PrefTeam(
          id: 'boca',
          name: 'Boca Juniors',
          shortName: 'Boca',
          leagueName: 'Liga Profesional',
        ),
        teams: [
          PrefTeam(id: 'liverpool', name: 'Liverpool', leagueName: 'Premier League'),
        ],
        country: PrefCountry(
          code: 'ar',
          name: 'Argentina',
          flag: 'AR',
          aliases: ['Seleccion Argentina'],
        ),
        leagues: [
          PrefLeague(
            id: 'liga_ar',
            name: 'Liga Profesional',
            country: 'Argentina',
          ),
        ],
        matchAlerts: true,
        leadMinutes: 60,
        dayOfAlert: false,
        includeNationalTeam: true,
        nudgeDismissed: true,
        updatedAtMs: 1700000000000,
      );

      final restored = SoccerPreferences.fromJson(prefs.toJson());
      expect(restored.mainTeam?.id, 'boca');
      expect(restored.mainTeam?.name, 'Boca Juniors');
      expect(restored.teams.map((t) => t.id).toList(), ['liverpool']);
      expect(restored.country?.code, 'ar');
      expect(restored.leagues.map((l) => l.id).toList(), ['liga_ar']);
      expect(restored.leadMinutes, 60);
      expect(restored.dayOfAlert, isFalse);
      expect(restored.nudgeDismissed, isTrue);
      expect(restored.updatedAtMs, 1700000000000);
    });

    test('relationFor y followsLeague hacen match por ID y fallback exacto por nombre normalizado',
        () {
      const prefs = SoccerPreferences(
        mainTeam: PrefTeam(id: 'old_id_1', name: 'Atlético Tucumán'),
        teams: [PrefTeam(id: 'old_id_2', name: 'Racing Club')],
        leagues: [PrefLeague(id: 'old_league', name: 'Copa Libertadores')],
      );

      final mainByNewId = _makeMatch(
        homeId: 'new_id_99',
        homeName: 'Atletico Tucuman',
        awayId: 'other',
        awayName: 'Rival FC',
        leagueId: 'new_league',
        leagueName: 'Copa Libertadores',
      );

      final relation = prefs.relationFor(mainByNewId);
      expect(relation, isNotNull);
      expect(relation!.isMain, isTrue);
      expect(relation.homeIsMine, isTrue);
      expect(
        prefs.followsLeague('new_league', leagueName: 'copa libertadores'),
        isTrue,
      );
    });
  });

  group('SoccerPreferencesProvider.resolveMergedPreferences', () {
    const teamBoca = PrefTeam(id: 'boca', name: 'Boca Juniors');
    const teamRiver = PrefTeam(id: 'river', name: 'River Plate');

    test('prefiere remoto si tiene updatedAtMs mayor y no hay sync pendiente local',
        () {
      const local = SoccerPreferences(mainTeam: teamBoca, updatedAtMs: 100);
      const remote = SoccerPreferences(mainTeam: teamRiver, updatedAtMs: 250);

      final res = SoccerPreferencesProvider.resolveMergedPreferences(
        local: local,
        remote: remote,
        hasPendingLocalSync: false,
      );

      expect(res.merged.mainTeam?.id, 'river');
      expect(res.shouldPushRemote, isFalse);
    });

    test('prefiere local y marca push cuando hay cambios offline pendientes más recientes',
        () {
      const local = SoccerPreferences(mainTeam: teamBoca, updatedAtMs: 300);
      const remote = SoccerPreferences(mainTeam: teamRiver, updatedAtMs: 250);

      final res = SoccerPreferencesProvider.resolveMergedPreferences(
        local: local,
        remote: remote,
        hasPendingLocalSync: true,
      );

      expect(res.merged.mainTeam?.id, 'boca');
      expect(res.shouldPushRemote, isTrue);
    });

    test('restaura remoto aunque updatedAtMs sea 0 si el estado local está vacío',
        () {
      const local = SoccerPreferences.empty;
      const remote = SoccerPreferences(mainTeam: teamBoca, updatedAtMs: 0);

      final res = SoccerPreferencesProvider.resolveMergedPreferences(
        local: local,
        remote: remote,
        hasPendingLocalSync: false,
      );

      expect(res.merged.mainTeam?.id, 'boca');
      expect(res.shouldPushRemote, isFalse);
    });

    test('sube preferencias locales cuando la nube aún no tiene perfilFutbol',
        () {
      const local = SoccerPreferences(mainTeam: teamBoca, updatedAtMs: 500);

      final res = SoccerPreferencesProvider.resolveMergedPreferences(
        local: local,
        remote: null,
        hasPendingLocalSync: false,
      );

      expect(res.merged.mainTeam?.id, 'boca');
      expect(res.shouldPushRemote, isTrue);
    });
  });
}
