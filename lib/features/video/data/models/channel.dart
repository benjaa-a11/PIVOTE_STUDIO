import 'dart:convert';

import 'package:pivote/features/video/data/services/youtube_live_resolver.dart';

class EventCamera {
  final int id;
  final String nombre;
  final String url;
  final String tipo;

  EventCamera({
    required this.id,
    required this.nombre,
    required this.url,
    required this.tipo,
  });

  factory EventCamera.fromJson(Map<String, dynamic> json) {
    return EventCamera(
      id: json['id'] ?? 0,
      nombre: json['nombre'] ?? '',
      url: json['url'] ?? '',
      tipo: json['tipo'] ?? 'exclusiva',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nombre': nombre,
      'url': url,
      'tipo': tipo,
    };
  }
}

class Channel {
  final String id;
  final String name;
  final String category;
  final List<String> logoUrl; // [0] dark mode, [1] light mode
  final List<StreamSource> streamUrl;
  final String description;

  /// Optional external guide identifier (numeric channel code or name)
  final String? guid;
  final bool isHidden;
  final int order;
  bool isFavorite;
  final String? type; // 'dash' or 'hls' to override detection o 'evento'
  final String? quality;
  final String? evento; // Nombre del evento ("Gran Hermano 2026")
  final List<EventCamera>? camaras; // Arreglo de cámaras

  /// Campo legacy de Firestore (`base64_code`). Se conserva sólo para no
  /// perderlo al serializar; NO interviene en la generación de tokens.
  /// Los streams `mpd_suffix` usan siempre la URL trigger fija de Viajar.
  final String? base64Code;

  /// Campo legacy de Firestore (`server_number`: 3, 4, 5, 6, 7…).
  /// Igual que [base64Code], no se usa para resolver streams tokenizados.
  final int? serverNumber;

  Channel({
    required this.id,
    required this.name,
    required this.category,
    required this.logoUrl,
    required this.streamUrl,
    required this.description,
    this.guid,
    this.isHidden = false,
    this.order = 999,
    this.isFavorite = false,
    this.type,
    this.quality,
    this.evento,
    this.camaras,
    this.base64Code,
    this.serverNumber,
  });

  /// True si al menos un servidor necesita token dinámico (`mpd_suffix`).
  bool get hasTokenizedStreams => streamUrl.any((s) => s.isTokenized);

  /// Constructor de conveniencia para documentos de Firestore que pasan el
  /// `docId` por separado cuando `data['id']` no está definido.
  factory Channel.fromFirestore(String docId, Map<String, dynamic> data) {
    final hasExplicitId =
        data['id'] != null && data['id'].toString().trim().isNotEmpty;
    return Channel.fromJson(
      hasExplicitId ? data : <String, dynamic>{...data, 'id': docId},
    );
  }

  factory Channel.fromJson(Map<String, dynamic> json) {
    List<String> logoUrls = [];
    if (json['logoUrl'] is List) {
      logoUrls = List<String>.from(json['logoUrl']);
    } else if (json['logoUrl'] is String) {
      logoUrls = [json['logoUrl']];
    } else if (json['icono'] is String &&
        (json['icono'] as String).isNotEmpty) {
      logoUrls = [json['icono']];
    } else if (json['logo'] is String && (json['logo'] as String).isNotEmpty) {
      logoUrls = [json['logo']];
    }

    // Root headers if present (normalized key casing)
    final Map<String, String>? rootHeaders =
        StreamSource.extractNormalizedHeaders(json);

    // Parse streamUrl - supports old String format, Map format, and external CLEARKEY format
    List<StreamSource> streams = [];
    if (json['streamUrl'] is List) {
      for (var item in json['streamUrl']) {
        if (item is String) {
          // Old format: simple string URL (may contain |Referer=... pipe syntax)
          final (cleanUrl, pipeHeaders) = StreamSource.splitPipeHeaders(item);
          final merged = <String, String>{
            if (rootHeaders != null) ...rootHeaders,
            ...pipeHeaders,
          };
          // Un string con sólo el path de Flow también se tokeniza solo.
          final itemSuffix = StreamSource.resolveMpdSuffix(null, cleanUrl);
          streams.add(StreamSource(
            url: cleanUrl,
            mpdSuffix: itemSuffix,
            headers: itemSuffix != null
                ? (merged.isEmpty ? null : merged)
                : StreamSource.resolveSmartHeaders(
                    cleanUrl,
                    merged.isEmpty ? null : merged,
                  ),
          ));
        } else if (item is Map) {
          // New format: map with url, k1, k2, clearkeys, headers
          final s = StreamSource.fromJson(Map<String, dynamic>.from(item));
          final mergedHeaders = <String, String>{
            if (rootHeaders != null) ...rootHeaders,
            if (s.headers != null) ...s.headers!,
          };
          // Los streams tokenizados (mpd_suffix) no tienen URL fija: sus
          // cabeceras inteligentes se resuelven al generar el token.
          final resolvedHeaders = s.isTokenized
              ? (mergedHeaders.isEmpty ? null : mergedHeaders)
              : StreamSource.resolveSmartHeaders(
                  s.url,
                  mergedHeaders.isEmpty ? null : mergedHeaders,
                );
          streams.add(s.copyWith(headers: resolvedHeaders));
        }
      }
    } else if (json['streamUrl'] is String) {
      final (cleanUrl, pipeHeaders) =
          StreamSource.splitPipeHeaders(json['streamUrl'].toString());
      final merged = <String, String>{
        if (rootHeaders != null) ...rootHeaders,
        ...pipeHeaders,
      };
      final singleSuffix = StreamSource.resolveMpdSuffix(null, cleanUrl);
      streams = [
        StreamSource(
          url: cleanUrl,
          mpdSuffix: singleSuffix,
          headers: singleSuffix != null
              ? (merged.isEmpty ? null : merged)
              : StreamSource.resolveSmartHeaders(
                  cleanUrl,
                  merged.isEmpty ? null : merged,
                ),
        )
      ];
    }

    // Support external CLEARKEY / tokenized MPD format at root level
    final rootStreamUrl = json['original_url'] ?? json['url'];
    final (cleanRootUrl, _) =
        StreamSource.splitPipeHeaders(rootStreamUrl?.toString() ?? '');
    final rootMpdSuffix = StreamSource.resolveMpdSuffix(
      json['mpd_suffix'] ?? json['mpdSuffix'],
      cleanRootUrl,
    );
    final drmLicenseUri = json['drm_license_uri']?.toString();
    if (streams.isEmpty &&
        ((rootStreamUrl != null && rootStreamUrl.toString().isNotEmpty) ||
            rootMpdSuffix != null)) {
      Map<String, String>? clearkeys;
      if (json['clearkeys'] is Map) {
        clearkeys = Map<String, String>.from(
          (json['clearkeys'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        );
      } else if (drmLicenseUri != null && drmLicenseUri.isNotEmpty) {
        clearkeys = StreamSource.parseDrmLicenseUri(drmLicenseUri);
      }
      final urlStr = rootStreamUrl?.toString() ?? '';
      streams.add(StreamSource(
        url: urlStr,
        k1: json['k1']?.toString(),
        k2: json['k2']?.toString(),
        clearkeys: clearkeys,
        headers: rootMpdSuffix != null
            ? rootHeaders
            : StreamSource.resolveSmartHeaders(urlStr, rootHeaders),
        drmLicenseUri: drmLicenseUri,
        mpdSuffix: rootMpdSuffix,
      ));
    }

    // Parse camaras
    List<EventCamera>? eventCameras;
    if (json['camaras'] != null && json['camaras'] is List) {
      eventCameras = (json['camaras'] as List)
          .map((c) => EventCamera.fromJson(Map<String, dynamic>.from(c)))
          .toList();
    }

    final rawName = json['name']?.toString() ?? '';
    final rawId = json['id']?.toString();
    final fallbackId = rawName.isNotEmpty
        ? rawName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_')
        : '';
    final id = (rawId != null && rawId.isNotEmpty) ? rawId : fallbackId;

    final rawType = json['type']?.toString();
    final type = (rawType != null && rawType.toUpperCase() == 'CLEARKEY')
        ? 'dash'
        : rawType;

    return Channel(
      id: id,
      name: rawName,
      category: json['category'] ?? '',
      logoUrl: logoUrls,
      streamUrl: streams,
      description: json['description'] ?? '',
      guid: json['guid'],
      isHidden: json['isHidden'] ?? false,
      order: json['order'] ?? 999,
      isFavorite: json['isFavorite'] ?? false,
      type: type,
      quality: json['quality'],
      evento: json['evento'],
      camaras: eventCameras,
      base64Code: StreamSource.parseNonEmptyString(
          json['base64_code'] ?? json['base64Code']),
      serverNumber: StreamSource.parseServerNumber(
          json['server_number'] ?? json['serverNumber']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'logoUrl': logoUrl,
      'streamUrl': streamUrl.map((s) => s.toJson()).toList(),
      'description': description,
      if (guid != null) 'guid': guid,
      'isHidden': isHidden,
      'order': order,
      'isFavorite': isFavorite,
      if (type != null) 'type': type,
      if (quality != null) 'quality': quality,
      if (evento != null) 'evento': evento,
      if (camaras != null) 'camaras': camaras!.map((c) => c.toJson()).toList(),
      if (base64Code != null) 'base64_code': base64Code,
      if (serverNumber != null) 'server_number': serverNumber,
    };
  }

  StreamType getStreamType(String url) {
    // Priority 1: Use explicit type field if available
    if (type != null) {
      final t = type!.toLowerCase();
      if (t == 'dash' || t == 'mpd' || t == 'clearkey') {
        return StreamType.dash;
      }
      if (t == 'hls') return StreamType.m3u8;
      if (t == 'flv' || t == 'http-flv' || t == 'httpflv') {
        return StreamType.flv;
      }
      if (t == 'youtube' || t == 'yt') {
        return StreamType.youtube;
      }
    }

    // Priority 2: Check if the current stream has DRM keys or is tokenized (always DASH/MPD)
    final currentStream = streamUrl.isNotEmpty
        ? streamUrl.firstWhere(
            (s) => s.url == url || (s.isTokenized && s.mpdSuffix == url),
            orElse: () => streamUrl.first,
          )
        : null;
    if (currentStream != null &&
        (currentStream.hasDrm || currentStream.isTokenized)) {
      return StreamType.dash;
    }

    // Priority 3: Detect from URL extension / YouTube / HLS proxy / FLV patterns
    if (StreamSource.isYouTubeUrl(url)) {
      return StreamType.youtube;
    } else if (url.contains('.mpd')) {
      return StreamType.dash;
    } else if (StreamSource.isHlsUrl(url)) {
      return StreamType.m3u8;
    } else if (StreamSource.isFlvUrl(url)) {
      return StreamType.flv;
    } else if (url.contains('.mp4') || url.contains('.mkv')) {
      return StreamType.mp4;
    } else if (url.contains('iframe') ||
        url.contains('embed') ||
        url.contains('pivo-pro.vercel.app') ||
        url.contains('pivopro.vercel.app') ||
        url.contains('vercel.app')) {
      return StreamType.iframe;
    }
    // Default to m3u8 for live streams
    return StreamType.m3u8;
  }

  Channel copyWith({
    String? id,
    String? name,
    String? category,
    List<String>? logoUrl,
    List<StreamSource>? streamUrl,
    String? description,
    String? guid,
    bool? isHidden,
    int? order,
    bool? isFavorite,
    String? type,
    String? quality,
    String? evento,
    List<EventCamera>? camaras,
    String? base64Code,
    int? serverNumber,
  }) {
    return Channel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      logoUrl: logoUrl ?? this.logoUrl,
      streamUrl: streamUrl ?? this.streamUrl,
      description: description ?? this.description,
      guid: guid ?? this.guid,
      isHidden: isHidden ?? this.isHidden,
      order: order ?? this.order,
      isFavorite: isFavorite ?? this.isFavorite,
      type: type ?? this.type,
      quality: quality ?? this.quality,
      evento: evento ?? this.evento,
      camaras: camaras ?? this.camaras,
      base64Code: base64Code ?? this.base64Code,
      serverNumber: serverNumber ?? this.serverNumber,
    );
  }

  String getLogoUrl(bool isDarkMode) {
    if (logoUrl.isEmpty) return '';
    if (logoUrl.length == 1) return logoUrl[0];
    return isDarkMode ? logoUrl[0] : logoUrl[1];
  }
}

/// Represents a stream source with URL, optional DRM keys, and optional HTTP headers
class StreamSource {
  final String url;
  final String? k1; // Legacy: Key ID for single-key DRM
  final String? k2; // Legacy: Key for single-key DRM
  final String? label; // Optional label like "Servidor 1", "HD", etc.
  final Map<String, String>?
      clearkeys; // Multi-key ClearKey DRM: {keyId: key, ...}
  final Map<String, String>?
      headers; // Custom HTTP headers (Origin, Referer, User-Agent, etc.)
  final String? drmLicenseUri; // Raw DRM license URI (kid:...,k:... or JSON)

  /// Parte final y permanente del MPD (`mpd_suffix` en Firestore).
  /// Ej: `/live/c6eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd`.
  /// Cuando está presente, la URL completa se arma en tiempo real con un
  /// token fresco (ver `StreamTokenService`).
  final String? mpdSuffix;

  /// Campos legacy (`base64_code` / `server_number`) que se conservan por
  /// compatibilidad con Firestore. StreamTokenService NO los utiliza: el host
  /// y el token salen siempre de la redirección de la URL fija de Viajar.
  final String? base64Code;

  /// Ver [base64Code].
  final int? serverNumber;

  StreamSource({
    required this.url,
    this.k1,
    this.k2,
    this.label,
    this.clearkeys,
    this.headers,
    this.drmLicenseUri,
    this.mpdSuffix,
    this.base64Code,
    this.serverNumber,
  });

  /// True si este servidor requiere generar un token dinámico antes de reproducir.
  bool get isTokenized => mpdSuffix != null && mpdSuffix!.isNotEmpty;

  StreamSource copyWith({
    String? url,
    String? k1,
    String? k2,
    String? label,
    Map<String, String>? clearkeys,
    Map<String, String>? headers,
    String? drmLicenseUri,
    String? mpdSuffix,
    String? base64Code,
    int? serverNumber,
  }) {
    return StreamSource(
      url: url ?? this.url,
      k1: k1 ?? this.k1,
      k2: k2 ?? this.k2,
      label: label ?? this.label,
      clearkeys: clearkeys ?? this.clearkeys,
      headers: headers ?? this.headers,
      drmLicenseUri: drmLicenseUri ?? this.drmLicenseUri,
      mpdSuffix: mpdSuffix ?? this.mpdSuffix,
      base64Code: base64Code ?? this.base64Code,
      serverNumber: serverNumber ?? this.serverNumber,
    );
  }

  /// Devuelve el string recortado o null si está vacío / no es escalar.
  static String? parseNonEmptyString(dynamic value) {
    if (value == null || value is Map || value is List) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  /// Parsea `server_number` tolerando int, double o String ("6", "c6", "c6eds").
  static int? parseServerNumber(dynamic value) {
    if (value == null) return null;
    if (value is int) return value > 0 ? value : null;
    if (value is num) return value > 0 ? value.toInt() : null;
    final match = RegExp(r'\d+').firstMatch(value.toString());
    if (match == null) return null;
    final parsed = int.tryParse(match.group(0)!);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  /// Normaliza `mpd_suffix` a una ruta absoluta que empieza con `/`.
  ///
  /// Si por error se pega una URL completa (incluso con un token viejo
  /// `tok_...`), se descarta el host y todo hasta el token inclusive, de modo
  /// que sólo queda la parte permanente.
  static String? normalizeMpdSuffix(dynamic raw) {
    final str = parseNonEmptyString(raw);
    if (str == null) return null;

    String path = str;
    final lower = str.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      final uri = Uri.tryParse(str);
      if (uri == null) return null;
      final segments = uri.pathSegments;
      final tokIdx = segments.indexWhere((s) => s.startsWith('tok_'));
      final kept = tokIdx >= 0 ? segments.sublist(tokIdx + 1) : segments;
      path = '/${kept.join('/')}';
      if (uri.hasQuery) path = '$path?${uri.query}';
    } else {
      // Ruta relativa que arranca con un token viejo: "tok_xxx/live/..."
      final noLead = path.startsWith('/') ? path.substring(1) : path;
      if (noLead.startsWith('tok_')) {
        final slash = noLead.indexOf('/');
        path = slash >= 0 ? noLead.substring(slash) : '';
      }
    }

    if (path.isEmpty || path == '/') return null;
    return path.startsWith('/') ? path : '/$path';
  }

  /// URLs relativas de Flow que el usuario puede pegar directamente en el
  /// campo `url` de Firestore. Ejemplo:
  /// `/live/c3eds/ESPN2HD/SA_Live_dash_enc_wl/ESPN2HD.mpd`.
  static final RegExp _flowMpdPathPattern = RegExp(
    r'^/?live/c\d+eds/.+\.mpd$',
    caseSensitive: false,
  );

  /// Hosts de Flow que firman URLs DASH con `tok_...` (mismo criterio que
  /// `FlowSigner.requiresSigning` en el APK original).
  static final RegExp _flowTokenHostPattern = RegExp(
    r'(^|\.)(cvattv\.com\.(ar|py)|flow\.com\.(ar|py)|app\.flow\.com|cvattv\.get-femon\.net)$',
    caseSensitive: false,
  );

  /// Detecta un `url` que contiene **sólo la ruta** del MPD de Flow y la
  /// devuelve normalizada como `mpd_suffix`.
  ///
  /// No toca URLs absolutas (`http://`, `https://`, `//host/...`), HLS,
  /// archivos locales ni rutas que no sean DASH de Flow, para que los links
  /// completos y los `.m3u8` sigan reproduciéndose exactamente como antes.
  static String? normalizeMpdSuffixFromUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;

    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('//')) {
      return null;
    }

    final withoutQuery = trimmed.split(RegExp(r'[?#]')).first;
    if (!_flowMpdPathPattern.hasMatch(withoutQuery)) return null;

    return normalizeMpdSuffix(trimmed);
  }

  /// Detecta el formato tokenizado antiguo que aún puede quedar en Firestore:
  /// una URL completa de Flow con un segmento `tok_...`.
  ///
  /// Se convierte al mismo `mpd_suffix` permanente para que la app reemplace
  /// el token vencido automáticamente. Las URLs DASH completas **sin** token
  /// (p. ej. `https://cdn.ejemplo.com/manifest.mpd`) NO se modifican.
  static String? normalizeMpdSuffixFromFlowUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    if (!_flowTokenHostPattern.hasMatch(uri.host)) return null;

    final segments = uri.pathSegments;
    final tokIdx = segments.indexWhere((s) => s.startsWith('tok_'));
    if (tokIdx < 0 || tokIdx == segments.length - 1) return null;

    var path = '/${segments.sublist(tokIdx + 1).join('/')}';
    if (uri.hasQuery) path = '$path?${uri.query}';
    final withoutQuery = path.split(RegExp(r'[?#]')).first;

    // Igual que el APK original: sólo DASH se firma; HLS va directo.
    if (!withoutQuery.toLowerCase().endsWith('.mpd')) return null;

    return normalizeMpdSuffix(path);
  }

  /// Resuelve el `mpd_suffix` definitivo de un stream, con prioridad:
  /// 1) campo explícito `mpd_suffix` en Firestore;
  /// 2) `url` con sólo la ruta (`/live/cNeds/.../canal.mpd`);
  /// 3) URL completa de Flow con token viejo (`.../tok_.../live/...mpd`).
  static String? resolveMpdSuffix(dynamic rawSuffix, String rawUrl) {
    return normalizeMpdSuffix(rawSuffix) ??
        normalizeMpdSuffixFromUrl(rawUrl) ??
        normalizeMpdSuffixFromFlowUrl(rawUrl);
  }

  factory StreamSource.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['url'] ?? json['original_url'] ?? '';
    final (cleanUrl, pipeHeaders) = splitPipeHeaders(rawUrl.toString());
    final drmLicenseUri = json['drm_license_uri']?.toString();

    // El path permanente puede venir en `mpd_suffix` O directamente en `url`.
    // En el segundo caso la app lo detecta y genera el token sola.
    final mpdSuffix = resolveMpdSuffix(
      json['mpd_suffix'] ?? json['mpdSuffix'],
      cleanUrl,
    );

    // Parse clearkeys map from Firestore or from drm_license_uri if present
    Map<String, String>? parsedClearkeys;
    if (json['clearkeys'] != null && json['clearkeys'] is Map) {
      parsedClearkeys = Map<String, String>.from(
        (json['clearkeys'] as Map).map(
          (key, value) => MapEntry(key.toString(), value.toString()),
        ),
      );
    } else if (drmLicenseUri != null && drmLicenseUri.isNotEmpty) {
      parsedClearkeys = parseDrmLicenseUri(drmLicenseUri);
    }

    // Parse custom HTTP headers (normalized + pipe syntax + smart URL presets)
    final extractedHeaders = extractNormalizedHeaders(json);
    final mergedRaw = <String, String>{
      if (extractedHeaders != null) ...extractedHeaders,
      ...pipeHeaders,
    };
    // Si tiene `mpd_suffix`, no inyectar cabeceras inteligentes desde un `url`
    // residual: StreamTokenService aplicará las cabeceras oficiales del origen.
    final parsedHeaders = mpdSuffix != null
        ? (mergedRaw.isEmpty ? null : mergedRaw)
        : resolveSmartHeaders(
            cleanUrl,
            mergedRaw.isEmpty ? null : mergedRaw,
          );

    return StreamSource(
      url: cleanUrl,
      k1: json['k1']?.toString(),
      k2: json['k2']?.toString(),
      label: json['label']?.toString() ?? json['name']?.toString(),
      clearkeys: parsedClearkeys,
      headers: parsedHeaders,
      drmLicenseUri: drmLicenseUri,
      mpdSuffix: mpdSuffix,
      base64Code:
          parseNonEmptyString(json['base64_code'] ?? json['base64Code']),
      serverNumber:
          parseServerNumber(json['server_number'] ?? json['serverNumber']),
    );
  }

  /// Splits M3U/IPTV pipe-annotated URLs like:
  /// `https://host/live/canal.m3u8|Referer=https://host/&User-Agent=Mozilla/5.0`
  static (String, Map<String, String>) splitPipeHeaders(String rawUrl) {
    final trimmed = rawUrl.trim();
    final pipeIdx = trimmed.indexOf('|');
    if (pipeIdx <= 0 || pipeIdx >= trimmed.length - 1) {
      return (trimmed, const {});
    }
    final cleanUrl = trimmed.substring(0, pipeIdx).trim();
    final headerPart = trimmed.substring(pipeIdx + 1).trim();
    final parsed = <String, String>{};
    for (final pair in headerPart.split('&')) {
      final eqIdx = pair.indexOf('=');
      if (eqIdx <= 0) continue;
      final rawKey = pair.substring(0, eqIdx).trim();
      final rawVal = pair.substring(eqIdx + 1).trim();
      if (rawKey.isNotEmpty && rawVal.isNotEmpty) {
        String decoded = rawVal;
        if (rawVal.contains('%')) {
          try {
            decoded = Uri.decodeComponent(rawVal);
          } catch (_) {}
        }
        parsed[normalizeHeaderKey(rawKey)] = decoded;
      }
    }
    return (cleanUrl, parsed);
  }

  /// Normalizes canonical HTTP header names (`user-agent` -> `User-Agent`,
  /// `referer` -> `Referer`, `origin` -> `Origin`) so custom JSON headers
  /// never collide or duplicate in ExoPlayer.
  static String normalizeHeaderKey(String rawKey) {
    final trimmed = rawKey.trim();
    switch (trimmed.toLowerCase()) {
      case 'user-agent':
      case 'user_agent':
      case 'useragent':
        return 'User-Agent';
      case 'referer':
      case 'referrer':
        return 'Referer';
      case 'origin':
        return 'Origin';
      case 'cookie':
      case 'cookies':
        return 'Cookie';
      case 'authorization':
        return 'Authorization';
      case 'x-flow-origin':
      case 'x_flow_origin':
        return 'X-Flow-Origin';
      default:
        return trimmed;
    }
  }

  /// Extracts and normalizes HTTP headers from a JSON map (supports both nested
  /// `headers` map and flat `user-agent`/`referer`/`origin`/`cookie`/`authorization` keys).
  static Map<String, String>? extractNormalizedHeaders(
      Map<String, dynamic> json) {
    final result = <String, String>{};

    void putHeader(String key, dynamic val) {
      if (val == null) return;
      final str = val.toString().trim();
      if (str.isEmpty) return;
      result[normalizeHeaderKey(key)] = str;
    }

    if (json['headers'] is Map) {
      (json['headers'] as Map).forEach((k, v) {
        if (k != null) putHeader(k.toString(), v);
      });
    }

    // Also support flat header keys if provided directly on the object
    for (final entry in json.entries) {
      final lower = entry.key.toLowerCase();
      if (lower == 'user-agent' ||
          lower == 'user_agent' ||
          lower == 'useragent' ||
          lower == 'referer' ||
          lower == 'referrer' ||
          lower == 'origin' ||
          lower == 'cookie' ||
          lower == 'cookies' ||
          lower == 'authorization') {
        final normKey = normalizeHeaderKey(entry.key);
        if (!result.containsKey(normKey)) {
          putHeader(normKey, entry.value);
        }
      }
    }

    return result.isEmpty ? null : result;
  }

  /// Injects smart preset headers based on stream URL patterns when not already
  /// explicitly specified by the channel JSON.
  static Map<String, String>? resolveSmartHeaders(
    String rawUrl,
    Map<String, String>? existing,
  ) {
    final merged = <String, String>{};
    if (existing != null) {
      existing.forEach((k, v) {
        final norm = normalizeHeaderKey(k);
        if (v.trim().isNotEmpty) {
          merged[norm] = v.trim();
        }
      });
    }

    final lower = rawUrl.trim().toLowerCase();
    if (lower.isEmpty) return merged.isEmpty ? null : merged;

    void putIfAbsent(String key, String value) {
      if (!merged.containsKey(key) || merged[key]!.isEmpty) {
        merged[key] = value;
      }
    }

    // 1. nvideo.net
    if (lower.contains('nvideo.net') || lower.contains('nvideo')) {
      putIfAbsent(
        'User-Agent',
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      );
      putIfAbsent('Referer', 'https://nvideo.net/');
      putIfAbsent('Origin', 'https://nvideo.net');
    }
    // 2. Flow Paraguay (cvattv.com.ar direct edge links & .com.py)
    // Ej: https://edge-mix01-ros.cvattv.com.ar/live/c7eds/GEN__CAM1/SA_Live_dash_enc/GEN__CAM1.mpd
    else if (lower.contains('cvattv.com.ar') ||
        lower.contains('flow.com.py') ||
        lower.contains('cvattv.com.py') ||
        lower.contains('.com.py')) {
      putIfAbsent(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/147.0.0.0 Safari/537.36',
      );
      putIfAbsent('Origin', 'https://portal.app.flow.com.py');
      putIfAbsent('Referer', 'https://portal.app.flow.com.py/');
    }
    // 3. Prime Video / AivAndroidPlayer MPD
    // Ej: http://otte.live.fly.ww.aiv-cdn.net/iad-nitro/live/clients/dash-sd/enc/.../cenc-sd.mpd
    else if (lower.contains('aiv-cdn.net') ||
        lower.contains('iad-nitro') ||
        lower.contains('cenc-sd.mpd') ||
        lower.contains('primevideo.com') ||
        lower.contains('aiv-delivery.net') ||
        lower.contains('pv-cdn.net') ||
        lower.contains('d25xi40x97liuc') ||
        lower.contains('atv-ps')) {
      putIfAbsent('Referer', 'https://www.primevideo.com/');
      putIfAbsent(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AivAndroidPlayer/1.0 (AndroidDevice) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36',
      );
    }
    // 4. Flow Argentina (cdn-token.app.flow.com.ar / cdn-flow-balancer.app.flow.com.ar / flow.com.ar)
    // Ej: https://cdn-token.app.flow.com.ar/cdntoken/v2/generator?path=https://cdn-flow-balancer.app.flow.com.ar/...
    else if (lower.contains('cdn-token.app.flow.com.ar') ||
        lower.contains('cdn-flow-balancer.app.flow.com.ar') ||
        lower.contains('app.flow.com.ar') ||
        lower.contains('flow.com.ar') ||
        lower.contains('cablevisionflow') ||
        lower.contains('telecom.com.ar')) {
      putIfAbsent('Origin', 'https://portal.app.flow.com.ar');
      putIfAbsent('Referer', 'https://portal.app.flow.com.ar/');
      putIfAbsent(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/118.0.0.0 Safari/537.36',
      );
    }
    // 5. Vaughn Live / VaughnSoft HTTP-FLV
    // Ej: https://stream-cdn-iad3.vaughnsoft.net/play/live_simpson_media.flv
    else if (lower.contains('vaughnsoft.net') ||
        lower.contains('vaughn.live')) {
      putIfAbsent('Referer', 'https://vaughn.live/');
      putIfAbsent('Origin', 'https://vaughn.live');
      putIfAbsent(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      );
    }

    return merged.isEmpty ? null : merged;
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{'url': url};
    if (k1 != null) map['k1'] = k1;
    if (k2 != null) map['k2'] = k2;
    if (label != null) map['label'] = label;
    if (clearkeys != null && clearkeys!.isNotEmpty) {
      map['clearkeys'] = clearkeys;
    }
    if (headers != null && headers!.isNotEmpty) {
      map['headers'] = headers;
    }
    if (drmLicenseUri != null && drmLicenseUri!.isNotEmpty) {
      map['drm_license_uri'] = drmLicenseUri;
    }
    if (isTokenized) map['mpd_suffix'] = mpdSuffix;
    if (base64Code != null) map['base64_code'] = base64Code;
    if (serverNumber != null) map['server_number'] = serverNumber;
    return map;
  }

  /// Returns the effective raw drm_license_uri string
  String? get effectiveDrmLicenseUri {
    final isRemoteHttpUrl = drmLicenseUri != null &&
        (drmLicenseUri!.startsWith('http://') ||
            drmLicenseUri!.startsWith('https://'));

    if (clearkeys != null && clearkeys!.isNotEmpty) {
      return clearkeys!.entries
          .map((e) => 'kid:${e.key},k:${e.value}')
          .join(',');
    }
    if (drmLicenseUri != null && drmLicenseUri!.isNotEmpty && !isRemoteHttpUrl) {
      return drmLicenseUri;
    }
    if (k1 != null && k2 != null && k1!.isNotEmpty && k2!.isNotEmpty) {
      return 'kid:$k1,k:$k2';
    }
    return null;
  }

  /// Parses drm_license_uri (e.g. "kid:0Hn_o3V-gzVhH8SL5rpH_w,k:BQWdHLIbZwilXpwm-zji8w" or JSON)
  /// and converts keys from base64url to hex.
  static Map<String, String> parseDrmLicenseUri(String uri) {
    final result = <String, String>{};
    final trimmed = uri.trim();

    // Check for JSON format first
    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          if (decoded['keys'] is List) {
            for (var k in decoded['keys']) {
              if (k is Map && k['kid'] != null && k['k'] != null) {
                result[normalizeKeyToHex(k['kid'].toString())] =
                    normalizeKeyToHex(k['k'].toString());
              }
            }
          } else if (decoded['kid'] != null && decoded['k'] != null) {
            result[normalizeKeyToHex(decoded['kid'].toString())] =
                normalizeKeyToHex(decoded['k'].toString());
          }
        }
        if (result.isNotEmpty) return result;
      } catch (_) {}
    }

    // Pattern 1: kid:VALUE,k:VALUE (comma, space, or semicolon separated)
    final pairRegex = RegExp(
      r'kid:([a-zA-Z0-9_\-=]+)[\s,;]+k:([a-zA-Z0-9_\-=]+)',
      caseSensitive: false,
    );
    for (final match in pairRegex.allMatches(trimmed)) {
      final kid = match.group(1);
      final k = match.group(2);
      if (kid != null && k != null) {
        result[normalizeKeyToHex(kid)] = normalizeKeyToHex(k);
      }
    }

    // Pattern 2 (inverse): k:VALUE,kid:VALUE
    if (result.isEmpty) {
      final inverseRegex = RegExp(
        r'k:([a-zA-Z0-9_\-=]+)[\s,;]+kid:([a-zA-Z0-9_\-=]+)',
        caseSensitive: false,
      );
      for (final match in inverseRegex.allMatches(trimmed)) {
        final k = match.group(1);
        final kid = match.group(2);
        if (kid != null && k != null) {
          result[normalizeKeyToHex(kid)] = normalizeKeyToHex(k);
        }
      }
    }

    return result;
  }

  /// Normalizes a key or key ID to a 32-character hexadecimal string.
  /// If already 32-char hex, returns lowercased hex.
  /// If base64/base64url, decodes and converts to hex string.
  static String normalizeKeyToHex(String keyOrKid) {
    final clean = keyOrKid.trim();
    final hexCandidate = clean.replaceAll('-', '').replaceAll(' ', '');
    // If it's already a 32-character hex string
    if (hexCandidate.length == 32 &&
        RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(hexCandidate)) {
      return hexCandidate.toLowerCase();
    }
    // Try base64 / base64url decoding
    try {
      var b64 = clean.replaceAll('-', '+').replaceAll('_', '/');
      while (b64.length % 4 != 0) {
        b64 += '=';
      }
      final bytes = base64.decode(b64);
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    } catch (_) {
      return clean;
    }
  }

  /// Returns true if this stream has DRM keys (multi-key or legacy single-key)
  bool get hasDrm =>
      (clearkeys != null && clearkeys!.isNotEmpty) ||
      (k1 != null && k2 != null && k1!.isNotEmpty && k2!.isNotEmpty);

  /// Returns true if this stream uses multi-key ClearKey DRM
  bool get hasMultiClearKeys => clearkeys != null && clearkeys!.isNotEmpty;

  /// Returns the effective ClearKey map (multi-key or legacy single-key as map)
  Map<String, String>? get effectiveClearkeys {
    if (clearkeys != null && clearkeys!.isNotEmpty) return clearkeys;
    if (k1 != null && k2 != null && k1!.isNotEmpty && k2!.isNotEmpty) {
      return {k1!: k2!};
    }
    return null;
  }

  /// Returns true if this is a DASH stream (detected by URL, DRM keys or mpd_suffix)
  bool get isDash => isTokenized || url.contains('.mpd') || hasDrm;

  static final RegExp _hlsQueryParamPattern = RegExp(
    r'(?:^|&)(?:output|format|type|ext|protocol|stream_type)=(?:m3u8|hls)(?:&|$)',
    caseSensitive: false,
  );

  /// Devuelve `true` si [rawUrl] corresponde a un stream HLS directo o proxy API
  /// sin extensión (ej. `/api/hls?u=xt%3A...&s=...`, `/hls?...`, `.m3u8`, `chunklist`).
  ///
  /// Excluye manifiestos DASH (`.mpd`) y páginas web/PHP (`.php`, `.html`) para
  /// preservar intacta la resolución de embeds y canales DASH/ClearKey.
  static bool isHlsUrl(String rawUrl) {
    final (cleanUrl, _) = splitPipeHeaders(rawUrl);
    final trimmed = cleanUrl.trim();
    if (trimmed.isEmpty) return false;

    final lower = trimmed.toLowerCase();
    if (lower.contains('.mpd')) return false;

    final uri = Uri.tryParse(trimmed);
    final path =
        (uri?.path ?? trimmed.split(RegExp(r'[?#]')).first).toLowerCase();
    final query = (uri?.query ?? '').toLowerCase();

    if (path.endsWith('.m3u8') ||
        path.endsWith('.m3u') ||
        lower.contains('.m3u8') ||
        lower.contains('.m3u') ||
        lower.contains('chunklist') ||
        lower.contains('/hls/')) {
      return true;
    }

    final isWebPage = path.endsWith('.php') ||
        path.endsWith('.html') ||
        path.endsWith('.htm');
    if (!isWebPage) {
      if (path == '/hls' ||
          path.endsWith('/hls') ||
          path.endsWith('/m3u8') ||
          path.contains('/api/hls') ||
          path.contains('/hls-proxy') ||
          path.contains('/hls_proxy') ||
          path.contains('/hlsproxy')) {
        return true;
      }
    }

    if (query.isNotEmpty && _hlsQueryParamPattern.hasMatch(query)) {
      return true;
    }

    return lower.contains('output=m3u8') ||
        lower.contains('output=hls') ||
        lower.contains('format=m3u8') ||
        lower.contains('format=hls');
  }

  static final RegExp _flvQueryParamPattern = RegExp(
    r'(?:^|&)(?:output|format|type|ext|protocol|stream_type)=flv(?:&|$)',
    caseSensitive: false,
  );

  static const List<String> _directProgressiveExtensions = [
    '.flv',
    '.ts',
    '.mts',
    '.m2ts',
    '.mp4',
    '.m4v',
    '.mkv',
    '.webm',
    '.mov',
    '.aac',
    '.mp3',
  ];

  /// Devuelve `true` si [rawUrl] corresponde a un stream HTTP-FLV directo
  /// (ej. `https://stream-cdn-iad3.vaughnsoft.net/play/live_simpson_media.flv`
  /// o endpoints con `format=flv` / `output=flv` / `type=flv`).
  static bool isFlvUrl(String rawUrl) {
    final (cleanUrl, _) = splitPipeHeaders(rawUrl);
    final trimmed = cleanUrl.trim();
    if (trimmed.isEmpty) return false;

    final lower = trimmed.toLowerCase();
    if (lower.contains('.mpd') || lower.contains('.m3u8')) return false;

    final uri = Uri.tryParse(trimmed);
    final path =
        (uri?.path ?? trimmed.split(RegExp(r'[?#]')).first).toLowerCase();
    final query = (uri?.query ?? '').toLowerCase();

    if (path.endsWith('.flv') ||
        lower.contains('.flv?') ||
        lower.contains('.flv&')) {
      return true;
    }

    if (query.isNotEmpty && _flvQueryParamPattern.hasMatch(query)) {
      return true;
    }

    return lower.contains('output=flv') ||
        lower.contains('format=flv') ||
        lower.contains('type=flv');
  }

  /// Devuelve `true` si [rawUrl] es una URL multimedia directa (DASH, HLS,
  /// FLV o contenedor progresivo directo) que debe enviarse sin scraping HTML
  /// directamente al motor nativo ExoPlayer.
  static bool isDirectMediaUrl(String rawUrl) {
    final (cleanUrl, _) = splitPipeHeaders(rawUrl);
    final trimmed = cleanUrl.trim();
    if (trimmed.isEmpty) return false;

    final lower = trimmed.toLowerCase();
    if (lower.contains('.mpd') || isHlsUrl(trimmed) || isFlvUrl(trimmed)) {
      return true;
    }

    final uri = Uri.tryParse(trimmed);
    final path =
        (uri?.path ?? trimmed.split(RegExp(r'[?#]')).first).toLowerCase();
    if (_directProgressiveExtensions.any(path.endsWith)) {
      return true;
    }

    return lower.contains('output=ts') ||
        lower.contains('output=mpegts') ||
        lower.contains('type=ts');
  }

  /// Returns true if this is an HLS stream (including extensionless HLS proxy APIs)
  bool get isHls {
    if (isTokenized) return false;
    return isHlsUrl(url);
  }

  /// Devuelve `true` si [rawUrl] corresponde a un enlace/canal/video de YouTube
  /// (ej. `https://www.youtube.com/@sumaplay/live`, `https://m.youtube.com/@somosazz/live`,
  /// `https://youtu.be/...`, `@canal`, `youtube:@canal`).
  static bool isYouTubeUrl(String rawUrl) => YouTubeUrlParser.isYouTubeUrl(rawUrl);

  /// Returns true if this is a live/VOD HTTP-FLV stream
  bool get isFlv {
    if (isTokenized || hasDrm) return false;
    return isFlvUrl(url);
  }

  /// Returns true if this is a YouTube channel live or video URL
  bool get isYouTube {
    if (isTokenized || hasDrm) return false;
    return isYouTubeUrl(url);
  }
}

enum StreamType {
  m3u8, // HLS
  mp4, // MP4 video
  flv, // HTTP-FLV live/VOD
  youtube, // YouTube Live / Scheduled / VOD
  dash, // DASH (MPD)
  iframe, // Embed/iframe
}
