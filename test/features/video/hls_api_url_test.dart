import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_resolver/stream_candidate_extractor.dart';
import 'package:pivote/features/video/data/services/stream_resolver/stream_resolver_engine.dart';

void main() {
  const sampleApiHlsUrl =
      'https://jjfutbol3.lat/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD';

  tearDown(StreamResolverEngine.clearCache);

  group('Extensionless HLS API / Proxy URL detection', () {
    test('detects /api/hls?u=xt%3A...&s=... as direct HLS and preserves exact query encoding', () {
      expect(StreamSource.isHlsUrl(sampleApiHlsUrl), isTrue);

      final channel = Channel.fromJson({
        'id': 'jjfutbol_test',
        'name': 'ESPN Proxy',
        'category': 'Deportes',
        'logoUrl': ['https://example.com/logo.png'],
        'streamUrl': [
          {'url': sampleApiHlsUrl, 'label': 'Servidor Proxy'},
        ],
      });

      final stream = channel.streamUrl.single;
      expect(stream.url, equals(sampleApiHlsUrl));
      expect(stream.isHls, isTrue);
      expect(stream.isDash, isFalse);
      expect(stream.isTokenized, isFalse);
      expect(channel.getStreamType(stream.url), equals(StreamType.m3u8));
    });

    test('detects common extensionless HLS proxy and query variants', () {
      const hlsVariants = [
        'https://jjfutbol3.lat/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
        'https://proxy.example.lat/hls?id=5521&sig=abc_123',
        'https://proxy.example.lat/api/hls/live?u=xt:123',
        'https://proxy.example.lat/hls-proxy?url=abc',
        'https://proxy.example.lat/hls_proxy?id=10',
        'https://proxy.example.lat/live/m3u8?channel=7',
        'https://proxy.example.lat/stream?format=hls&id=99',
        'https://proxy.example.lat/stream?type=hls&token=xyz',
        'https://proxy.example.lat/get.php?id=5&output=m3u8',
        'https://cdn.example.com/live/espn.m3u8?token=abc',
      ];

      for (final url in hlsVariants) {
        expect(StreamSource.isHlsUrl(url), isTrue, reason: 'Expected HLS: $url');
      }
    });

    test('never misclassifies DASH/MPD, ClearKey, or PHP/HTML embed pages as HLS', () {
      const nonHlsUrls = [
        'https://cdn-token.app.flow.com.ar/cdntoken/v2/generator?path=manifest.mpd',
        'https://edge-live02-hr.cvattv.com.ar/tok_abc/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        '/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd',
        'https://la18hd.su/vivo/canales.php?stream=dsports',
        'https://example.com/player/hls.php?id=12',
        'https://example.com/embed/hls.html',
        'https://pivo-pro.vercel.app/watch?id=1',
        'https://example.com/live/stream?output=ts&id=42',
      ];

      for (final url in nonHlsUrls) {
        expect(
          StreamSource.isHlsUrl(url),
          isFalse,
          reason: 'Should NOT classify as HLS: $url',
        );
      }
    });

    test('coexists in a mixed DASH + HLS API channel without breaking DASH servers', () {
      final channel = Channel.fromJson({
        'id': 'mixed_dash_hls_api',
        'name': 'TyC Sports',
        'type': 'dash',
        'streamUrl': [
          {
            'label': 'Flow DASH',
            'mpd_suffix': '/live/c6eds/TyCSports/SA_Live_dash_enc/TyCSports.mpd',
            'k1': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            'k2': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          },
          {
            'label': 'Proxy HLS',
            'url': sampleApiHlsUrl,
          },
        ],
      });

      expect(channel.streamUrl[0].isDash, isTrue);
      expect(channel.streamUrl[0].isHls, isFalse);
      expect(channel.streamUrl[1].isHls, isTrue);
      expect(channel.streamUrl[1].isDash, isFalse);
      expect(channel.streamUrl[1].url, equals(sampleApiHlsUrl));
    });

    test('preserves Cookie and Authorization headers in JSON and pipe syntax without corrupting +', () {
      final fromFlatJson = StreamSource.fromJson({
        'url': sampleApiHlsUrl,
        'cookie': 'session=abc+def==; cf_clearance=xyz',
        'authorization': 'Bearer tok+123/456==',
      });
      expect(
        fromFlatJson.headers?['Cookie'],
        equals('session=abc+def==; cf_clearance=xyz'),
      );
      expect(
        fromFlatJson.headers?['Authorization'],
        equals('Bearer tok+123/456=='),
      );

      final (cleanUrl, pipeHeaders) = StreamSource.splitPipeHeaders(
        '$sampleApiHlsUrl|Cookie=sid=abc+def==&Authorization=Bearer%20tok+123',
      );
      expect(cleanUrl, equals(sampleApiHlsUrl));
      expect(pipeHeaders['Cookie'], equals('sid=abc+def=='));
      expect(pipeHeaders['Authorization'], equals('Bearer tok+123'));
    });

    test('StreamResolverEngine takes instant direct fast-path for /api/hls?u=...&s=...', () async {
      final result = await StreamResolverEngine.resolve(sampleApiHlsUrl);
      expect(result.strategy, equals('direct'));
      expect(result.url, equals(sampleApiHlsUrl));
      expect(result.wasResolved, isFalse);
    });

    test('StreamCandidateExtractor extracts and ranks embedded /api/hls?u=...&s=... URLs', () {
      const html = '''
<!DOCTYPE html>
<html>
<body>
<script>
  const config = {
    source: "$sampleApiHlsUrl",
    ads: "https://doubleclick.net/vast.xml"
  };
</script>
</body>
</html>
''';
      final candidates = StreamCandidateExtractor.extract(
        html,
        Uri.parse('https://jjfutbol3.lat/watch/espn'),
      );

      expect(candidates, isNotEmpty);
      expect(candidates.first.url, equals(sampleApiHlsUrl));
      expect(candidates.first.score, greaterThanOrEqualTo(50));
    });
  });

  group('StreamResolverEngine local HTTP integration for extensionless streams', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final path = req.uri.path;
        if (path == '/opaque/manifest') {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set(
            HttpHeaders.contentTypeHeader,
            'application/vnd.apple.mpegurl; charset=utf-8',
          );
          req.response.write(
            '\uFEFF#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6\n#EXTINF:6.0,\n/api/seg?id=1\n',
          );
          await req.response.close();
          return;
        }
        if (path == '/opaque/redirect') {
          req.response.statusCode = HttpStatus.found;
          req.response.headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.1:${server.port}/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
          );
          await req.response.close();
          return;
        }
        if (path == '/opaque/rawts') {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp2t');
          req.response.add([0x47, 0x40, 0x00, 0x10]);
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

    test('handles BOM-prefixed #EXTM3U direct body with clean origin Referer', () async {
      final url = 'http://127.0.0.1:${server.port}/opaque/manifest';
      final result = await StreamResolverEngine.resolve(url);

      expect(result.strategy, equals('direct-body'));
      expect(result.verified, isTrue);
      expect(result.url, equals(url));
      expect(result.referer, equals('http://127.0.0.1:${server.port}/'));
      expect(result.isRefreshable, isFalse);
    });

    test('stops redirect chain immediately when redirected to /api/hls?u=...&s=...', () async {
      final url = 'http://127.0.0.1:${server.port}/opaque/redirect';
      final result = await StreamResolverEngine.resolve(url);

      expect(result.strategy, equals('redirect-chain'));
      expect(
        result.url,
        equals(
          'http://127.0.0.1:${server.port}/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
        ),
      );
    });

    test('aborts safely on binary MPEG-TS stream without hanging', () async {
      final url = 'http://127.0.0.1:${server.port}/opaque/rawts';
      final result = await StreamResolverEngine.resolve(url);

      expect(result.strategy, equals('fallback'));
      expect(result.url, equals(url));
    });
  });
}
