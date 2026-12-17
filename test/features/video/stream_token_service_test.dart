import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_token_service.dart';

void main() {
  group('Channel & StreamSource tokenized MPD parsing', () {
    test('parses Firestore tokenized channel with k1, k2, mpd_suffix (no base64_code/server_number needed)', () {
      final json = {
        'id': 'espn2_auto',
        'name': 'ESPN 2',
        'category': 'Deportes',
        'logoUrl': ['https://example.com/espn2.png'],
        'streamUrl': [
          {
            'k1': 'd079ffa3757e8335611fc48be6ba47ff',
            'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
            'mpd_suffix': '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
          },
        ],
      };

      final channel = Channel.fromJson(json);

      expect(channel.id, equals('espn2_auto'));
      expect(channel.hasTokenizedStreams, isTrue);
      expect(channel.streamUrl, hasLength(1));

      final stream = channel.streamUrl.first;
      expect(stream.isTokenized, isTrue);
      expect(stream.isDash, isTrue);
      expect(stream.isHls, isFalse);
      expect(stream.hasDrm, isTrue);
      expect(stream.k1, equals('d079ffa3757e8335611fc48be6ba47ff'));
      expect(stream.k2, equals('05059d1cb21b6708a55e9c26fb38e2f3'));
      expect(
        stream.mpdSuffix,
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
      expect(
        stream.effectiveClearkeys,
        equals({
          'd079ffa3757e8335611fc48be6ba47ff':
              '05059d1cb21b6708a55e9c26fb38e2f3',
        }),
      );
      expect(
        channel.getStreamType(stream.mpdSuffix!),
        equals(StreamType.dash),
      );

      // Round-trip serialization preserves mpd_suffix
      final reparsed = Channel.fromJson(channel.toJson());
      expect(
        reparsed.streamUrl.first.mpdSuffix,
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
    });

    test('supports Channel.fromFirestore with docId fallback', () {
      final channel = Channel.fromFirestore('doc_espn2', {
        'name': 'ESPN 2',
        'streamUrl': [
          {
            'k1': 'd079ffa3757e8335611fc48be6ba47ff',
            'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
            'mpd_suffix': 'live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
          },
        ],
      });

      expect(channel.id, equals('doc_espn2'));
      expect(
        channel.streamUrl.first.mpdSuffix,
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
    });

    test('coexists cleanly with HLS, direct MPD and string servers in the same channel', () {
      final channel = Channel.fromJson({
        'id': 'mixed_channel',
        'name': 'ESPN 2 Mix',
        'streamUrl': [
          {
            'label': 'Auto Token',
            'k1': 'd079ffa3757e8335611fc48be6ba47ff',
            'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
            'mpd_suffix': '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
          },
          {
            'label': 'HLS Backup',
            'url': 'https://cdn.example.com/live/espn2.m3u8',
          },
          {
            'label': 'Direct DASH',
            'url': 'https://direct.example.com/live/manifest.mpd',
            'k1': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            'k2': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          },
          'https://legacy.example.com/channel.m3u8|Referer=https://legacy.example.com/',
        ],
      });

      expect(channel.streamUrl, hasLength(4));

      expect(channel.streamUrl[0].isTokenized, isTrue);
      expect(channel.streamUrl[0].isDash, isTrue);
      expect(channel.streamUrl[0].isHls, isFalse);

      expect(channel.streamUrl[1].isTokenized, isFalse);
      expect(channel.streamUrl[1].isHls, isTrue);
      expect(channel.streamUrl[1].isDash, isFalse);

      expect(channel.streamUrl[2].isTokenized, isFalse);
      expect(channel.streamUrl[2].isDash, isTrue);
      expect(channel.streamUrl[2].hasDrm, isTrue);
      expect(channel.streamUrl[2].url,
          equals('https://direct.example.com/live/manifest.mpd'));

      expect(channel.streamUrl[3].isTokenized, isFalse);
      expect(channel.streamUrl[3].isHls, isTrue);
      expect(channel.streamUrl[3].headers?['Referer'],
          equals('https://legacy.example.com/'));
    });

    test('normalizes mpd_suffix even if a full tokenized URL was pasted by mistake', () {
      expect(
        StreamSource.normalizeMpdSuffix(
          'https://edge-live09-hr.cvattv.com.ar/tok_old123/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
      expect(
        StreamSource.normalizeMpdSuffix(
          '/tok_expired999/live/c3eds/TYC/SA_Live_dash_enc/TYC.mpd',
        ),
        equals('/live/c3eds/TYC/SA_Live_dash_enc/TYC.mpd'),
      );
      expect(
        StreamSource.normalizeMpdSuffix('live/c4eds/FOX/manifest.mpd'),
        equals('/live/c4eds/FOX/manifest.mpd'),
      );
    });

    test('does not inject conflicting smart headers from leftover url when mpd_suffix is set', () {
      final source = StreamSource.fromJson({
        'url': 'https://edge-mix01-ros.cvattv.com.ar/old/manifest.mpd',
        'mpd_suffix': '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        'k1': 'd079ffa3757e8335611fc48be6ba47ff',
        'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
      });

      expect(source.isTokenized, isTrue);
      expect(source.headers, isNull);
    });

    test('auto-detects a path-only Flow MPD placed in the url field', () {
      const path = '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd';
      final channel = Channel.fromJson({
        'id': 'espn',
        'name': 'ESPN',
        'streamUrl': [
          {
            'url': path,
            'k1': 'd079ffa3757e8335611fc48be6ba47ff',
            'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
          },
        ],
      });

      final stream = channel.streamUrl.single;
      expect(channel.hasTokenizedStreams, isTrue);
      expect(stream.isTokenized, isTrue);
      expect(stream.mpdSuffix, equals(path));
      expect(stream.url, equals(path));
      expect(stream.isDash, isTrue);
      expect(stream.isHls, isFalse);
      expect(stream.effectiveClearkeys, equals({
        'd079ffa3757e8335611fc48be6ba47ff':
            '05059d1cb21b6708a55e9c26fb38e2f3',
      }));
      expect(channel.getStreamType(path), equals(StreamType.dash));
    });

    test('accepts path-only MPDs with or without the leading slash', () {
      expect(
        StreamSource.normalizeMpdSuffixFromUrl(
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
        equals('/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
      expect(
        StreamSource.normalizeMpdSuffixFromUrl(
          'live/c4eds/FOX/manifest.mpd',
        ),
        equals('/live/c4eds/FOX/manifest.mpd'),
      );
    });

    test('promotes a legacy full Flow tok_ URL from url to mpd_suffix', () {
      final stream = StreamSource.fromJson({
        'url': 'https://edge-live02-hr.cvattv.com.ar/tok_viejo123'
            '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        'k1': 'd079ffa3757e8335611fc48be6ba47ff',
        'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
      });

      expect(stream.isTokenized, isTrue);
      expect(
        stream.mpdSuffix,
        equals('/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd'),
      );
      expect(stream.hasDrm, isTrue);
    });

    test('leaves complete MPD and HLS links untouched', () {
      final directMpd = StreamSource.fromJson({
        'url': 'https://cdn.ejemplo.com/live/manifest.mpd',
      });
      expect(directMpd.isTokenized, isFalse);
      expect(directMpd.url, equals('https://cdn.ejemplo.com/live/manifest.mpd'));
      expect(directMpd.isDash, isTrue);

      final triggerMpd = StreamSource.fromJson({
        'url': StreamTokenService.fixedTriggerUrl,
      });
      expect(triggerMpd.isTokenized, isFalse);
      expect(triggerMpd.url, equals(StreamTokenService.fixedTriggerUrl));

      final hls = StreamSource.fromJson({
        'url': 'https://cdn.ejemplo.com/live/canal.m3u8',
      });
      expect(hls.isTokenized, isFalse);
      expect(hls.isHls, isTrue);
      expect(hls.url, equals('https://cdn.ejemplo.com/live/canal.m3u8'));
    });

    test('detects path-only MPDs in string servers and root-level url', () {
      final fromStringList = Channel.fromJson({
        'streamUrl': [
          '/live/c3eds/TYC/SA_Live_dash_enc/TYC.mpd',
        ],
      });
      expect(fromStringList.streamUrl.single.isTokenized, isTrue);
      expect(
        fromStringList.streamUrl.single.mpdSuffix,
        equals('/live/c3eds/TYC/SA_Live_dash_enc/TYC.mpd'),
      );

      final fromRoot = Channel.fromJson({
        'url': '/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd',
        'k1': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        'k2': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      });
      expect(fromRoot.streamUrl.single.isTokenized, isTrue);
      expect(
        fromRoot.streamUrl.single.mpdSuffix,
        equals('/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd'),
      );
    });
  });

  group('StreamTokenService pure helpers', () {
    test('trigger NEVER depends on base64_code or server_number', () {
      final service = StreamTokenService();
      final channel = Channel.fromJson({
        'id': 'legacy_fields',
        'name': 'Legacy',
        'base64_code': 'RVNQTjJfQXJn',
        'server_number': 7,
        'streamUrl': [
          {
            'mpd_suffix': '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
            'base64_code': 'VHlDX1Nwb3J0cw',
            'server_number': 5,
          },
        ],
      });

      // Los campos legacy siguen leyéndose como datos de Firestore...
      expect(channel.base64Code, equals('RVNQTjJfQXJn'));
      expect(channel.serverNumber, equals(7));
      expect(channel.streamUrl.first.base64Code, equals('VHlDX1Nwb3J0cw'));
      expect(channel.streamUrl.first.serverNumber, equals(5));

      // ...pero NO alteran en absoluto la URL trigger.
      expect(service.triggerUri.toString(), StreamTokenService.fixedTriggerUrl);
      expect(
        service.triggerUri,
        equals(Uri.parse(
          'https://chromecast.cvattv.com.ar/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        )),
      );
    });

    test('fixedTriggerUrl is always the Viajar URL', () {
      expect(
        StreamTokenService.fixedTriggerUrl,
        equals(
          'https://chromecast.cvattv.com.ar/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        ),
      );
    });

    test('trigger URL is always the same regardless of channel mpd_suffix', () {
      final service = StreamTokenService();

      // The trigger URI is always Viajar, regardless of channel
      expect(
        service.triggerUri,
        equals(Uri.parse(
          'https://chromecast.cvattv.com.ar/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        )),
      );
    });

    test('extracts host+token from redirect (even with :443) and swaps only the tail', () {
      final jwtPayload = base64Url.encode(
        utf8.encode('{"exp":"1800000000","path":"/live/c6eds/Viajar/"}'),
      );
      final jwtToken = 'tok_eyJhbGciOiJIUzUxMiJ9.$jwtPayload.sig';
      final redirected = Uri.parse(
        'https://edge-live09-hr.cvattv.com.ar:443/$jwtToken'
        '/live/c6eds/Viajar/SA_Live_dash_enc/Viajar.mpd',
      );

      expect(StreamTokenService.extractToken(redirected), equals(jwtToken));

      final grant = StreamTokenService.grantFromRedirect(
        redirected,
        obtainedAt: DateTime(2026, 1, 1),
      );
      expect(grant, isNotNull);
      expect(grant!.scheme, equals('https'));
      expect(grant.authority, equals('edge-live09-hr.cvattv.com.ar'));
      expect(grant.token, equals(jwtToken));
      expect(grant.expiresAt, isNotNull);
      expect(
        grant.expiresAt!.toUtc().millisecondsSinceEpoch,
        equals(1800000000 * 1000),
      );

      // El suffix de Viajar del Location NO se reutiliza: se cambia por el
      // mpd_suffix del canal, conservando host y token exactamente.
      expect(
        StreamTokenService.composeMpdUrl(
          grant,
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
        equals(
          'https://edge-live09-hr.cvattv.com.ar/$jwtToken'
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
    });

    test('grantFromRedirect returns null when there is no tok_ segment', () {
      expect(
        StreamTokenService.grantFromRedirect(
          Uri.parse('https://edge-live02-sl.cvattv.com.ar/error/503'),
        ),
        isNull,
      );
    });

    test('composeMpdUrl swaps mpd_suffix while preserving host+token', () {
      // Simulates: get token from Viajar redirect, then swap suffix for ESPN
      final grant = StreamTokenGrant(
        scheme: 'https',
        authority: 'edge-live02-sl.cvattv.com.ar',
        token: 'tok_eyJhbGciOiJIUzUxMiJ9.eyJleHAiOiIxNzk1NTAyMzI2In0.sig',
        obtainedAt: DateTime(2026, 1, 1),
      );

      // ESPN2 suffix
      expect(
        StreamTokenService.composeMpdUrl(
          grant,
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
        equals(
          'https://edge-live02-sl.cvattv.com.ar/'
          'tok_eyJhbGciOiJIUzUxMiJ9.eyJleHAiOiIxNzk1NTAyMzI2In0.sig'
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );

      // TyC Sports suffix
      expect(
        StreamTokenService.composeMpdUrl(
          grant,
          '/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd',
        ),
        equals(
          'https://edge-live02-sl.cvattv.com.ar/'
          'tok_eyJhbGciOiJIUzUxMiJ9.eyJleHAiOiIxNzk1NTAyMzI2In0.sig'
          '/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd',
        ),
      );

      // Viajar suffix (original from redirect - would work too)
      expect(
        StreamTokenService.composeMpdUrl(
          grant,
          '/live/c6eds/Viajar/SA_Live_dash_enc/Viajar.mpd',
        ),
        equals(
          'https://edge-live02-sl.cvattv.com.ar/'
          'tok_eyJhbGciOiJIUzUxMiJ9.eyJleHAiOiIxNzk1NTAyMzI2In0.sig'
          '/live/c6eds/Viajar/SA_Live_dash_enc/Viajar.mpd',
        ),
      );
    });
  });

  group('StreamTokenService HTTP redirect — fixed Viajar trigger, global cache', () {
    late HttpServer server;
    late int requestCount;
    late int finalEdgeCount;
    late String currentToken;
    late int triggerStatus;
    late int finalEdgeStatus;
    late bool multiHop;
    late bool rejectReferer;
    late bool locationWithoutToken;
    late int failFirstAttempts;
    Map<String, String>? capturedTriggerHeaders;

    Channel buildChannel({
      String suffix = '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      Map<String, String>? streamHeaders,
    }) {
      return Channel(
        id: 'espn2',
        name: 'ESPN 2',
        category: 'Deportes',
        logoUrl: const [],
        description: '',
        streamUrl: [
          StreamSource(
            url: '',
            k1: 'd079ffa3757e8335611fc48be6ba47ff',
            k2: '05059d1cb21b6708a55e9c26fb38e2f3',
            mpdSuffix: suffix,
            headers: streamHeaders,
          ),
        ],
      );
    }

    setUp(() async {
      requestCount = 0;
      finalEdgeCount = 0;
      currentToken = 'tok_fresh_001';
      triggerStatus = HttpStatus.found;
      finalEdgeStatus = HttpStatus.ok;
      multiHop = false;
      rejectReferer = false;
      locationWithoutToken = false;
      failFirstAttempts = 0;
      capturedTriggerHeaders = null;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final path = req.uri.path;

        // 1. Trigger endpoint (simulates fixed Viajar URL behavior)
        if (path.startsWith('/live/')) {
          requestCount++;
          final xFlow = req.headers.value('X-Flow-Origin');
          final origin = req.headers.value('Origin');
          final referer = req.headers.value('Referer');
          capturedTriggerHeaders = {
            'x-flow-origin': xFlow ?? '',
            'origin': origin ?? '',
            'referer': referer ?? '',
            'user-agent': req.headers.value('User-Agent') ?? '',
          };

          // NEA-CDN-SW real rechaza con 403 si vienen X-Flow-Origin u Origin
          if (xFlow != null || origin != null) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }

          if (rejectReferer && referer != null) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }

          if (failFirstAttempts > 0) {
            failFirstAttempts--;
            req.response.statusCode = HttpStatus.badGateway;
            await req.response.close();
            return;
          }

          if (currentToken.isEmpty) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }

          req.response.statusCode = triggerStatus;
          if (locationWithoutToken) {
            req.response.headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${server.port}/error/503',
            );
          } else if (multiHop) {
            req.response.headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${server.port}/balancer/hop$path',
            );
          } else {
            // El edge puede venir con :443 en producción; acá usamos el puerto
            // del servidor local para que el test sea determinista.
            req.response.headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${server.port}/$currentToken$path',
            );
          }
          await req.response.close();
          return;
        }

        // 2. Intermediate balancer hop
        if (path.startsWith('/balancer/hop')) {
          final rest = path.substring('/balancer/hop'.length);
          req.response.statusCode = HttpStatus.movedTemporarily;
          req.response.headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.1:${server.port}/$currentToken$rest',
          );
          await req.response.close();
          return;
        }

        // 3. Final edge destination
        finalEdgeCount++;
        req.response.statusCode = finalEdgeStatus;
        req.response.write('<MPD/>');
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    /// Creates a service that uses the local test server as trigger URL.
    /// The trigger URL is FIXED (always /live/c6eds/Viajar/...) regardless
    /// of the channel being resolved.
    StreamTokenService createService({DateTime Function()? clock}) {
      return StreamTokenService(
        triggerUri: Uri.http(
          '127.0.0.1:${server.port}',
          '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        ),
        clock: clock,
      );
    }

    test('uses FIXED Viajar trigger URL for any channel, strips Origin/X-Flow-Origin', () async {
      final service = createService();
      final channel = buildChannel(
        streamHeaders: {
          'X-Flow-Origin': 'Android',
          'Origin': 'https://portal.app.flow.com.py',
        },
      );

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      // The final URL uses the channel's mpd_suffix, NOT Viajar's
      expect(
        result.url,
        equals(
          'http://127.0.0.1:${server.port}/tok_fresh_001/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
      expect(capturedTriggerHeaders?['x-flow-origin'], isEmpty);
      expect(capturedTriggerHeaders?['origin'], isEmpty);
      expect(
        capturedTriggerHeaders?['referer'],
        equals('https://portal.app.flow.com.py/'),
      );
      expect(capturedTriggerHeaders?['user-agent'], contains('Chrome/123'));
      expect(requestCount, equals(1));
    });

    test('follows 503 + Location from the fixed trigger and only swaps the tail', () async {
      // El trigger responde 503 "Service Unavailable" pero con Location al edge.
      triggerStatus = HttpStatus.serviceUnavailable;

      // `localhost` vs `127.0.0.1` simula el cambio de host chromecast -> edge
      // de producción (el servicio debe devolver host+token sin pedir el MPD).
      final service = StreamTokenService(
        triggerUri: Uri.http(
          'localhost:${server.port}',
          '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
        ),
      );
      final channel = buildChannel();

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(
        result.url,
        equals(
          'http://127.0.0.1:${server.port}/tok_fresh_001'
          '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
      expect(requestCount, equals(1));
      expect(finalEdgeCount, equals(0));
    });

    test('does not follow a 503 Location without tok_ and reports httpError', () async {
      triggerStatus = HttpStatus.serviceUnavailable;
      locationWithoutToken = true;

      final service = createService();
      final channel = buildChannel();

      await expectLater(
        service.resolve(channel: channel, stream: channel.streamUrl.first),
        throwsA(
          isA<StreamTokenException>()
              .having((e) => e.reason, 'reason', StreamTokenFailure.httpError)
              .having(
                (e) => e.statusCode,
                'statusCode',
                HttpStatus.serviceUnavailable,
              ),
        ),
      );
      // Error transitorio: se reintenta una vez según maxAttempts.
      expect(requestCount, equals(2));
      expect(finalEdgeCount, equals(0));
    });

    test('same token is reused across DIFFERENT channels (global cache)', () async {
      final service = createService();

      final espn = buildChannel(
        suffix: '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      );
      final tyc = buildChannel(
        suffix: '/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd',
      );

      final espnResult = await service.resolve(
        channel: espn,
        stream: espn.streamUrl.first,
      );
      final tycResult = await service.resolve(
        channel: tyc,
        stream: tyc.streamUrl.first,
      );

      // Only ONE request to the trigger, token shared
      expect(requestCount, equals(1));

      // Different final URLs with the correct mpd_suffix
      expect(
        espnResult.url,
        contains('/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
      expect(
        tycResult.url,
        contains('/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd'),
      );

      // Same token prefix in both
      expect(espnResult.url, contains('tok_fresh_001'));
      expect(tycResult.url, contains('tok_fresh_001'));
    });

    test('falls back to minimal UA-only profile if trigger returns 403 with Referer', () async {
      rejectReferer = true;
      currentToken = 'tok_fallback_ua';

      final service = createService();
      final channel = buildChannel();

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(result.url, contains('tok_fallback_ua'));
      expect(capturedTriggerHeaders?['referer'], isEmpty);
      expect(requestCount, equals(2));
    });

    test('follows multi-hop redirects and still extracts token when cenc edge returns 403', () async {
      multiHop = true;
      finalEdgeStatus = HttpStatus.forbidden;
      currentToken = 'tok_multihop_999';

      final service = createService();
      final channel = buildChannel();

      final url = await service.generateValidMpdUrl(
        channel,
        channel.streamUrl.first,
      );

      expect(
        url,
        equals(
          'http://127.0.0.1:${server.port}/tok_multihop_999/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
    });

    test('caches token within TTL, deduplicates concurrent calls, and refreshes on invalidate/expiry', () async {
      var now = DateTime(2026, 6, 1, 12, 0, 0);
      final service = createService(clock: () => now);
      final channel = buildChannel();
      final stream = channel.streamUrl.first;

      final results = await Future.wait([
        service.resolve(channel: channel, stream: stream),
        service.resolve(channel: channel, stream: stream),
      ]);
      expect(results[0].url, equals(results[1].url));
      expect(requestCount, equals(1));

      currentToken = 'tok_fresh_002';
      final cached = await service.resolve(channel: channel, stream: stream);
      expect(cached.url, contains('tok_fresh_001'));
      expect(requestCount, equals(1));

      service.invalidate(channel, stream);
      final refreshed = await service.resolve(channel: channel, stream: stream);
      expect(refreshed.url, contains('tok_fresh_002'));
      expect(requestCount, equals(2));

      currentToken = 'tok_fresh_003';
      now = now.add(const Duration(minutes: 6));
      final afterExpiry =
          await service.resolve(channel: channel, stream: stream);
      expect(afterExpiry.url, contains('tok_fresh_003'));
      expect(requestCount, equals(3));
    });

    test('retries transient 502 once and succeeds on second attempt', () async {
      failFirstAttempts = 1;
      currentToken = 'tok_after_retry';

      final service = createService();
      final channel = buildChannel();

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(result.url, contains('tok_after_retry'));
      expect(requestCount, equals(2));
    });

    test('returns null in generateValidMpdUrl when all profiles get 403', () async {
      currentToken = '';
      final service = createService();
      final channel = buildChannel();

      await expectLater(
        service.resolve(channel: channel, stream: channel.streamUrl.first),
        throwsA(
          isA<StreamTokenException>()
              .having((e) => e.reason, 'reason', StreamTokenFailure.httpError)
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
      // 2 header profiles tried once each
      expect(requestCount, equals(2));

      final nullable = await service.generateValidMpdUrl(
        channel,
        channel.streamUrl.first,
      );
      expect(nullable, isNull);
    });

    test('only needs mpd_suffix — no base64_code or server_number required', () async {
      final service = createService();

      // Channel with ONLY mpd_suffix — no base64_code, no server_number
      final channel = Channel(
        id: 'minimal',
        name: 'Canal Minimo',
        category: 'Test',
        logoUrl: const [],
        description: '',
        streamUrl: [
          StreamSource(
            url: '',
            mpdSuffix: '/live/c6eds/CanalMinimo/SA_Live_dash_enc/CanalMinimo.mpd',
          ),
        ],
      );

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(
        result.url,
        equals(
          'http://127.0.0.1:${server.port}/tok_fresh_001/live/c6eds/CanalMinimo/SA_Live_dash_enc/CanalMinimo.mpd',
        ),
      );
      expect(requestCount, equals(1));
    });

    test('throws missingConfig when mpd_suffix is missing', () async {
      final service = createService();
      final channel = Channel(
        id: 'no_suffix',
        name: 'Sin Suffix',
        category: 'Test',
        logoUrl: const [],
        description: '',
        streamUrl: [
          StreamSource(url: 'https://example.com/something.mpd'),
        ],
      );

      await expectLater(
        service.resolve(channel: channel, stream: channel.streamUrl.first),
        throwsA(
          isA<StreamTokenException>()
              .having((e) => e.reason, 'reason', StreamTokenFailure.missingConfig),
        ),
      );
      expect(requestCount, equals(0));
    });
  });

  group('StreamTokenService fallback API (sólo cuando falla la generación)', () {
    late HttpServer server;
    late int triggerRequests;
    late int apiRequests;
    late int apiStatus;
    late String apiBody;

    String apiToken(String path) {
      final payload = base64Url.encode(
        utf8.encode(jsonEncode({'exp': '1900000000', 'path': path})),
      );
      return 'tok_eyJhbGciOiJIUzUxMiJ9.$payload.sig';
    }

    Channel buildChannel(String suffix) => Channel(
          id: 'ch',
          name: 'Canal',
          category: 'Test',
          logoUrl: const [],
          description: '',
          streamUrl: [StreamSource(url: '', mpdSuffix: suffix)],
        );

    setUp(() async {
      triggerRequests = 0;
      apiRequests = 0;
      apiStatus = HttpStatus.ok;
      apiBody = jsonEncode({
        'ok': true,
        'count': 2,
        'mt': [
          {
            'cdn': 'edge-live02-sl',
            'token': apiToken('/live/c6eds/TyCSports/SA_Live_dash_enc_/'),
          },
          {
            'cdn': 'edge-live04-hr',
            'token': apiToken('/live/c3eds/ESPN2HD/SA_Live_dash_enc_/'),
          },
        ],
      });

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        if (req.uri.path == '/api/tokens') {
          apiRequests++;
          req.response.statusCode = apiStatus;
          req.response.headers.contentType = ContentType.json;
          req.response.write(apiBody);
          await req.response.close();
          return;
        }
        triggerRequests++;
        // Simula fallo externo del trigger fijo: 403 sin Location.
        req.response.statusCode = HttpStatus.forbidden;
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    StreamTokenService createService() => StreamTokenService(
          triggerUri: Uri.http(
            '127.0.0.1:${server.port}',
            '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
          ),
          apiFallbackUri: Uri.http('127.0.0.1:${server.port}', '/api/tokens'),
        );

    test('la generación habitual NO consulta la API', () async {
      final service = createService();
      final channel = buildChannel(
        '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      );

      await expectLater(
        service.resolve(channel: channel, stream: channel.streamUrl.first),
        throwsA(isA<StreamTokenException>()),
      );
      expect(apiRequests, equals(0));
    });

    test('si falla, arma la URL con el CDN+token alternativo del canal', () async {
      final service = createService();
      final channel = buildChannel(
        '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      );

      final result = await service.resolveWithFallback(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(
        result.url,
        startsWith('https://edge-live04-hr.cvattv.com.ar/tok_'),
      );
      expect(
        result.url,
        endsWith('/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
      expect(result.url, contains('eyJhbGciOiJIUzUxMiJ9'));
      expect(apiRequests, equals(1));
      expect(triggerRequests, greaterThan(0));
    });

    test('si la API también falla, se conserva el error original', () async {
      apiStatus = HttpStatus.internalServerError;
      final service = createService();
      final channel = buildChannel(
        '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      );

      await expectLater(
        service.resolveWithFallback(
          channel: channel,
          stream: channel.streamUrl.first,
        ),
        throwsA(
          isA<StreamTokenException>()
              .having((e) => e.reason, 'reason', StreamTokenFailure.httpError)
              .having(
                (e) => e.statusCode,
                'statusCode',
                HttpStatus.forbidden,
              ),
        ),
      );
    });

    test('reutiliza la alternativa en caché y la renueva con forceRefresh',
        () async {
      final service = createService();
      final channel = buildChannel(
        '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      );
      final stream = channel.streamUrl.first;

      final first = await service.resolveWithFallback(
        channel: channel,
        stream: stream,
      );
      final second = await service.resolveWithFallback(
        channel: channel,
        stream: stream,
      );
      expect(first.url, equals(second.url));
      expect(apiRequests, equals(1));

      await service.resolveWithFallback(
        channel: channel,
        stream: stream,
        forceRefresh: true,
      );
      expect(apiRequests, equals(2));
    });
  });
}
