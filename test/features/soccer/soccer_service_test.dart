import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';

void main() {
  tearDown(() {
    AppRemoteConfigService.clear();
    SoccerService.resetPrefetch();
  });

  group('SoccerService URL normalization', () {
    const expectedBase = 'https://apipro-pivo.provip.workers.dev/api/v1/matches';

    test('remueve ?date=today y fragmentos de matchesApiUrl', () {
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
        ),
        expectedBase,
      );
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev/api/v1/matches/?date=2026-11-21#top',
        ),
        expectedBase,
      );
    });

    test('normaliza origen solo, /api/v1, /api/v1/live y esquema faltante', () {
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev',
        ),
        expectedBase,
      );
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev/',
        ),
        expectedBase,
      );
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev/api/v1',
        ),
        expectedBase,
      );
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'https://apipro-pivo.provip.workers.dev/api/v1/live',
        ),
        expectedBase,
      );
      expect(
        SoccerService.normalizeMatchesBaseUrl(
          'apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
        ),
        expectedBase,
      );
    });

    test('construye URIs válidas de jornada y detalle sin duplicar query', () {
      const configuredWithQuery =
          'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today';

      expect(
        SoccerService.buildMatchesUri(configuredWithQuery, 'today').toString(),
        'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
      );
      expect(
        SoccerService.buildMatchesUri(configuredWithQuery, '2026-11-20')
            .toString(),
        'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=2026-11-20',
      );
      expect(
        SoccerService.buildMatchDetailUri(configuredWithQuery, 'pm:eijbgjf')
            .toString(),
        'https://apipro-pivo.provip.workers.dev/api/v1/matches/pm%3Aeijbgjf',
      );
    });
  });

  group('SoccerService HTTP & JSON parsing', () {
    test('fetchMatches normaliza URL, decodifica UTF-8 y parsea partidos', () async {
      AppRemoteConfigService.setConfigForTesting({
        'matchesApiUrl':
            'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
        'sendAuthTokenToWorkers': false,
      });

      late Uri requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        final payload = {
          'ok': true,
          'data': {
            'date': '2026-11-21',
            'summary': {
              'totalMatches': 2,
              'liveMatches': 1,
              'finishedMatches': 1,
              'upcomingMatches': 0,
              'leaguesCount': 1,
            },
            'leagues': [
              {
                'league': {
                  'id': 'liga-profesional',
                  'canonicalSlug': 'liga-profesional',
                  'name': 'Liga Profesional Argentina',
                  'countryName': 'Argentina',
                  'logo': 'https://api.promiedos.com.ar/images/league/hc/4',
                },
                'liveCount': 1,
                'matchesCount': 2,
                'matches': [
                  {
                    'id': 'pm:live1',
                    'dateIso': '2026-11-21T20:00:00.000Z',
                    'dateLocalAr': '2026-11-21',
                    'timeLocalAr': '17:00',
                    'league': {
                      'id': 'liga-profesional',
                      'name': 'Liga Profesional Argentina',
                      'countryName': 'Argentina',
                    },
                    'status': {
                      'state': 'LIVE',
                      'code': '2',
                      'label': 'Primer Tiempo',
                      'shortLabel': '1°',
                      'minute': 25,
                      'minuteDisplay': "25'",
                      'period': 1,
                      'isLive': true,
                      'isFinished': false,
                    },
                    'home': {
                      'id': 'pm-ihc',
                      'name': 'Vélez Sarsfield',
                      'shortName': 'Vélez',
                      'score': 2,
                      'redCards': 0,
                    },
                    'away': {
                      'id': 'pm-fhid',
                      'name': 'Peñarol Atlético',
                      'shortName': 'Peñarol',
                      'score': 1,
                      'redCards': 0,
                    },
                    'goals': [
                      {
                        'teamSide': 'home',
                        'playerName': 'Nicolás Fernández',
                        'playerShortName': 'Fernández',
                        'minute': 18,
                        'minuteDisplay': "18'",
                        'isPenalty': false,
                        'isOwnGoal': false,
                      },
                    ],
                    'cards': [
                      {
                        'teamSide': 'away',
                        'cardType': 'second_yellow',
                        'playerName': 'Martín Pérez',
                        'minute': 22,
                        'minuteDisplay': "22'",
                      },
                    ],
                    'broadcasts': [
                      {
                        'id': 'espnpremium',
                        'name': 'ESPN Premium',
                        'mapped': true,
                      },
                    ],
                  },
                  {
                    'id': 'pm:canc1',
                    'dateIso': '2026-11-21T18:00:00.000Z',
                    'dateLocalAr': '2026-11-21',
                    'timeLocalAr': '15:00',
                    'league': {
                      'id': 'liga-profesional',
                      'name': 'Liga Profesional Argentina',
                    },
                    'status': {
                      'state': 'CANCELLED',
                      'label': 'Cancelado',
                      'isLive': false,
                      'isFinished': true,
                    },
                    'home': {'id': 'pm-1', 'name': 'Local', 'score': 0},
                    'away': {'id': 'pm-2', 'name': 'Visita', 'score': 0},
                  },
                ],
              },
            ],
          },
        };

        // Simular servidor sin `; charset=utf-8` en Content-Type (como Cloudflare Worker)
        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = SoccerService(client: client);
      final result = await service.fetchMatches(date: 'today');

      expect(
        requestedUri.toString(),
        'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
      );
      expect(result.matches, hasLength(2));
      expect(result.matches.first.homeTeam, 'Vélez Sarsfield');
      expect(result.matches.first.awayTeam, 'Peñarol Atlético');
      expect(result.matches.first.goals.first.playerName, 'Nicolás Fernández');
      expect(result.matches.first.isLive, isTrue);
      expect(result.matches.first.cards.first.isRed, isTrue);
      expect(result.matches.first.tvChannels.first.id, 'espnpremium');
      expect(result.matches.last.isFinished, isTrue);
    });

    test('fetchMatchDetail consulta /{id} limpio y parsea detalle completo', () async {
      AppRemoteConfigService.setConfigForTesting({
        'matchesApiUrl':
            'https://apipro-pivo.provip.workers.dev/api/v1/matches?date=today',
        'sendAuthTokenToWorkers': false,
      });

      late Uri requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        final payload = {
          'ok': true,
          'data': {
            'match': {
              'id': 'pm:eijbgjf',
              'dateIso': '2026-11-21T18:00:00.000Z',
              'dateLocalAr': '2026-11-21',
              'timeLocalAr': '15:00',
              'stageRound': 'Octavos de Final',
              'league': {
                'id': 'liga-profesional',
                'name': 'Liga Profesional Argentina',
              },
              'status': {
                'state': 'FT',
                'label': 'Finalizado',
                'shortLabel': 'Final',
                'minute': 90,
                'minuteDisplay': "90'",
                'isLive': false,
                'isFinished': true,
              },
              'home': {'id': 'pm-hcbh', 'name': 'Defensa y Justicia', 'score': 0},
              'away': {'id': 'pm-jafb', 'name': 'Barracas Central', 'score': 1},
            },
            'gameInfo': [
              {'label': 'Árbitro', 'value': 'Pablo Echavarría'},
            ],
            'referee': 'Pablo Echavarría',
            'attendance': 12500,
            'events': [
              {
                'type': 'goal',
                'teamSide': 'away',
                'minute': 29,
                'minuteDisplay': "29'",
                'playerName': 'Norberto Briasco',
                'secondaryPlayerName': 'Iván Tapia',
              },
            ],
            'statistics': [
              {
                'key': 'posesion',
                'label': 'Posesión',
                'homeValue': '64%',
                'awayValue': '36%',
                'homeNumeric': 64,
                'awayNumeric': 36,
                'homePct': 64,
                'awayPct': 36,
              },
            ],
          },
        };

        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = SoccerService(client: client);
      final detail = await service.fetchMatchDetail('pm:eijbgjf');

      expect(
        requestedUri.toString(),
        'https://apipro-pivo.provip.workers.dev/api/v1/matches/pm%3Aeijbgjf',
      );
      expect(detail.match.id, 'pm:eijbgjf');
      expect(detail.referee, 'Pablo Echavarría');
      expect(detail.attendance, '12500');
      expect(detail.events.first.secondaryPlayerName, 'Iván Tapia');
      expect(detail.statistics.first.homePct, 64);
    });

    test('propaga mensaje de error de la API cuando status != 200', () async {
      AppRemoteConfigService.setConfigForTesting({
        'matchesApiUrl': 'https://apipro-pivo.provip.workers.dev/api/v1/matches',
        'sendAuthTokenToWorkers': false,
      });

      final client = MockClient((_) async {
        return http.Response.bytes(
          utf8.encode(jsonEncode({'ok': false, 'error': 'Invalid date format'})),
          400,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = SoccerService(client: client);
      await expectLater(
        service.fetchMatches(date: 'bad-date'),
        throwsA(
          predicate<Exception>(
            (e) => e.toString().contains('Invalid date format'),
          ),
        ),
      );
    });
  });
}
