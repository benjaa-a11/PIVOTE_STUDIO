import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_token_service.dart';

void main() {
  group('Channel & StreamSource tokenized MPD parsing', () {
    test('parses Firestore tokenized channel with base64_code, server_number, k1, k2, mpd_suffix', () {
      final json = {
        'id': 'espn2_auto',
        'name': 'ESPN 2',
        'category': 'Deportes',
        'logoUrl': ['https://example.com/espn2.png'],
        'base64_code': 'RVNQTjJfQXJn',
        'server_number': 6,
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
      expect(channel.base64Code, equals('RVNQTjJfQXJn'));
      expect(channel.serverNumber, equals(6));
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

      // Round-trip serialization preserves new fields
      final reparsed = Channel.fromJson(channel.toJson());
      expect(reparsed.base64Code, equals('RVNQTjJfQXJn'));
      expect(reparsed.serverNumber, equals(6));
      expect(
        reparsed.streamUrl.first.mpdSuffix,
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
    });

    test('supports Channel.fromFirestore with docId fallback', () {
      final channel = Channel.fromFirestore('doc_espn2', {
        'name': 'ESPN 2',
        'base64_code': 'RVNQTjJfQXJn',
        'server_number': '6',
        'streamUrl': [
          {
            'k1': 'd079ffa3757e8335611fc48be6ba47ff',
            'k2': '05059d1cb21b6708a55e9c26fb38e2f3',
            'mpd_suffix': 'live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
          },
        ],
      });

      expect(channel.id, equals('doc_espn2'));
      expect(channel.serverNumber, equals(6));
      expect(
        channel.streamUrl.first.mpdSuffix,
        equals('/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd'),
      );
    });

    test('coexists cleanly with HLS, direct MPD and string servers in the same channel', () {
      final channel = Channel.fromJson({
        'id': 'mixed_channel',
        'name': 'ESPN 2 Mix',
        'base64_code': 'RVNQTjJfQXJn',
        'server_number': 6,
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

      // 0: Tokenized MPD
      expect(channel.streamUrl[0].isTokenized, isTrue);
      expect(channel.streamUrl[0].isDash, isTrue);
      expect(channel.streamUrl[0].isHls, isFalse);

      // 1: HLS backup
      expect(channel.streamUrl[1].isTokenized, isFalse);
      expect(channel.streamUrl[1].isHls, isTrue);
      expect(channel.streamUrl[1].isDash, isFalse);

      // 2: Direct DASH
      expect(channel.streamUrl[2].isTokenized, isFalse);
      expect(channel.streamUrl[2].isDash, isTrue);
      expect(channel.streamUrl[2].hasDrm, isTrue);
      expect(channel.streamUrl[2].url,
          equals('https://direct.example.com/live/manifest.mpd'));

      // 3: Legacy string with pipe headers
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
  });

  group('StreamTokenService pure helpers', () {
    test('decodes base64_code with or without padding and builds trigger URL', () {
      expect(
        StreamTokenService.decodeChannelCode('RVNQTjJfQXJn'),
        equals('ESPN2_Arg'),
      );
      // Unpadded base64 of "TyC_Sports" -> "VHlDX1Nwb3J0cw"
      expect(
        StreamTokenService.decodeChannelCode('VHlDX1Nwb3J0cw'),
        equals('TyC_Sports'),
      );
      expect(
        StreamTokenService.buildTriggerUrl(6, 'ESPN2_Arg'),
        equals(
          'https://chromecast.cvattv.com.ar/live/c6eds/ESPN2_Arg/SA_Live_dash_cenc/ESPN2_Arg.mpd',
        ),
      );
    });

    test('rejects invalid base64 or path traversal payloads', () {
      expect(
        () => StreamTokenService.decodeChannelCode('!!!not-base64!!!'),
        throwsA(isA<StreamTokenException>()
            .having((e) => e.reason, 'reason', StreamTokenFailure.invalidBase64)),
      );
      final traversal = base64.encode(utf8.encode('../etc/passwd'));
      expect(
        () => StreamTokenService.decodeChannelCode(traversal),
        throwsA(isA<StreamTokenException>()
            .having((e) => e.reason, 'reason', StreamTokenFailure.invalidBase64)),
      );
    });

    test('extracts tok_ segment and composes final MPD URL', () {
      final redirected = Uri.parse(
        'https://edge-live09-hr.cvattv.com.ar/tok_abc123XYZ/live/c6eds/ESPN2_Arg/SA_Live_dash_cenc/ESPN2_Arg.mpd',
      );
      final token = StreamTokenService.extractToken(redirected);
      expect(token, equals('tok_abc123XYZ'));

      final grant = StreamTokenGrant(
        scheme: redirected.scheme,
        authority: redirected.host,
        token: token!,
        obtainedAt: DateTime(2026, 1, 1),
      );
      expect(
        StreamTokenService.composeMpdUrl(
          grant,
          '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
        equals(
          'https://edge-live09-hr.cvattv.com.ar/tok_abc123XYZ/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
    });
  });

  group('StreamTokenService HTTP redirect & caching flow', () {
    late HttpServer server;
    late int requestCount;
    late String currentToken;
    late int finalEdgeStatus;
    late bool multiHop;
    late int failFirstAttempts;
    Map<String, String>? capturedTriggerHeaders;

    Channel buildChannel({
      String? base64Code = 'RVNQTjJfQXJn',
      int? serverNumber = 6,
      String suffix = '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
      Map<String, String>? streamHeaders,
    }) {
      return Channel(
        id: 'espn2',
        name: 'ESPN 2',
        category: 'Deportes',
        logoUrl: const [],
        description: '',
        base64Code: base64Code,
        serverNumber: serverNumber,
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
      currentToken = 'tok_fresh_001';
      finalEdgeStatus = HttpStatus.ok;
      multiHop = false;
      failFirstAttempts = 0;
      capturedTriggerHeaders = null;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final path = req.uri.path;

        // 1. Trigger endpoint
        if (path.startsWith('/live/')) {
          requestCount++;
          capturedTriggerHeaders = {
            'x-flow-origin': req.headers.value('X-Flow-Origin') ?? '',
            'referer': req.headers.value('Referer') ?? '',
            'user-agent': req.headers.value('User-Agent') ?? '',
          };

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

          req.response.statusCode = HttpStatus.found;
          if (multiHop) {
            req.response.headers.set(
              HttpHeaders.locationHeader,
              'http://127.0.0.1:${server.port}/balancer/hop$path',
            );
          } else {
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
        req.response.statusCode = finalEdgeStatus;
        req.response.write('<MPD/>');
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    StreamTokenService createService({DateTime Function()? clock}) {
      return StreamTokenService(
        triggerUriBuilder: (serverNumber, channelName) => Uri.http(
          '127.0.0.1:${server.port}',
          '/live/c${serverNumber}eds/$channelName/SA_Live_dash_cenc/$channelName.mpd',
        ),
        clock: clock,
      );
    }

    test('follows 302 redirect, sends required headers, and composes final MPD URL', () async {
      final service = createService();
      final channel = buildChannel();

      final result = await service.resolve(
        channel: channel,
        stream: channel.streamUrl.first,
      );

      expect(
        result.url,
        equals(
          'http://127.0.0.1:${server.port}/tok_fresh_001/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
      expect(capturedTriggerHeaders?['x-flow-origin'], equals('Android'));
      expect(
        capturedTriggerHeaders?['referer'],
        equals('https://portal.app.flow.com.py/'),
      );
      expect(capturedTriggerHeaders?['user-agent'], contains('Chrome/123'));

      expect(result.headers['X-Flow-Origin'], equals('Android'));
      expect(
        result.headers['Referer'],
        equals('https://portal.app.flow.com.py/'),
      );
      expect(requestCount, equals(1));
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
          'http://127.0.0.1:${server.port}/tok_multihop_999/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        ),
      );
    });

    test('caches token within TTL, deduplicates concurrent calls, and refreshes on invalidate/expiry', () async {
      var now = DateTime(2026, 6, 1, 12, 0, 0);
      final service = createService(clock: () => now);
      final channel = buildChannel();
      final stream = channel.streamUrl.first;

      // Concurrent calls trigger only one HTTP request
      final results = await Future.wait([
        service.resolve(channel: channel, stream: stream),
        service.resolve(channel: channel, stream: stream),
      ]);
      expect(results[0].url, equals(results[1].url));
      expect(requestCount, equals(1));

      // Second call within TTL hits cache
      currentToken = 'tok_fresh_002';
      final cached = await service.resolve(channel: channel, stream: stream);
      expect(cached.url, contains('tok_fresh_001'));
      expect(requestCount, equals(1));

      // Explicit invalidate fetches new token
      service.invalidate(channel, stream);
      final refreshed = await service.resolve(channel: channel, stream: stream);
      expect(refreshed.url, contains('tok_fresh_002'));
      expect(requestCount, equals(2));

      // Advance clock past TTL -> fetches new token automatically
      currentToken = 'tok_fresh_003';
      now = now.add(const Duration(minutes: 4));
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

    test('fails fast on HTTP 403 without retrying and returns null in generateValidMpdUrl', () async {
      currentToken = ''; // server responds 403 directly on trigger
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
      expect(requestCount, equals(1));

      final nullable = await service.generateValidMpdUrl(
        channel,
        channel.streamUrl.first,
      );
      expect(nullable, isNull);
    });

    test('throws missingConfig when base64_code is missing', () async {
      final service = createService();
      final channel = buildChannel(base64Code: null);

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
}
