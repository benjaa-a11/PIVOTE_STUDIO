import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

// ════════════════════════════════════════════════════════════════════════════
// YouTubeLiveResolver — Motor profesional de detección y resolución YouTube Live
//
// Soporta cualquier URL de YouTube:
//   • https://www.youtube.com/@sumaplay/live
//   • https://m.youtube.com/@somosazz/live
//   • https://www.youtube.com/@canal (normaliza automáticamente a /live y /streams)
//   • https://www.youtube.com/channel/UC.../live | /c/Nombre/live | /user/Nombre/live
//   • https://www.youtube.com/watch?v=... | https://youtu.be/... | /live/... | /embed/...
//   • Atajos por handle/nombre: @sumaplay, youtube:@sumaplay, yt:VIDEO_ID
//
// Detecta con precisión absoluta:
//   1. LIVE     → extrae videoId, metadatos y hlsManifestUrl (para ExoPlayer nativo
//                 sin controles de YouTube) + fallback limpio por WebView IFrame API.
//   2. UPCOMING → extrae hora exacta de inicio (scheduledStartTime), título y miniatura
//                 tanto desde /live como desde la pestaña /streams.
//   3. OFFLINE  → canal sin emisión en vivo ni programada (con nombre y avatar del canal).
//   4. VOD      → video puntual (/watch?v=..., youtu.be/...) listo para reproducción limpia.
// ════════════════════════════════════════════════════════════════════════════

enum YouTubeTargetKind {
  channelHandle,
  channelId,
  channelCustom,
  video,
}

class YouTubeTarget {
  final YouTubeTargetKind kind;
  final String rawInput;
  final String? videoId;
  final String? channelHandle; // Incluye '@' (ej. @sumaplay)
  final String? channelId; // Ej. UC...
  final String? customPath; // Ej. /c/Nombre o /user/Nombre o /nombre
  final String canonicalPageUrl;
  final String? streamsPageUrl;

  const YouTubeTarget({
    required this.kind,
    required this.rawInput,
    this.videoId,
    this.channelHandle,
    this.channelId,
    this.customPath,
    required this.canonicalPageUrl,
    this.streamsPageUrl,
  });

  bool get isChannel => kind != YouTubeTargetKind.video;

  String get displayLabel {
    if (channelHandle != null && channelHandle!.isNotEmpty) {
      return channelHandle!;
    }
    if (customPath != null && customPath!.isNotEmpty) {
      final segs = customPath!.split('/').where((s) => s.isNotEmpty).toList();
      if (segs.isNotEmpty) return segs.last;
    }
    if (channelId != null && channelId!.isNotEmpty) return channelId!;
    return videoId ?? rawInput;
  }
}

class YouTubeUrlParser {
  YouTubeUrlParser._();

  static final RegExp _videoIdRegex = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _handleRegex = RegExp(r'^@[A-Za-z0-9._-]{2,60}$');
  static final RegExp _channelIdRegex = RegExp(r'^UC[A-Za-z0-9_-]{20,26}$');

  static const Set<String> _reservedRootPaths = {
    'watch',
    'live',
    'embed',
    'shorts',
    'playlist',
    'results',
    'feed',
    'channel',
    'c',
    'user',
    'gaming',
    'premium',
    'account',
    'signin',
    'logout',
    'redirect',
    'attribution_link',
    'clip',
    'post',
  };

  static const Set<String> _youtubeHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
    'youtu.be',
    'www.youtu.be',
    'youtube-nocookie.com',
    'www.youtube-nocookie.com',
  };

  /// Devuelve `true` si [rawUrl] corresponde a cualquier enlace o identificador
  /// de YouTube soportado.
  static bool isYouTubeUrl(String rawUrl) => parse(rawUrl) != null;

  /// Parsea cualquier URL de YouTube (escritorio, móvil `m.youtube.com`,
  /// `youtu.be`, `embed`, `/@handle/live`, `/channel/UC...`, `@handle`,
  /// `youtube:...`, `yt:...`) a un [YouTubeTarget] normalizado a `www.youtube.com`.
  static YouTubeTarget? parse(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;

    // Quitar cabeceras pipe si las hubiera
    final pipeIdx = trimmed.indexOf('|');
    final clean = (pipeIdx > 0 ? trimmed.substring(0, pipeIdx) : trimmed).trim();
    if (clean.isEmpty) return null;

    final lower = clean.toLowerCase();

    // 1. Atajos explícitos: `youtube:...`, `yt:...` o `@handle` directo
    if (lower.startsWith('youtube:') || lower.startsWith('yt:')) {
      final value = clean.substring(clean.indexOf(':') + 1).trim();
      if (value.isEmpty) return null;
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return parse(value);
      }
      if (_videoIdRegex.hasMatch(value)) {
        return YouTubeTarget(
          kind: YouTubeTargetKind.video,
          rawInput: clean,
          videoId: value,
          canonicalPageUrl: 'https://www.youtube.com/watch?v=$value',
        );
      }
      if (_channelIdRegex.hasMatch(value)) {
        return YouTubeTarget(
          kind: YouTubeTargetKind.channelId,
          rawInput: clean,
          channelId: value,
          canonicalPageUrl: 'https://www.youtube.com/channel/$value/live',
          streamsPageUrl: 'https://www.youtube.com/channel/$value/streams',
        );
      }
      final handle = value.startsWith('@') ? value : '@$value';
      if (_handleRegex.hasMatch(handle)) {
        return YouTubeTarget(
          kind: YouTubeTargetKind.channelHandle,
          rawInput: clean,
          channelHandle: handle,
          canonicalPageUrl: 'https://www.youtube.com/$handle/live',
          streamsPageUrl: 'https://www.youtube.com/$handle/streams',
        );
      }
      return null;
    }

    if (_handleRegex.hasMatch(clean)) {
      return YouTubeTarget(
        kind: YouTubeTargetKind.channelHandle,
        rawInput: clean,
        channelHandle: clean,
        canonicalPageUrl: 'https://www.youtube.com/$clean/live',
        streamsPageUrl: 'https://www.youtube.com/$clean/streams',
      );
    }

    // 2. URLs HTTP/HTTPS (o sin esquema tipo `youtube.com/@canal/live`)
    final withScheme = (lower.startsWith('http://') || lower.startsWith('https://'))
        ? clean
        : (lower.startsWith('www.youtube.com/') ||
                lower.startsWith('youtube.com/') ||
                lower.startsWith('m.youtube.com/') ||
                lower.startsWith('youtu.be/'))
            ? 'https://$clean'
            : null;
    if (withScheme == null) return null;

    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty) return null;

    final host = uri.host.toLowerCase();
    if (!_youtubeHosts.contains(host)) return null;

    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();

    // 2a. youtu.be/<VIDEO_ID>
    if (host == 'youtu.be' || host == 'www.youtu.be') {
      if (segs.isNotEmpty && _videoIdRegex.hasMatch(segs.first)) {
        final id = segs.first;
        return YouTubeTarget(
          kind: YouTubeTargetKind.video,
          rawInput: clean,
          videoId: id,
          canonicalPageUrl: 'https://www.youtube.com/watch?v=$id',
        );
      }
      return null;
    }

    // 2b. /watch?v=<VIDEO_ID>
    final vParam = uri.queryParameters['v']?.trim();
    if (vParam != null && _videoIdRegex.hasMatch(vParam)) {
      return YouTubeTarget(
        kind: YouTubeTargetKind.video,
        rawInput: clean,
        videoId: vParam,
        canonicalPageUrl: 'https://www.youtube.com/watch?v=$vParam',
      );
    }

    if (segs.isEmpty) return null;
    final first = segs.first;
    final firstLower = first.toLowerCase();

    // 2c. /@handle(/live|/streams|/featured|...)
    if (first.startsWith('@') && first.length >= 2) {
      return YouTubeTarget(
        kind: YouTubeTargetKind.channelHandle,
        rawInput: clean,
        channelHandle: first,
        canonicalPageUrl: 'https://www.youtube.com/$first/live',
        streamsPageUrl: 'https://www.youtube.com/$first/streams',
      );
    }

    // 2d. /live/<VIDEO_ID> | /shorts/<VIDEO_ID> | /embed/<VIDEO_ID>
    if (firstLower == 'live' || firstLower == 'shorts') {
      if (segs.length >= 2 && _videoIdRegex.hasMatch(segs[1])) {
        final id = segs[1];
        return YouTubeTarget(
          kind: YouTubeTargetKind.video,
          rawInput: clean,
          videoId: id,
          canonicalPageUrl: 'https://www.youtube.com/watch?v=$id',
        );
      }
      return null;
    }

    if (firstLower == 'embed') {
      if (segs.length >= 2 && segs[1].toLowerCase() == 'live_stream') {
        final ch = uri.queryParameters['channel']?.trim();
        if (ch != null && ch.isNotEmpty) {
          return YouTubeTarget(
            kind: YouTubeTargetKind.channelId,
            rawInput: clean,
            channelId: ch,
            canonicalPageUrl: 'https://www.youtube.com/channel/$ch/live',
            streamsPageUrl: 'https://www.youtube.com/channel/$ch/streams',
          );
        }
      }
      if (segs.length >= 2 && _videoIdRegex.hasMatch(segs[1])) {
        final id = segs[1];
        return YouTubeTarget(
          kind: YouTubeTargetKind.video,
          rawInput: clean,
          videoId: id,
          canonicalPageUrl: 'https://www.youtube.com/watch?v=$id',
        );
      }
      return null;
    }

    // 2e. /channel/UC...(/live)
    if (firstLower == 'channel' && segs.length >= 2) {
      final chId = segs[1];
      return YouTubeTarget(
        kind: YouTubeTargetKind.channelId,
        rawInput: clean,
        channelId: chId,
        canonicalPageUrl: 'https://www.youtube.com/channel/$chId/live',
        streamsPageUrl: 'https://www.youtube.com/channel/$chId/streams',
      );
    }

    // 2f. /c/<Nombre>(/live) o /user/<Nombre>(/live)
    if ((firstLower == 'c' || firstLower == 'user') && segs.length >= 2) {
      final path = '/$firstLower/${segs[1]}';
      return YouTubeTarget(
        kind: YouTubeTargetKind.channelCustom,
        rawInput: clean,
        customPath: path,
        canonicalPageUrl: 'https://www.youtube.com$path/live',
        streamsPageUrl: 'https://www.youtube.com$path/streams',
      );
    }

    // 2g. URL personalizada directa: https://www.youtube.com/NombreCanal(/live)
    if (!_reservedRootPaths.contains(firstLower)) {
      final path = '/$first';
      return YouTubeTarget(
        kind: YouTubeTargetKind.channelCustom,
        rawInput: clean,
        customPath: path,
        canonicalPageUrl: 'https://www.youtube.com$path/live',
        streamsPageUrl: 'https://www.youtube.com$path/streams',
      );
    }

    return null;
  }
}

enum YouTubeLiveStatus {
  live,
  upcoming,
  offline,
  vod,
  notFound,
  error,
}

class YouTubeLiveResult {
  final YouTubeLiveStatus status;
  final YouTubeTarget target;
  final String? videoId;
  final String? hlsManifestUrl;
  final String? hlsUserAgent;
  final DateTime? hlsExpiresAt;
  final String? title;
  final String? channelName;
  final String? channelId;
  final String? channelAvatarUrl;
  final String? thumbnailUrl;
  final DateTime? scheduledStartTime;
  final int? concurrentViewers;
  final String? statusMessage;
  final DateTime resolvedAt;

  YouTubeLiveResult({
    required this.status,
    required this.target,
    this.videoId,
    this.hlsManifestUrl,
    this.hlsUserAgent,
    this.hlsExpiresAt,
    this.title,
    this.channelName,
    this.channelId,
    this.channelAvatarUrl,
    this.thumbnailUrl,
    this.scheduledStartTime,
    this.concurrentViewers,
    this.statusMessage,
    DateTime? resolvedAt,
  }) : resolvedAt = resolvedAt ?? DateTime.now();

  bool get isPlayable =>
      (status == YouTubeLiveStatus.live || status == YouTubeLiveStatus.vod) &&
      ((hlsManifestUrl != null && hlsManifestUrl!.isNotEmpty) ||
          (videoId != null && videoId!.isNotEmpty));

  bool get hasDirectHls =>
      hlsManifestUrl != null && hlsManifestUrl!.isNotEmpty;

  String get effectiveThumbnailUrl {
    if (thumbnailUrl != null && thumbnailUrl!.isNotEmpty) {
      return thumbnailUrl!;
    }
    if (videoId != null && videoId!.isNotEmpty) {
      return 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';
    }
    return '';
  }

  YouTubeLiveResult copyWith({
    YouTubeLiveStatus? status,
    String? videoId,
    String? hlsManifestUrl,
    String? hlsUserAgent,
    DateTime? hlsExpiresAt,
    String? title,
    String? channelName,
    String? channelId,
    String? channelAvatarUrl,
    String? thumbnailUrl,
    DateTime? scheduledStartTime,
    int? concurrentViewers,
    String? statusMessage,
  }) {
    return YouTubeLiveResult(
      status: status ?? this.status,
      target: target,
      videoId: videoId ?? this.videoId,
      hlsManifestUrl: hlsManifestUrl ?? this.hlsManifestUrl,
      hlsUserAgent: hlsUserAgent ?? this.hlsUserAgent,
      hlsExpiresAt: hlsExpiresAt ?? this.hlsExpiresAt,
      title: title ?? this.title,
      channelName: channelName ?? this.channelName,
      channelId: channelId ?? this.channelId,
      channelAvatarUrl: channelAvatarUrl ?? this.channelAvatarUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      scheduledStartTime: scheduledStartTime ?? this.scheduledStartTime,
      concurrentViewers: concurrentViewers ?? this.concurrentViewers,
      statusMessage: statusMessage ?? this.statusMessage,
      resolvedAt: resolvedAt,
    );
  }
}

/// Respuesta HTTP liviana usada por el resolver (inyectable para tests unitarios).
class YouTubeHttpResponse {
  final int statusCode;
  final String body;
  final Uri finalUri;

  const YouTubeHttpResponse({
    required this.statusCode,
    required this.body,
    required this.finalUri,
  });
}

typedef YouTubeHttpGet = Future<YouTubeHttpResponse?> Function(Uri uri);
typedef YouTubeHttpPost = Future<YouTubeHttpResponse?> Function(
  Uri uri,
  Map<String, String> headers,
  String body,
);

class YouTubeLiveResolver {
  YouTubeLiveResolver._();

  static const Duration _liveCacheTtl = Duration(seconds: 45);
  static const Duration _upcomingCacheTtl = Duration(seconds: 20);
  static const Duration _offlineCacheTtl = Duration(seconds: 15);
  static const Duration _requestTimeout = Duration(seconds: 10);
  static const Duration _innerTubeTimeout = Duration(seconds: 6);

  static const String desktopUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String iosYouTubeUa =
      'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X)';

  static const String androidVrUa =
      'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';

  static const String tvHtml5Ua =
      'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version';

  static final Map<String, YouTubeLiveResult> _cache = {};
  static final Map<String, Future<YouTubeLiveResult>> _inFlight = {};

  static void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  static void invalidate(String rawUrl) {
    final target = YouTubeUrlParser.parse(rawUrl);
    if (target != null) {
      _cache.remove(target.canonicalPageUrl);
    }
    _cache.remove(rawUrl.trim());
  }

  /// Resuelve el estado real (LIVE / UPCOMING / OFFLINE / VOD) y obtiene
  /// `videoId`, metadatos y (si es en vivo) `hlsManifestUrl` directo para ExoPlayer.
  static Future<YouTubeLiveResult> resolve(
    String rawUrl, {
    bool forceRefresh = false,
    YouTubeHttpGet? httpGet,
    YouTubeHttpPost? httpPost,
    DateTime Function()? clock,
  }) async {
    final nowFn = clock ?? DateTime.now;
    final target = YouTubeUrlParser.parse(rawUrl);
    if (target == null) {
      return YouTubeLiveResult(
        status: YouTubeLiveStatus.error,
        target: YouTubeTarget(
          kind: YouTubeTargetKind.video,
          rawInput: rawUrl,
          canonicalPageUrl: rawUrl,
        ),
        statusMessage: 'Enlace de YouTube no válido.',
        resolvedAt: nowFn(),
      );
    }

    final cacheKey = target.canonicalPageUrl;

    if (!forceRefresh && httpGet == null && httpPost == null) {
      final cached = _cache[cacheKey];
      if (cached != null && _isCacheValid(cached, nowFn())) {
        return cached;
      }
      final pending = _inFlight[cacheKey];
      if (pending != null) return pending;
    }

    final future = _resolveInternal(
      target,
      httpGet: httpGet ?? _defaultHttpGet,
      httpPost: httpPost ?? _defaultHttpPost,
      nowFn: nowFn,
    );

    if (httpGet == null && httpPost == null) {
      _inFlight[cacheKey] = future;
    }

    try {
      final result = await future;
      if (httpGet == null &&
          httpPost == null &&
          result.status != YouTubeLiveStatus.error) {
        _cache[cacheKey] = result;
      }
      return result;
    } finally {
      if (httpGet == null && httpPost == null) {
        unawaited(_inFlight.remove(cacheKey));
      }
    }
  }

  static bool _isCacheValid(YouTubeLiveResult r, DateTime now) {
    final age = now.difference(r.resolvedAt);
    switch (r.status) {
      case YouTubeLiveStatus.live:
      case YouTubeLiveStatus.vod:
        if (r.hlsExpiresAt != null &&
            now.isAfter(r.hlsExpiresAt!.subtract(const Duration(minutes: 2)))) {
          return false;
        }
        return age < _liveCacheTtl;
      case YouTubeLiveStatus.upcoming:
        if (r.scheduledStartTime != null &&
            now.isAfter(r.scheduledStartTime!)) {
          return false;
        }
        return age < _upcomingCacheTtl;
      case YouTubeLiveStatus.offline:
      case YouTubeLiveStatus.notFound:
        return age < _offlineCacheTtl;
      case YouTubeLiveStatus.error:
        return false;
    }
  }

  // ── Pipeline Principal ────────────────────────────────────────────────────

  static Future<YouTubeLiveResult> _resolveInternal(
    YouTubeTarget target, {
    required YouTubeHttpGet httpGet,
    required YouTubeHttpPost httpPost,
    required DateTime Function() nowFn,
  }) async {
    try {
      final pageResp = await httpGet(Uri.parse(target.canonicalPageUrl));
      if (pageResp == null) {
        return YouTubeLiveResult(
          status: YouTubeLiveStatus.error,
          target: target,
          statusMessage: 'No se pudo conectar con YouTube. Verifica tu conexión.',
          resolvedAt: nowFn(),
        );
      }

      if (pageResp.statusCode == 404) {
        return YouTubeLiveResult(
          status: YouTubeLiveStatus.notFound,
          target: target,
          statusMessage: 'No se encontró el canal o video de YouTube.',
          resolvedAt: nowFn(),
        );
      }

      if (pageResp.statusCode >= 400 || pageResp.body.isEmpty) {
        return YouTubeLiveResult(
          status: YouTubeLiveStatus.error,
          target: target,
          statusMessage: 'YouTube respondió con error (${pageResp.statusCode}).',
          resolvedAt: nowFn(),
        );
      }

      final html = pageResp.body;
      final playerJson = extractAssignedJson(html, 'ytInitialPlayerResponse');
      final initialData = extractAssignedJson(html, 'ytInitialData');

      final channelMeta = _extractChannelMeta(html, initialData, target);

      // 1. Si hay ytInitialPlayerResponse, analizar estado del video/live
      if (playerJson != null) {
        final parsed = parsePlayerResponse(
          playerJson,
          target: target,
          initialData: initialData,
          fallbackChannelName: channelMeta.name,
          fallbackAvatarUrl: channelMeta.avatarUrl,
          fallbackChannelId: channelMeta.channelId,
          now: nowFn(),
        );

        // Si está EN VIVO: intentar obtener hlsManifestUrl directo (para ExoPlayer nativo)
        if (parsed.status == YouTubeLiveStatus.live) {
          if (parsed.hasDirectHls) {
            return parsed.copyWith(hlsUserAgent: desktopUa);
          }
          if (parsed.videoId != null && parsed.videoId!.isNotEmpty) {
            final hlsInfo = await _fetchInnerTubeHls(
              parsed.videoId!,
              httpPost: httpPost,
            );
            if (hlsInfo != null) {
              return parsed.copyWith(
                hlsManifestUrl: hlsInfo.hlsUrl,
                hlsUserAgent: hlsInfo.userAgent,
                hlsExpiresAt: hlsInfo.expiresAt,
              );
            }
          }
          return parsed;
        }

        // Si está PROGRAMADO o es VOD puntual, retornar inmediatamente
        if (parsed.status == YouTubeLiveStatus.upcoming ||
            parsed.status == YouTubeLiveStatus.vod) {
          return parsed;
        }
      }

      // 2. Si es un canal y /live no mostró transmisión activa ni programada,
      //    escanear ytInitialData actual y la pestaña /streams para detectar
      //    directos múltiples o transmisiones programadas futuras.
      if (target.isChannel) {
        final tabScan = initialData != null
            ? _scanChannelStreamsData(initialData, nowFn())
            : const _ChannelStreamsScan();

        var bestScan = tabScan;

        if (bestScan.liveVideoId == null &&
            bestScan.upcoming == null &&
            target.streamsPageUrl != null) {
          final streamsResp = await httpGet(Uri.parse(target.streamsPageUrl!));
          if (streamsResp != null &&
              streamsResp.statusCode == 200 &&
              streamsResp.body.isNotEmpty) {
            final streamsData =
                extractAssignedJson(streamsResp.body, 'ytInitialData');
            if (streamsData != null) {
              bestScan = _scanChannelStreamsData(streamsData, nowFn());
            }
          }
        }

        // 2a. Encontramos un stream EN VIVO en la pestaña /streams
        if (bestScan.liveVideoId != null && bestScan.liveVideoId!.isNotEmpty) {
          final liveId = bestScan.liveVideoId!;
          final watchTarget = YouTubeTarget(
            kind: YouTubeTargetKind.video,
            rawInput: target.rawInput,
            videoId: liveId,
            channelHandle: target.channelHandle,
            channelId: target.channelId ?? channelMeta.channelId,
            canonicalPageUrl: 'https://www.youtube.com/watch?v=$liveId',
          );

          final hlsInfo = await _fetchInnerTubeHls(liveId, httpPost: httpPost);
          return YouTubeLiveResult(
            status: YouTubeLiveStatus.live,
            target: target,
            videoId: liveId,
            hlsManifestUrl: hlsInfo?.hlsUrl,
            hlsUserAgent: hlsInfo?.userAgent,
            hlsExpiresAt: hlsInfo?.expiresAt,
            title: bestScan.liveTitle ?? channelMeta.name ?? watchTarget.displayLabel,
            channelName: channelMeta.name ?? target.displayLabel,
            channelId: channelMeta.channelId ?? target.channelId,
            channelAvatarUrl: channelMeta.avatarUrl,
            thumbnailUrl: bestScan.liveThumbnail ??
                'https://i.ytimg.com/vi/$liveId/hqdefault.jpg',
            concurrentViewers: bestScan.concurrentViewers,
            resolvedAt: nowFn(),
          );
        }

        // 2b. Encontramos una transmisión PROGRAMADA en /streams
        if (bestScan.upcoming != null) {
          final up = bestScan.upcoming!;
          return YouTubeLiveResult(
            status: YouTubeLiveStatus.upcoming,
            target: target,
            videoId: up.videoId,
            title: up.title,
            channelName: channelMeta.name ?? target.displayLabel,
            channelId: channelMeta.channelId ?? target.channelId,
            channelAvatarUrl: channelMeta.avatarUrl,
            thumbnailUrl: up.thumbnailUrl ??
                'https://i.ytimg.com/vi/${up.videoId}/hqdefault.jpg',
            scheduledStartTime: up.scheduledStartTime,
            statusMessage: 'Transmisión programada',
            resolvedAt: nowFn(),
          );
        }

        // 2c. Canal válido, sin emisión en vivo ni programada
        return YouTubeLiveResult(
          status: YouTubeLiveStatus.offline,
          target: target,
          channelName: channelMeta.name ?? target.displayLabel,
          channelId: channelMeta.channelId ?? target.channelId,
          channelAvatarUrl: channelMeta.avatarUrl,
          statusMessage: 'Este canal no está en vivo en este momento.',
          resolvedAt: nowFn(),
        );
      }

      // 3. Video puntual cuyo HTML no expuso ytInitialPlayerResponse pero sí tiene videoId
      if (target.videoId != null && target.videoId!.isNotEmpty) {
        final hlsInfo = await _fetchInnerTubeHls(
          target.videoId!,
          httpPost: httpPost,
        );
        return YouTubeLiveResult(
          status: hlsInfo != null
              ? YouTubeLiveStatus.live
              : YouTubeLiveStatus.vod,
          target: target,
          videoId: target.videoId,
          hlsManifestUrl: hlsInfo?.hlsUrl,
          hlsUserAgent: hlsInfo?.userAgent,
          hlsExpiresAt: hlsInfo?.expiresAt,
          title: _extractMetaContent(html, 'og:title'),
          channelName: channelMeta.name,
          thumbnailUrl: 'https://i.ytimg.com/vi/${target.videoId}/hqdefault.jpg',
          resolvedAt: nowFn(),
        );
      }

      return YouTubeLiveResult(
        status: YouTubeLiveStatus.offline,
        target: target,
        channelName: channelMeta.name ?? target.displayLabel,
        channelAvatarUrl: channelMeta.avatarUrl,
        statusMessage: 'Este canal no está en vivo en este momento.',
        resolvedAt: nowFn(),
      );
    } catch (e) {
      debugPrint('❌ YouTubeLiveResolver error: $e');
      return YouTubeLiveResult(
        status: YouTubeLiveStatus.error,
        target: target,
        statusMessage: 'Error al consultar el estado de YouTube.',
        resolvedAt: nowFn(),
      );
    }
  }

  // ── Parser de ytInitialPlayerResponse (Puro y Testable) ───────────────────

  static YouTubeLiveResult parsePlayerResponse(
    Map<String, dynamic> playerJson, {
    required YouTubeTarget target,
    Map<String, dynamic>? initialData,
    String? fallbackChannelName,
    String? fallbackAvatarUrl,
    String? fallbackChannelId,
    DateTime? now,
  }) {
    final currentNow = now ?? DateTime.now();

    final playability = _asMap(playerJson['playabilityStatus']);
    final statusStr = (playability?['status']?.toString() ?? '').toUpperCase();
    final reason = playability?['reason']?.toString();

    final videoDetails = _asMap(playerJson['videoDetails']);
    final videoId = _nonEmpty(videoDetails?['videoId']) ?? target.videoId;
    final title = _nonEmpty(videoDetails?['title']);
    final channelName =
        _nonEmpty(videoDetails?['author']) ?? fallbackChannelName;
    final channelId =
        _nonEmpty(videoDetails?['channelId']) ?? fallbackChannelId;
    final isLiveFlag = videoDetails?['isLive'] == true;
    final isLiveContent = videoDetails?['isLiveContent'] == true;
    final isUpcomingFlag = videoDetails?['isUpcoming'] == true;

    final microformat = _asMap(
      _asMap(playerJson['microformat'])?['playerMicroformatRenderer'],
    );
    final broadcast = _asMap(microformat?['liveBroadcastDetails']);
    final isLiveNow = broadcast?['isLiveNow'] == true;
    final startTimestamp = _parseIsoDate(broadcast?['startTimestamp']);
    final endTimestamp = _parseIsoDate(broadcast?['endTimestamp']);

    final liveStreamability = _asMap(
      _asMap(playability?['liveStreamability'])?['liveStreamabilityRenderer'],
    );
    final offlineSlate = _asMap(
      _asMap(liveStreamability?['offlineSlate'])?[
          'liveStreamOfflineSlateRenderer'],
    );
    final scheduledFromSlate = _parseUnixSeconds(
      offlineSlate?['scheduledStartTime'],
    );

    final scheduledStart = scheduledFromSlate ?? startTimestamp;
    final streamingData = _asMap(playerJson['streamingData']);
    final hlsUrl = _nonEmpty(streamingData?['hlsManifestUrl']);
    final hlsExpiry = hlsUrl != null ? extractGooglevideoExpiry(hlsUrl) : null;

    final thumbnail = _extractBestThumbnail(videoDetails?['thumbnail']) ??
        _extractBestThumbnail(offlineSlate?['thumbnail']) ??
        _extractBestThumbnail(microformat?['thumbnail']) ??
        (videoId != null
            ? 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg'
            : null);

    final viewers = _extractConcurrentViewers(initialData);

    // 1. Transmisión PROGRAMADA (LIVE_STREAM_OFFLINE / isUpcoming)
    final isUpcoming = statusStr == 'LIVE_STREAM_OFFLINE' ||
        isUpcomingFlag ||
        (!isLiveNow &&
            endTimestamp == null &&
            scheduledStart != null &&
            scheduledStart.isAfter(currentNow.subtract(const Duration(minutes: 5))));

    if (isUpcoming && videoId != null) {
      final slateTitle = _extractRunsText(offlineSlate?['mainText']);
      return YouTubeLiveResult(
        status: YouTubeLiveStatus.upcoming,
        target: target,
        videoId: videoId,
        title: title ?? slateTitle,
        channelName: channelName ?? target.displayLabel,
        channelId: channelId ?? target.channelId,
        channelAvatarUrl: fallbackAvatarUrl,
        thumbnailUrl: thumbnail,
        scheduledStartTime: scheduledStart,
        statusMessage: reason ?? slateTitle ?? 'Transmisión programada',
        resolvedAt: currentNow,
      );
    }

    // 2. Transmisión EN VIVO activa
    final isActivelyLive = statusStr == 'OK' &&
        (isLiveFlag ||
            isLiveNow ||
            (isLiveContent && endTimestamp == null && hlsUrl != null));

    if (isActivelyLive && videoId != null) {
      return YouTubeLiveResult(
        status: YouTubeLiveStatus.live,
        target: target,
        videoId: videoId,
        hlsManifestUrl: hlsUrl,
        hlsExpiresAt: hlsExpiry,
        title: title,
        channelName: channelName ?? target.displayLabel,
        channelId: channelId ?? target.channelId,
        channelAvatarUrl: fallbackAvatarUrl,
        thumbnailUrl: thumbnail,
        concurrentViewers: viewers,
        resolvedAt: currentNow,
      );
    }

    // 3. Video puntual (/watch?v=..., youtu.be/...) disponible como VOD
    if (!target.isChannel && statusStr == 'OK' && videoId != null) {
      return YouTubeLiveResult(
        status: YouTubeLiveStatus.vod,
        target: target,
        videoId: videoId,
        hlsManifestUrl: hlsUrl,
        hlsExpiresAt: hlsExpiry,
        title: title,
        channelName: channelName,
        channelId: channelId,
        channelAvatarUrl: fallbackAvatarUrl,
        thumbnailUrl: thumbnail,
        resolvedAt: currentNow,
      );
    }

    // 4. Canal fuera de aire (ej. /@canal/live sin transmisión activa ni programada,
    //    o apuntando a una emisión ya finalizada)
    return YouTubeLiveResult(
      status: YouTubeLiveStatus.offline,
      target: target,
      videoId: target.isChannel ? null : videoId,
      title: title,
      channelName: channelName ?? target.displayLabel,
      channelId: channelId ?? target.channelId,
      channelAvatarUrl: fallbackAvatarUrl,
      thumbnailUrl: thumbnail,
      statusMessage: reason ?? 'Este canal no está en vivo en este momento.',
      resolvedAt: currentNow,
    );
  }

  // ── Escaneo de pestaña /streams en ytInitialData ──────────────────────────

  static _ChannelStreamsScan _scanChannelStreamsData(
    Map<String, dynamic> initialData,
    DateTime now,
  ) {
    String? liveVideoId;
    String? liveTitle;
    String? liveThumbnail;
    int? concurrentViewers;
    final upcomingList = <_UpcomingItem>[];

    void walk(dynamic node) {
      if (node is List) {
        for (final item in node) {
          walk(item);
        }
        return;
      }
      if (node is! Map) return;

      final renderer = _asMap(node['videoRenderer']) ??
          _asMap(node['gridVideoRenderer']);
      if (renderer != null) {
        final vid = _nonEmpty(renderer['videoId']);
        if (vid != null && YouTubeUrlParser._videoIdRegex.hasMatch(vid)) {
          final title = _extractRunsText(renderer['title']);
          final thumb = _extractBestThumbnail(renderer['thumbnail']);

          // ¿Está EN VIVO ahora?
          if (liveVideoId == null && _rendererLooksLive(renderer)) {
            liveVideoId = vid;
            liveTitle = title;
            liveThumbnail = thumb;
            concurrentViewers = _parseViewersFromText(
              _extractRunsText(renderer['viewCountText']),
            );
          }

          // ¿Está PROGRAMADO?
          final upData = _asMap(renderer['upcomingEventData']);
          final startTime = _parseUnixSeconds(upData?['startTime']);
          if (startTime != null &&
              startTime.isAfter(now.subtract(const Duration(minutes: 10)))) {
            upcomingList.add(_UpcomingItem(
              videoId: vid,
              title: title,
              thumbnailUrl: thumb,
              scheduledStartTime: startTime,
            ));
          }
        }
      }

      for (final value in node.values) {
        if (value is Map || value is List) {
          walk(value);
        }
      }
    }

    walk(initialData);

    upcomingList.sort(
      (a, b) => a.scheduledStartTime.compareTo(b.scheduledStartTime),
    );

    return _ChannelStreamsScan(
      liveVideoId: liveVideoId,
      liveTitle: liveTitle,
      liveThumbnail: liveThumbnail,
      concurrentViewers: concurrentViewers,
      upcoming: upcomingList.isNotEmpty ? upcomingList.first : null,
    );
  }

  static bool _rendererLooksLive(Map<String, dynamic> renderer) {
    // 1. Badges explícitos LIVE
    final badges = renderer['badges'];
    if (badges is List) {
      for (final b in badges) {
        final m = _asMap(_asMap(b)?['metadataBadgeRenderer']);
        final style = (m?['style']?.toString() ?? '').toUpperCase();
        if (style.contains('LIVE_NOW') || style == 'BADGE_STYLE_TYPE_LIVE_NOW') {
          return true;
        }
      }
    }

    // 2. Thumbnail overlay time status == LIVE
    final overlays = renderer['thumbnailOverlays'];
    if (overlays is List) {
      for (final o in overlays) {
        final ts = _asMap(_asMap(o)?['thumbnailOverlayTimeStatusRenderer']);
        final style = (ts?['style']?.toString() ?? '').toUpperCase();
        if (style == 'LIVE') return true;
      }
    }

    return false;
  }

  // ── InnerTube HLS Manifest Extraction (Para Media3 ExoPlayer Nativo) ──────

  static Future<_InnerTubeHls?> _fetchInnerTubeHls(
    String videoId, {
    required YouTubeHttpPost httpPost,
  }) async {
    final uri = Uri.parse(
      'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
    );

    // 1. Cliente ANDROID_VR: menor restricción PO-token y entrega hlsManifestUrl directo
    final vrPayload = jsonEncode({
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
      'context': {
        'client': {
          'clientName': 'ANDROID_VR',
          'clientVersion': '1.61.48',
          'androidSdkVersion': 32,
          'hl': 'es',
          'gl': 'AR',
        },
      },
    });
    final vrResp = await _tryInnerTubeRequest(
      uri: uri,
      userAgent: androidVrUa,
      clientNameHeader: '28',
      clientVersionHeader: '1.61.48',
      body: vrPayload,
      httpPost: httpPost,
    );
    if (vrResp != null) return vrResp;

    // 2. Cliente TVHTML5 (Smart TV): alta compatibilidad en directos sin SABR/PO-token
    final tvPayload = jsonEncode({
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
      'context': {
        'client': {
          'clientName': 'TVHTML5',
          'clientVersion': '7.20250319.10.00',
          'hl': 'es',
          'gl': 'AR',
        },
      },
    });
    final tvResp = await _tryInnerTubeRequest(
      uri: uri,
      userAgent: tvHtml5Ua,
      clientNameHeader: '7',
      clientVersionHeader: '7.20250319.10.00',
      body: tvPayload,
      httpPost: httpPost,
    );
    if (tvResp != null) return tvResp;

    // 3. Cliente iOS: entrega `streamingData.hlsManifestUrl` nativo para AVPlayer/ExoPlayer
    final iosPayload = jsonEncode({
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
      'context': {
        'client': {
          'clientName': 'IOS',
          'clientVersion': '20.10.4',
          'deviceMake': 'Apple',
          'deviceModel': 'iPhone16,2',
          'osName': 'iPhone',
          'osVersion': '18.3.1.22D72',
          'hl': 'es',
          'gl': 'AR',
        },
      },
    });

    return _tryInnerTubeRequest(
      uri: uri,
      userAgent: iosYouTubeUa,
      clientNameHeader: '5',
      clientVersionHeader: '20.10.4',
      body: iosPayload,
      httpPost: httpPost,
    );
  }

  static Future<_InnerTubeHls?> _tryInnerTubeRequest({
    required Uri uri,
    required String userAgent,
    required String clientNameHeader,
    required String clientVersionHeader,
    required String body,
    required YouTubeHttpPost httpPost,
  }) async {
    try {
      final resp = await httpPost(
        uri,
        {
          'Content-Type': 'application/json',
          'User-Agent': userAgent,
          'X-YouTube-Client-Name': clientNameHeader,
          'X-YouTube-Client-Version': clientVersionHeader,
          'Origin': 'https://www.youtube.com',
          'Referer': 'https://www.youtube.com/',
        },
        body,
      );
      if (resp == null || resp.statusCode != 200 || resp.body.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final playability = _asMap(map['playabilityStatus']);
      if ((playability?['status']?.toString() ?? '').toUpperCase() != 'OK') {
        return null;
      }
      final streamingData = _asMap(map['streamingData']);
      final hlsUrl = _nonEmpty(streamingData?['hlsManifestUrl']);
      if (hlsUrl == null || !hlsUrl.startsWith('http')) return null;

      return _InnerTubeHls(
        hlsUrl: hlsUrl,
        userAgent: userAgent,
        expiresAt: extractGooglevideoExpiry(hlsUrl),
      );
    } catch (e) {
      debugPrint('⚠️ YouTube InnerTube HLS fallback error: $e');
      return null;
    }
  }

  // ── Extractor JSON balanceado (Sin backtracking ni regex frágiles) ────────

  /// Extrae un objeto JSON asignado a [varName] dentro de HTML de YouTube
  /// (soporta `var ytInitialPlayerResponse = {...};`, `window["..."] = {...};`
  /// y `JSON.parse('...')`).
  static Map<String, dynamic>? extractAssignedJson(
    String html,
    String varName,
  ) {
    final patterns = [
      'var $varName = ',
      'var $varName=',
      'window["$varName"] = ',
      "window['$varName'] = ",
      '$varName = ',
      '$varName=',
    ];

    for (final marker in patterns) {
      var searchFrom = 0;
      while (searchFrom < html.length) {
        final idx = html.indexOf(marker, searchFrom);
        if (idx < 0) break;
        var pos = idx + marker.length;
        while (pos < html.length &&
            (html[pos] == ' ' || html[pos] == '\t' || html[pos] == '\n' || html[pos] == '\r')) {
          pos++;
        }
        if (pos >= html.length) break;

        if (html[pos] == '{') {
          final slice = _extractBalancedBraceObject(html, pos);
          if (slice != null) {
            try {
              final decoded = jsonDecode(slice);
              if (decoded is Map) {
                return Map<String, dynamic>.from(decoded);
              }
            } catch (_) {}
          }
        }
        searchFrom = pos + 1;
      }
    }
    return null;
  }

  static String? _extractBalancedBraceObject(String src, int startIdx) {
    if (startIdx >= src.length || src.codeUnitAt(startIdx) != 0x7B) {
      return null;
    }
    var depth = 0;
    var inString = false;
    var escaped = false;

    for (var i = startIdx; i < src.length; i++) {
      final c = src.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (c == 0x5C) {
          // '\'
          escaped = true;
        } else if (c == 0x22) {
          // '"'
          inString = false;
        }
      } else {
        if (c == 0x22) {
          inString = true;
        } else if (c == 0x7B) {
          // '{'
          depth++;
        } else if (c == 0x7D) {
          // '}'
          depth--;
          if (depth == 0) {
            return src.substring(startIdx, i + 1);
          }
        }
      }
    }
    return null;
  }

  /// Extrae la fecha de expiración Unix de una URL `manifest.googlevideo.com/.../expire/1795200000/...`.
  static DateTime? extractGooglevideoExpiry(String url) {
    final pathMatch = RegExp(r'/expire/(\d{10})(?:/|$)').firstMatch(url);
    if (pathMatch != null) {
      return _parseUnixSeconds(pathMatch.group(1));
    }
    final queryMatch = RegExp(r'[?&]expire=(\d{10})(?:&|$)').firstMatch(url);
    if (queryMatch != null) {
      return _parseUnixSeconds(queryMatch.group(1));
    }
    return null;
  }

  // ── Helpers de Metadatos ──────────────────────────────────────────────────

  static _ChannelMeta _extractChannelMeta(
    String html,
    Map<String, dynamic>? initialData,
    YouTubeTarget target,
  ) {
    final metaRenderer = _asMap(
      _asMap(initialData?['metadata'])?['channelMetadataRenderer'],
    );
    var name = _nonEmpty(metaRenderer?['title']);
    var channelId = _nonEmpty(metaRenderer?['externalId']) ?? target.channelId;
    var avatarUrl = _extractBestThumbnail(metaRenderer?['avatar']);

    name ??= _extractMetaContent(html, 'og:title');
    if (name != null) {
      name = name.replaceFirst(RegExp(r'\s*-\s*YouTube$'), '').trim();
      if (name.isEmpty) name = null;
    }
    avatarUrl ??= _extractMetaContent(html, 'og:image');

    return _ChannelMeta(
      name: name,
      channelId: channelId,
      avatarUrl: avatarUrl,
    );
  }

  static String? _extractMetaContent(String html, String property) {
    final re = RegExp(
      '<meta[^>]+property=["\']${RegExp.escape(property)}["\'][^>]+content=["\']([^"\']+)["\']',
      caseSensitive: false,
    );
    final m = re.firstMatch(html);
    if (m != null) {
      return _decodeHtmlEntities(m.group(1)!.trim());
    }
    final reInv = RegExp(
      '<meta[^>]+content=["\']([^"\']+)["\'][^>]+property=["\']${RegExp.escape(property)}["\']',
      caseSensitive: false,
    );
    final m2 = reInv.firstMatch(html);
    return m2 != null ? _decodeHtmlEntities(m2.group(1)!.trim()) : null;
  }

  static String _decodeHtmlEntities(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  static int? _extractConcurrentViewers(Map<String, dynamic>? initialData) {
    if (initialData == null) return null;
    int? found;

    void walk(dynamic node) {
      if (found != null) return;
      if (node is List) {
        for (final item in node) {
          walk(item);
        }
        return;
      }
      if (node is! Map) return;
      final vc = _asMap(node['videoViewCountRenderer']);
      if (vc != null && vc['isLive'] == true) {
        final text = _extractRunsText(vc['viewCount']) ??
            _extractRunsText(vc['shortViewCount']);
        found = _parseViewersFromText(text);
        if (found != null) return;
      }
      for (final v in node.values) {
        if (v is Map || v is List) walk(v);
      }
    }

    walk(initialData);
    return found;
  }

  static int? _parseViewersFromText(String? text) {
    if (text == null || text.isEmpty) return null;
    final digits = text.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return null;
    return int.tryParse(digits);
  }

  static String? _extractBestThumbnail(dynamic thumbObj) {
    final map = _asMap(thumbObj);
    final list = map?['thumbnails'];
    if (list is List && list.isNotEmpty) {
      for (var i = list.length - 1; i >= 0; i--) {
        final url = _nonEmpty(_asMap(list[i])?['url']);
        if (url != null) {
          return url.startsWith('//') ? 'https:$url' : url;
        }
      }
    }
    return null;
  }

  static String? _extractRunsText(dynamic obj) {
    final map = _asMap(obj);
    if (map == null) return null;
    final simple = _nonEmpty(map['simpleText']);
    if (simple != null) return simple;
    final runs = map['runs'];
    if (runs is List) {
      final buf = StringBuffer();
      for (final r in runs) {
        final t = _asMap(r)?['text']?.toString();
        if (t != null) buf.write(t);
      }
      final joined = buf.toString().trim();
      return joined.isEmpty ? null : joined;
    }
    return null;
  }

  static DateTime? _parseUnixSeconds(dynamic raw) {
    if (raw == null) return null;
    final sec = raw is int ? raw : int.tryParse(raw.toString().trim());
    if (sec == null || sec <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(sec * 1000, isUtc: true)
        .toLocal();
  }

  static DateTime? _parseIsoDate(dynamic raw) {
    final s = _nonEmpty(raw);
    if (s == null) return null;
    return DateTime.tryParse(s)?.toLocal();
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static String? _nonEmpty(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  // ── Transporte HTTP Nativo ────────────────────────────────────────────────

  static Future<YouTubeHttpResponse?> _defaultHttpGet(Uri uri) async {
    if (kIsWeb) return null;
    HttpClient? client;
    try {
      client = HttpClient()
        ..connectionTimeout = _requestTimeout
        ..idleTimeout = _requestTimeout
        ..autoUncompress = true;

      final req = await client.getUrl(uri).timeout(_requestTimeout);
      req.followRedirects = true;
      req.maxRedirects = 6;
      req.headers
        ..set('User-Agent', desktopUa)
        ..set('Accept', 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8')
        ..set('Accept-Language', 'es-AR,es;q=0.9,en;q=0.8')
        ..set('Cookie', 'CONSENT=YES+cb.20240101-01-p0.es+FX+999; SOCS=CAI');

      final res = await req.close().timeout(_requestTimeout);
      final finalUri = res.redirects.isNotEmpty
          ? res.redirects.last.location
          : uri;
      final bytes = await _readBoundedBytes(res, maxBytes: 2 * 1024 * 1024);
      final body = utf8.decode(bytes, allowMalformed: true);

      return YouTubeHttpResponse(
        statusCode: res.statusCode,
        body: body,
        finalUri: finalUri,
      );
    } catch (e) {
      debugPrint('🌐 YouTubeLiveResolver GET error ($uri): $e');
      return null;
    } finally {
      try {
        client?.close(force: true);
      } catch (_) {}
    }
  }

  static Future<YouTubeHttpResponse?> _defaultHttpPost(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) async {
    if (kIsWeb) return null;
    HttpClient? client;
    try {
      client = HttpClient()
        ..connectionTimeout = _innerTubeTimeout
        ..idleTimeout = _innerTubeTimeout
        ..autoUncompress = true;

      final req = await client.postUrl(uri).timeout(_innerTubeTimeout);
      headers.forEach((k, v) => req.headers.set(k, v, preserveHeaderCase: true));
      final payloadBytes = utf8.encode(body);
      req.contentLength = payloadBytes.length;
      req.add(payloadBytes);

      final res = await req.close().timeout(_innerTubeTimeout);
      final bytes = await _readBoundedBytes(res, maxBytes: 1024 * 1024);
      final respBody = utf8.decode(bytes, allowMalformed: true);

      return YouTubeHttpResponse(
        statusCode: res.statusCode,
        body: respBody,
        finalUri: uri,
      );
    } catch (e) {
      debugPrint('🌐 YouTubeLiveResolver POST error: $e');
      return null;
    } finally {
      try {
        client?.close(force: true);
      } catch (_) {}
    }
  }

  static Future<List<int>> _readBoundedBytes(
    HttpClientResponse res, {
    required int maxBytes,
  }) async {
    final out = <int>[];
    await for (final chunk in res) {
      final remaining = maxBytes - out.length;
      if (remaining <= 0) break;
      if (chunk.length <= remaining) {
        out.addAll(chunk);
      } else {
        out.addAll(chunk.sublist(0, remaining));
        break;
      }
    }
    return out;
  }
}

class _ChannelMeta {
  final String? name;
  final String? channelId;
  final String? avatarUrl;

  const _ChannelMeta({this.name, this.channelId, this.avatarUrl});
}

class _UpcomingItem {
  final String videoId;
  final String? title;
  final String? thumbnailUrl;
  final DateTime scheduledStartTime;

  const _UpcomingItem({
    required this.videoId,
    this.title,
    this.thumbnailUrl,
    required this.scheduledStartTime,
  });
}

class _ChannelStreamsScan {
  final String? liveVideoId;
  final String? liveTitle;
  final String? liveThumbnail;
  final int? concurrentViewers;
  final _UpcomingItem? upcoming;

  const _ChannelStreamsScan({
    this.liveVideoId,
    this.liveTitle,
    this.liveThumbnail,
    this.concurrentViewers,
    this.upcoming,
  });
}

class _InnerTubeHls {
  final String hlsUrl;
  final String userAgent;
  final DateTime? expiresAt;

  const _InnerTubeHls({
    required this.hlsUrl,
    required this.userAgent,
    this.expiresAt,
  });
}
