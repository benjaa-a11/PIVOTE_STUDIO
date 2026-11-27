import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/youtube_live_resolver.dart';

void main() {
  tearDown(YouTubeLiveResolver.clearCache);

  group('YouTubeUrlParser — all channel & video URL formats', () {
    test('normalizes desktop and mobile @handle/live URLs to www.youtube.com', () {
      final desktop =
          YouTubeUrlParser.parse('https://www.youtube.com/@sumaplay/live');
      expect(desktop, isNotNull);
      expect(desktop!.kind, equals(YouTubeTargetKind.channelHandle));
      expect(desktop.channelHandle, equals('@sumaplay'));
      expect(desktop.isChannel, isTrue);
      expect(
        desktop.canonicalPageUrl,
        equals('https://www.youtube.com/@sumaplay/live'),
      );
      expect(
        desktop.streamsPageUrl,
        equals('https://www.youtube.com/@sumaplay/streams'),
      );

      final mobile =
          YouTubeUrlParser.parse('https://m.youtube.com/@somosazz/live');
      expect(mobile, isNotNull);
      expect(mobile!.channelHandle, equals('@somosazz'));
      expect(
        mobile.canonicalPageUrl,
        equals('https://www.youtube.com/@somosazz/live'),
      );
    });

    test('supports bare handles, channel IDs, custom paths, watch/youtu.be/live/embed', () {
      expect(
        YouTubeUrlParser.parse('@sumaplay')?.canonicalPageUrl,
        equals('https://www.youtube.com/@sumaplay/live'),
      );
      expect(
        YouTubeUrlParser.parse('youtube:@somosazz')?.canonicalPageUrl,
        equals('https://www.youtube.com/@somosazz/live'),
      );
      expect(
        YouTubeUrlParser.parse('youtube:sumaplay')?.canonicalPageUrl,
        equals('https://www.youtube.com/@sumaplay/live'),
      );
      expect(
        YouTubeUrlParser.parse(
          'https://www.youtube.com/channel/UC1234567890123456789012/live',
        )?.canonicalPageUrl,
        equals('https://www.youtube.com/channel/UC1234567890123456789012/live'),
      );
      expect(
        YouTubeUrlParser.parse('https://www.youtube.com/c/TyCSports/live')
            ?.canonicalPageUrl,
        equals('https://www.youtube.com/c/TyCSports/live'),
      );
      expect(
        YouTubeUrlParser.parse('https://www.youtube.com/sumaplay')
            ?.canonicalPageUrl,
        equals('https://www.youtube.com/sumaplay/live'),
      );

      final watch =
          YouTubeUrlParser.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
      expect(watch?.isChannel, isFalse);
      expect(watch?.videoId, equals('dQw4w9WgXcQ'));

      final short = YouTubeUrlParser.parse('https://youtu.be/dQw4w9WgXcQ');
      expect(short?.videoId, equals('dQw4w9WgXcQ'));

      final liveId =
          YouTubeUrlParser.parse('https://www.youtube.com/live/dQw4w9WgXcQ');
      expect(liveId?.videoId, equals('dQw4w9WgXcQ'));

      final embedCh = YouTubeUrlParser.parse(
        'https://www.youtube.com/embed/live_stream?channel=UC1234567890123456789012',
      );
      expect(embedCh?.isChannel, isTrue);
      expect(embedCh?.channelId, equals('UC1234567890123456789012'));
    });

    test('never misclassifies HLS, DASH, FLV, or PHP URLs as YouTube', () {
      const nonYouTube = [
        'https://jjfutbol3.lat/api/hls?u=xt%3A74f225f4741f%3A1598510&s=-FjFFYaUk35ycx4_P0s8bD',
        'https://stream-cdn-iad3.vaughnsoft.net/play/live_simpson_media.flv',
        'https://cdn.example.com/live/manifest.mpd',
        'https://cdn.example.com/live/channel.m3u8',
        'https://la18hd.su/vivo/canales.php?stream=dsports',
      ];
      for (final u in nonYouTube) {
        expect(YouTubeUrlParser.isYouTubeUrl(u), isFalse, reason: u);
      }
    });

    test('Channel & StreamSource classify YouTube servers accurately alongside DASH/HLS/FLV', () {
      final channel = Channel.fromJson({
        'id': 'sumaplay',
        'name': 'Suma Play',
        'streamUrl': [
          {'url': 'https://www.youtube.com/@sumaplay/live', 'label': 'YouTube'},
          {'url': 'https://m.youtube.com/@somosazz/live', 'label': 'AZZ'},
        ],
      });

      expect(channel.streamUrl[0].isYouTube, isTrue);
      expect(channel.streamUrl[0].isHls, isFalse);
      expect(channel.streamUrl[0].isFlv, isFalse);
      expect(channel.streamUrl[0].isDash, isFalse);
      expect(
        channel.getStreamType(channel.streamUrl[0].url),
        equals(StreamType.youtube),
      );
      expect(channel.streamUrl[1].isYouTube, isTrue);
    });
  });

  group('YouTubeLiveResolver — LIVE, UPCOMING, OFFLINE & InnerTube HLS extraction', () {
    test('detects active LIVE broadcast and fetches direct HLS manifest via InnerTube', () async {
      final liveHtml = '''
<!DOCTYPE html>
<html>
<head><meta property="og:title" content="Suma Play - YouTube"></head>
<body>
<script>
var ytInitialPlayerResponse = ${jsonEncode({
        'playabilityStatus': {'status': 'OK'},
        'videoDetails': {
          'videoId': 'AbCdEfGhIjK',
          'title': 'EN VIVO | Suma Play Deportes',
          'author': 'Suma Play',
          'channelId': 'UCsumaplay00000000000001',
          'isLive': true,
          'isLiveContent': true,
        },
        'microformat': {
          'playerMicroformatRenderer': {
            'liveBroadcastDetails': {
              'isLiveNow': true,
              'startTimestamp': '2026-11-27T18:00:00+00:00',
            },
          },
        },
      })};
</script>
</body>
</html>
''';

      const expectedHls =
          'https://manifest.googlevideo.com/api/manifest/hls_variant/expire/1795800000/id/AbCdEfGhIjK/file/index.m3u8';

      final result = await YouTubeLiveResolver.resolve(
        'https://www.youtube.com/@sumaplay/live',
        httpGet: (uri) async => YouTubeHttpResponse(
          statusCode: 200,
          body: liveHtml,
          finalUri: uri,
        ),
        httpPost: (uri, headers, body) async => YouTubeHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {'hlsManifestUrl': expectedHls},
          }),
          finalUri: uri,
        ),
      );

      expect(result.status, equals(YouTubeLiveStatus.live));
      expect(result.videoId, equals('AbCdEfGhIjK'));
      expect(result.hasDirectHls, isTrue);
      expect(result.hlsManifestUrl, equals(expectedHls));
      expect(result.hlsUserAgent, equals(YouTubeLiveResolver.androidVrUa));
      expect(result.hlsExpiresAt, isNotNull);
      expect(result.title, equals('EN VIVO | Suma Play Deportes'));
      expect(result.channelName, equals('Suma Play'));
    });

    test('detects SCHEDULED UPCOMING broadcast from /live offlineSlate with exact start time', () async {
      final now = DateTime.utc(2026, 11, 27, 15, 0, 0);
      final scheduledUnix =
          DateTime.utc(2026, 11, 27, 21, 0, 0).millisecondsSinceEpoch ~/ 1000;

      final upcomingHtml = '''
<html><body><script>
var ytInitialPlayerResponse = ${jsonEncode({
        'playabilityStatus': {
          'status': 'LIVE_STREAM_OFFLINE',
          'reason': 'Transmisión en vivo en 6 horas',
          'liveStreamability': {
            'liveStreamabilityRenderer': {
              'videoId': 'UpCoMiNg123',
              'offlineSlate': {
                'liveStreamOfflineSlateRenderer': {
                  'scheduledStartTime': '$scheduledUnix',
                  'mainText': {
                    'runs': [
                      {'text': 'En vivo hoy 21:00'},
                    ],
                  },
                },
              },
            },
          },
        },
        'videoDetails': {
          'videoId': 'UpCoMiNg123',
          'title': 'La Previa | Somos AZZ',
          'author': 'Somos AZZ',
          'isUpcoming': true,
        },
      })};
</script></body></html>
''';

      final result = await YouTubeLiveResolver.resolve(
        'https://m.youtube.com/@somosazz/live',
        clock: () => now,
        httpGet: (uri) async => YouTubeHttpResponse(
          statusCode: 200,
          body: upcomingHtml,
          finalUri: uri,
        ),
        httpPost: (_, __, ___) async => null,
      );

      expect(result.status, equals(YouTubeLiveStatus.upcoming));
      expect(result.videoId, equals('UpCoMiNg123'));
      expect(result.title, equals('La Previa | Somos AZZ'));
      expect(result.channelName, equals('Somos AZZ'));
      expect(result.scheduledStartTime, isNotNull);
      expect(
        result.scheduledStartTime!.toUtc().millisecondsSinceEpoch,
        equals(scheduledUnix * 1000),
      );
    });

    test('falls back to /streams tab to find upcoming broadcast when /live has no playerResponse', () async {
      final now = DateTime.utc(2026, 11, 27, 15, 0, 0);
      final soonUnix =
          DateTime.utc(2026, 11, 27, 18, 30, 0).millisecondsSinceEpoch ~/ 1000;
      final laterUnix =
          DateTime.utc(2026, 11, 28, 22, 0, 0).millisecondsSinceEpoch ~/ 1000;

      final livePageNoStream = '''
<html>
<head><meta property="og:title" content="Somos AZZ - YouTube"></head>
<body><script>
var ytInitialData = ${jsonEncode({
        'metadata': {
          'channelMetadataRenderer': {
            'title': 'Somos AZZ',
            'externalId': 'UCsomosazz0000000000001',
          },
        },
      })};
</script></body></html>
''';

      final streamsTabHtml = '''
<html><body><script>
var ytInitialData = ${jsonEncode({
        'contents': [
          {
            'videoRenderer': {
              'videoId': 'LaTeR123456',
              'title': {'simpleText': 'Programa de Mañana'},
              'upcomingEventData': {'startTime': '$laterUnix'},
            },
          },
          {
            'videoRenderer': {
              'videoId': 'SoOn1234567',
              'title': {'simpleText': 'Partido de Hoy en Vivo'},
              'upcomingEventData': {'startTime': '$soonUnix'},
            },
          },
        ],
      })};
</script></body></html>
''';

      final result = await YouTubeLiveResolver.resolve(
        'https://m.youtube.com/@somosazz/live',
        clock: () => now,
        httpGet: (uri) async {
          if (uri.path.endsWith('/streams')) {
            return YouTubeHttpResponse(
              statusCode: 200,
              body: streamsTabHtml,
              finalUri: uri,
            );
          }
          return YouTubeHttpResponse(
            statusCode: 200,
            body: livePageNoStream,
            finalUri: uri,
          );
        },
        httpPost: (_, __, ___) async => null,
      );

      expect(result.status, equals(YouTubeLiveStatus.upcoming));
      expect(result.videoId, equals('SoOn1234567'));
      expect(result.title, equals('Partido de Hoy en Vivo'));
      expect(result.channelName, equals('Somos AZZ'));
      expect(
        result.scheduledStartTime!.toUtc().millisecondsSinceEpoch,
        equals(soonUnix * 1000),
      );
    });

    test('returns OFFLINE cleanly when channel has neither live nor scheduled broadcasts', () async {
      final offlineHtml = '''
<html>
<head><meta property="og:title" content="Suma Play - YouTube"></head>
<body><script>
var ytInitialData = ${jsonEncode({
        'metadata': {
          'channelMetadataRenderer': {
            'title': 'Suma Play',
            'externalId': 'UCsumaplay00000000000001',
          },
        },
      })};
</script></body></html>
''';

      final result = await YouTubeLiveResolver.resolve(
        'https://www.youtube.com/@sumaplay/live',
        httpGet: (uri) async => YouTubeHttpResponse(
          statusCode: 200,
          body: offlineHtml,
          finalUri: uri,
        ),
        httpPost: (_, __, ___) async => null,
      );

      expect(result.status, equals(YouTubeLiveStatus.offline));
      expect(result.channelName, equals('Suma Play'));
      expect(result.isPlayable, isFalse);
    });
  });
}
