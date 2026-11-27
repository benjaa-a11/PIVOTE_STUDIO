import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_resolver/stream_candidate_extractor.dart';
import 'package:pivote/features/video/data/services/stream_resolver/stream_http_client.dart';
import 'package:pivote/features/video/data/services/stream_resolver/stream_resolver_engine.dart';

void main() {
  const vaughnFlvUrl =
      'https://stream-cdn-iad3.vaughnsoft.net/play/live_simpson_media.flv';

  tearDown(StreamResolverEngine.clearCache);

  group('HTTP-FLV URL detection, headers & Channel parsing', () {
    test('detects VaughnSoft live .flv URL and injects smart Vaughn Live headers', () {
      expect(StreamSource.isFlvUrl(vaughnFlvUrl), isTrue);
      expect(StreamSource.isHlsUrl(vaughnFlvUrl), isFalse);
      expect(StreamSource.isDirectMediaUrl(vaughnFlvUrl), isTrue);

      final channel = Channel.fromJson({
        'id': 'simpson_flv',
        'name': 'Los Simpson 24/7',
        'category': 'Entretenimiento',
        'logoUrl': ['https://example.com/simpson.png'],
        'streamUrl': [
          {'url': vaughnFlvUrl, 'label': 'Vaughn FLV'},
        ],
      });

      final stream = channel.streamUrl.single;
      expect(stream.url, equals(vaughnFlvUrl));
      expect(stream.isFlv, isTrue);
      expect(stream.isHls, isFalse);
      expect(stream.isDash, isFalse);
      expect(stream.isTokenized, isFalse);
      expect(channel.getStreamType(stream.url), equals(StreamType.flv));

      // Smart headers para Vaughn Live (sin pisar headers explícitos si se proveen)
      expect(stream.headers?['Referer'], equals('https://vaughn.live/'));
      expect(stream.headers?['Origin'], equals('https://vaughn.live'));
      expect(stream.headers?['User-Agent'], contains('Chrome/'));
    });

    test('preserves explicit custom headers over Vaughn smart defaults', () {
      final stream = StreamSource.fromJson({
        'url': vaughnFlvUrl,
        'headers': {
          'Referer': 'https://custom.referer.test/',
          'User-Agent': 'CustomPlayer/1.0',
        },
      });

      expect(stream.headers?['Referer'], equals('https://custom.referer.test/'));
      expect(stream.headers?['User-Agent'], equals('CustomPlayer/1.0'));
      expect(stream.headers?['Origin'], equals('https://vaughn.live'));
    });

    test('detects .flv query-string and format/output variants', () {
      const flvVariants = [
        'https://stream-cdn-iad3.vaughnsoft.net/play/live_simpson_media.flv',
        'https://cdn.example.com/live/channel01.flv?token=abc123&exp=9999999999',
        'https://relay.example.com/stream?id=42&format=flv',
        'https://relay.example.com/stream?output=flv&channel=sports',
        'https://relay.example.com/live?type=flv',
      ];

      for (final url in flvVariants) {
        expect(StreamSource.isFlvUrl(url), isTrue, reason: 'Expected FLV: $url');
        expect(
          StreamSource.isDirectMediaUrl(url),
          isTrue,
          reason: 'Expected direct media: $url',
        );
      }
    });

    test('does not misclassify DASH, HLS or HTML/PHP embed URLs as FLV', () {
      const nonFlvUrls = [
        'https://jjfutbol3.lat/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
        'https://cdn.example.com/live/stream.m3u8',
        'https://cdn.example.com/live/manifest.mpd',
        'https://la18hd.su/vivo/canales.php?stream=dsports',
        'https://example.com/watch/flv_player.html',
      ];

      for (final url in nonFlvUrls) {
        expect(
          StreamSource.isFlvUrl(url),
          isFalse,
          reason: 'Should NOT classify as FLV: $url',
        );
      }
    });

    test('coexists with DASH and HLS API servers in the same channel', () {
      final channel = Channel.fromJson({
        'id': 'multi_protocol',
        'name': 'Canal Multi',
        'type': 'dash',
        'streamUrl': [
          {
            'label': 'Flow DASH',
            'mpd_suffix': '/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
            'k1': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            'k2': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          },
          {
            'label': 'Proxy HLS',
            'url':
                'https://jjfutbol3.lat/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
          },
          {
            'label': 'Live FLV',
            'url': vaughnFlvUrl,
          },
        ],
      });

      expect(channel.streamUrl[0].isDash, isTrue);
      expect(channel.streamUrl[0].isFlv, isFalse);

      expect(channel.streamUrl[1].isHls, isTrue);
      expect(channel.streamUrl[1].isFlv, isFalse);

      expect(channel.streamUrl[2].isFlv, isTrue);
      expect(channel.streamUrl[2].isHls, isFalse);
      expect(channel.streamUrl[2].isDash, isFalse);
    });

    test('StreamResolverEngine takes instant direct fast-path for .flv URLs', () async {
      final result = await StreamResolverEngine.resolve(vaughnFlvUrl);
      expect(result.strategy, equals('direct'));
      expect(result.url, equals(vaughnFlvUrl));
      expect(result.headers['Referer'], equals('https://vaughn.live/'));
      expect(result.wasResolved, isFalse);
    });

    test('StreamCandidateExtractor extracts and ranks embedded .flv URLs', () {
      const html = '''
<!DOCTYPE html>
<html>
<body>
<script>
  const playerCfg = {
    source: "$vaughnFlvUrl",
    tracker: "https://doubleclick.net/ad.js"
  };
</script>
</body>
</html>
''';
      final candidates = StreamCandidateExtractor.extract(
        html,
        Uri.parse('https://vaughn.live/simpson_media'),
      );

      expect(candidates, isNotEmpty);
      expect(candidates.first.url, equals(vaughnFlvUrl));
      expect(candidates.first.score, greaterThanOrEqualTo(50));
    });
  });

  group('HTTP-FLV local HTTP integration (redirects, magic bytes & safe verification)', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final path = req.uri.path;
        if (path == '/opaque/redirect-flv') {
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.1:${server.port}/play/live_simpson_media.flv',
          );
          await req.response.close();
          return;
        }
        if (path == '/opaque/raw-flv') {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set(
            HttpHeaders.contentTypeHeader,
            'flv-application/octet-stream',
          );
          // Encabezado FLV estándar: "FLV" + versión 1 + flags video+audio (0x05) + header len 9
          req.response.add([0x46, 0x4C, 0x56, 0x01, 0x05, 0x00, 0x00, 0x00, 0x09]);
          await req.response.close();
          return;
        }
        if (path == '/opaque/magic-flv') {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set(HttpHeaders.contentTypeHeader, 'text/plain');
          req.response.add([0x46, 0x4C, 0x56, 0x01, 0x05, 0x00, 0x00, 0x00, 0x09]);
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('stops redirect chain immediately when redirected to a .flv stream', () async {
      final url = 'http://127.0.0.1:${server.port}/opaque/redirect-flv';
      final result = await StreamResolverEngine.resolve(url);

      expect(result.strategy, equals('redirect-chain'));
      expect(
        result.url,
        equals('http://127.0.0.1:${server.port}/play/live_simpson_media.flv'),
      );
    });

    test('aborts safely on opaque FLV binary stream (MIME and magic bytes) without hanging', () async {
      final urlMime = 'http://127.0.0.1:${server.port}/opaque/raw-flv';
      final resMime = await StreamResolverEngine.resolve(urlMime);
      expect(resMime.strategy, equals('fallback'));
      expect(resMime.url, equals(urlMime));

      final urlMagic = 'http://127.0.0.1:${server.port}/opaque/magic-flv';
      final resMagic = await StreamResolverEngine.resolve(urlMagic);
      expect(resMagic.strategy, equals('fallback'));
      expect(resMagic.url, equals(urlMagic));
    });

    test('verifyStreamCandidate validates FLV header magic bytes cleanly', () async {
      final url = 'http://127.0.0.1:${server.port}/opaque/magic-flv';
      final verification = await StreamHttpClient.verifyStreamCandidate(url);

      expect(verification, isNotNull);
      expect(verification!.statusCode, equals(200));
      expect(verification.isValidManifest, isTrue);
    });
  });
}
