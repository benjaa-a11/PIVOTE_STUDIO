import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pivote/features/video/data/models/channel.dart';

// ════════════════════════════════════════════════════════════════════════════
// StreamTokenService — Generador automático de URLs MPD tokenizadas.
//
// Flujo para un servidor con `mpd_suffix`:
//   1. Decodifica `base64_code` → nombre interno del canal (ej: "ESPN2_Arg").
//   2. Arma la URL "disparador" en el host de tokens con `server_number`.
//   3. Sigue las redirecciones HTTP (301/302/303/307/308) sin descargar el
//      manifiesto completo y extrae el host edge + segmento `tok_...`.
//   4. Compone `https://<edge-host>/<tok_...><mpd_suffix>`.
//
// Escalabilidad y resiliencia:
//   • Caché de corta duración por trigger URL (reutiliza tokens entre
//     servidores del mismo canal que compartan `base64_code` y `server_number`).
//   • Deduplicación de peticiones concurrentes (`_inFlight`).
//   • Reintento automático ante errores de red / timeout / 5xx.
//   • Invalidación explícita cuando el reproductor recibe 401/403/410.
//   • Inyección opcional de `triggerUriBuilder`, `httpClientFactory` y `clock`
//     para soportar futuros orígenes y tests HTTP reales.
// ════════════════════════════════════════════════════════════════════════════

/// Motivo tipado de fallo para que el failover y la UI decidan la acción.
enum StreamTokenFailure {
  missingConfig,
  invalidBase64,
  network,
  timeout,
  httpError,
  noToken,
  unsupportedPlatform,
}

class StreamTokenException implements Exception {
  final StreamTokenFailure reason;
  final String message;
  final int? statusCode;

  const StreamTokenException(this.reason, this.message, {this.statusCode});

  /// Fallos transitorios que vale la pena reintentar.
  bool get isTransient =>
      reason == StreamTokenFailure.network ||
      reason == StreamTokenFailure.timeout ||
      (reason == StreamTokenFailure.httpError &&
          statusCode != null &&
          statusCode! >= 500);

  /// Mensaje amigable listo para mostrar si todos los servidores fallan.
  String get userMessage {
    switch (reason) {
      case StreamTokenFailure.network:
        return 'Sin conexión para obtener el acceso al canal.';
      case StreamTokenFailure.timeout:
        return 'El servidor de acceso tardó demasiado en responder.';
      case StreamTokenFailure.httpError:
        return statusCode != null
            ? 'El servidor rechazó la solicitud (HTTP $statusCode).'
            : 'El servidor rechazó la solicitud del canal.';
      case StreamTokenFailure.noToken:
        return 'El canal no entregó un token válido en este momento.';
      case StreamTokenFailure.missingConfig:
      case StreamTokenFailure.invalidBase64:
        return 'Configuración incompleta para este servidor.';
      case StreamTokenFailure.unsupportedPlatform:
        return 'Este formato no está disponible en esta plataforma.';
    }
  }

  @override
  String toString() =>
      'StreamTokenException(${reason.name}${statusCode != null ? ', HTTP $statusCode' : ''}): $message';
}

/// Resultado listo para entregar al reproductor nativo.
class TokenizedStream {
  final String url;
  final Map<String, String> headers;
  final DateTime generatedAt;

  const TokenizedStream({
    required this.url,
    required this.headers,
    required this.generatedAt,
  });
}

/// Prefijo dinámico (host edge + token) devuelto por la redirección.
class StreamTokenGrant {
  final String scheme;
  final String authority; // host[:port]
  final String token; // tok_...
  final DateTime obtainedAt;

  const StreamTokenGrant({
    required this.scheme,
    required this.authority,
    required this.token,
    required this.obtainedAt,
  });

  bool isFresh(Duration ttl, {DateTime? now}) =>
      (now ?? DateTime.now()).difference(obtainedAt) < ttl;
}

typedef TriggerUriBuilder = Uri Function(int serverNumber, String channelName);

class StreamTokenService {
  StreamTokenService({
    TriggerUriBuilder? triggerUriBuilder,
    this.requestTimeout = defaultRequestTimeout,
    this.tokenCacheTtl = defaultTokenCacheTtl,
    this.maxRedirects = defaultMaxRedirects,
    this.maxAttempts = defaultMaxAttempts,
    HttpClient Function()? httpClientFactory,
    DateTime Function()? clock,
  })  : _triggerUriBuilder = triggerUriBuilder ?? defaultTriggerUri,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _clock = clock ?? DateTime.now;

  /// Instancia compartida para toda la app.
  static final StreamTokenService instance = StreamTokenService();

  // ── Configuración por defecto ───────────────────────────────────────────
  static const String triggerHost = 'chromecast.cvattv.com.ar';
  static const int defaultServerNumber = 3;
  static const Duration defaultRequestTimeout = Duration(seconds: 10);
  static const Duration defaultTokenCacheTtl = Duration(minutes: 3);
  static const int defaultMaxRedirects = 6;
  static const int defaultMaxAttempts = 2;
  static const int _maxCacheEntries = 64;

  /// Cabeceras requeridas por el origen para evitar bloqueo 403 Forbidden.
  /// También se reenvían al reproductor de video para manifiesto y segmentos.
  static const Map<String, String> defaultHeaders = {
    'X-Flow-Origin': 'Android',
    'Referer': 'https://portal.app.flow.com.py/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36',
  };

  final TriggerUriBuilder _triggerUriBuilder;
  final Duration requestTimeout;
  final Duration tokenCacheTtl;
  final int maxRedirects;
  final int maxAttempts;
  final HttpClient Function() _httpClientFactory;
  final DateTime Function() _clock;

  final Map<String, StreamTokenGrant> _cache = {};
  final Map<String, Future<StreamTokenGrant>> _inFlight = {};

  /// Cabeceras base de reproducción para servidores tokenizados.
  Map<String, String> get playbackHeaders => defaultHeaders;

  // ── API pública ─────────────────────────────────────────────────────────

  /// Genera la URL MPD completa y válida (con token fresco) y las cabeceras
  /// efectivas para [stream].
  ///
  /// `base64_code` / `server_number` del stream tienen prioridad sobre los
  /// del canal, permitiendo múltiples servidores tokenizados por canal.
  /// Lanza [StreamTokenException] si no puede generarse.
  Future<TokenizedStream> resolve({
    required Channel channel,
    required StreamSource stream,
    bool forceRefresh = false,
  }) async {
    final suffix = stream.mpdSuffix;
    if (suffix == null || suffix.isEmpty) {
      throw const StreamTokenException(
        StreamTokenFailure.missingConfig,
        'El servidor no tiene mpd_suffix.',
      );
    }

    final triggerUri = triggerUriFor(channel, stream);
    final triggerKey = triggerUri.toString();
    final headers = _requestHeaders(stream);

    if (forceRefresh) _cache.remove(triggerKey);

    final grant = await _grantFor(triggerUri, triggerKey, headers);
    final url = composeMpdUrl(grant, suffix);

    // Las cabeceras de reproducción conservan las del token (X-Flow-Origin,
    // Referer, User-Agent) y completan las inteligentes del edge sin pisarlas.
    final effectiveHeaders =
        StreamSource.resolveSmartHeaders(url, headers) ?? headers;

    debugPrint('✅ StreamTokenService: URL generada para "${channel.name}": '
        '${_maskToken(url)}');

    return TokenizedStream(
      url: url,
      headers: Map.unmodifiable(effectiveHeaders),
      generatedAt: grant.obtainedAt,
    );
  }

  /// Conveniencia que devuelve solo la URL final o `null` en caso de error.
  Future<String?> generateValidMpdUrl(
    Channel channel,
    StreamSource stream, {
    bool forceRefresh = false,
  }) async {
    try {
      final result = await resolve(
        channel: channel,
        stream: stream,
        forceRefresh: forceRefresh,
      );
      return result.url;
    } on StreamTokenException catch (e) {
      debugPrint('❌ Error generando token para ${channel.name}: $e');
      return null;
    }
  }

  /// Descarta el token en caché de [stream] (usar ante 401/403/token vencido).
  void invalidate(Channel channel, StreamSource stream) {
    try {
      _cache.remove(triggerUriFor(channel, stream).toString());
    } on StreamTokenException {
      // Config inválida: no hay nada cacheado.
    }
  }

  void clearCache() => _cache.clear();

  /// URI disparador para [stream] dentro de [channel].
  Uri triggerUriFor(Channel channel, StreamSource stream) {
    final code = stream.base64Code ?? channel.base64Code;
    if (code == null || code.trim().isEmpty) {
      throw StreamTokenException(
        StreamTokenFailure.missingConfig,
        'El canal "${channel.name}" no tiene base64_code.',
      );
    }
    final server =
        stream.serverNumber ?? channel.serverNumber ?? defaultServerNumber;
    return _triggerUriBuilder(server, decodeChannelCode(code));
  }

  /// URL disparador como string para [stream] dentro de [channel].
  String triggerUrlFor(Channel channel, StreamSource stream) =>
      triggerUriFor(channel, stream).toString();

  // ── Helpers puros (testeables) ──────────────────────────────────────────

  /// Decodifica `base64_code` (acepta base64 estándar o url-safe, con o sin
  /// padding) y valida que el resultado sea un nombre de canal seguro.
  static String decodeChannelCode(String code) {
    var b64 = code.trim().replaceAll('-', '+').replaceAll('_', '/');
    b64 = b64.replaceAll(RegExp(r'\s'), '');
    if (b64.isEmpty) {
      throw StreamTokenException(
        StreamTokenFailure.invalidBase64,
        'base64_code vacío.',
      );
    }
    while (b64.length % 4 != 0) {
      b64 += '=';
    }
    String decoded;
    try {
      decoded = utf8.decode(base64.decode(b64)).trim();
    } catch (_) {
      throw StreamTokenException(
        StreamTokenFailure.invalidBase64,
        'base64_code inválido: "$code".',
      );
    }
    if (!RegExp(r'^[A-Za-z0-9_.\-+]+$').hasMatch(decoded)) {
      throw StreamTokenException(
        StreamTokenFailure.invalidBase64,
        'base64_code decodifica a un nombre no válido: "$decoded".',
      );
    }
    return decoded;
  }

  /// URI disparador por defecto.
  /// IMPORTANTE: debe terminar en `SA_Live_dash_cenc/<canal>.mpd` para que el
  /// origen devuelva la redirección que contiene el token `tok_`.
  static Uri defaultTriggerUri(int serverNumber, String channelName) =>
      Uri.https(
        triggerHost,
        '/live/c${serverNumber}eds/$channelName/'
        'SA_Live_dash_cenc/$channelName.mpd',
      );

  /// URL disparador por defecto en formato String.
  static String buildTriggerUrl(int serverNumber, String channelName) =>
      defaultTriggerUri(serverNumber, channelName).toString();

  /// Devuelve el segmento `tok_...` de [uri] o null.
  static String? extractToken(Uri uri) {
    for (final segment in uri.pathSegments) {
      if (segment.startsWith('tok_') && segment.length > 4) return segment;
    }
    return null;
  }

  /// Une el prefijo dinámico (`https://<host>/<tok_...>`) con el sufijo
  /// permanente de Firestore (`mpd_suffix`).
  static String composeMpdUrl(StreamTokenGrant grant, String mpdSuffix) {
    final suffix = mpdSuffix.startsWith('/') ? mpdSuffix : '/$mpdSuffix';
    return '${grant.scheme}://${grant.authority}/${grant.token}$suffix';
  }

  // ── Internos ────────────────────────────────────────────────────────────

  Map<String, String> _requestHeaders(StreamSource stream) {
    final merged = <String, String>{...defaultHeaders};
    stream.headers?.forEach((k, v) {
      if (v.trim().isNotEmpty) {
        merged[StreamSource.normalizeHeaderKey(k)] = v.trim();
      }
    });
    return merged;
  }

  Future<StreamTokenGrant> _grantFor(
    Uri triggerUri,
    String triggerKey,
    Map<String, String> headers,
  ) {
    final now = _clock();
    final cached = _cache[triggerKey];
    if (cached != null && cached.isFresh(tokenCacheTtl, now: now)) {
      return Future.value(cached);
    }

    final pending = _inFlight[triggerKey];
    if (pending != null) return pending;

    final future = _fetchWithRetry(triggerUri, headers).then((grant) {
      _evictExpiredIfNeeded();
      _cache[triggerKey] = grant;
      return grant;
    }).whenComplete(() => _inFlight.remove(triggerKey));

    _inFlight[triggerKey] = future;
    return future;
  }

  void _evictExpiredIfNeeded() {
    if (_cache.length < _maxCacheEntries) return;
    final now = _clock();
    _cache.removeWhere((_, g) => !g.isFresh(tokenCacheTtl, now: now));
    while (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  Future<StreamTokenGrant> _fetchWithRetry(
    Uri triggerUri,
    Map<String, String> headers,
  ) async {
    StreamTokenException? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await _fetchGrant(triggerUri, headers);
      } on StreamTokenException catch (e) {
        lastError = e;
        debugPrint('⚠️ StreamTokenService intento $attempt/$maxAttempts: $e');
        if (!e.isTransient || attempt == maxAttempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
    throw lastError!;
  }

  Future<StreamTokenGrant> _fetchGrant(
    Uri triggerUri,
    Map<String, String> headers,
  ) async {
    if (kIsWeb) {
      throw const StreamTokenException(
        StreamTokenFailure.unsupportedPlatform,
        'La generación de tokens no está disponible en web.',
      );
    }

    final client = _httpClientFactory()
      ..connectionTimeout = requestTimeout
      ..idleTimeout = requestTimeout
      ..autoUncompress = true;

    try {
      var uri = triggerUri;
      StreamTokenGrant? lastTokenGrant;

      for (var hop = 0; hop <= maxRedirects; hop++) {
        final req = await client.getUrl(uri).timeout(requestTimeout);
        req.followRedirects = false; // Manual: capturamos cada Location
        headers.forEach(
          (k, v) => req.headers.set(k, v, preserveHeaderCase: true),
        );
        req.headers.set(HttpHeaders.acceptHeader, '*/*');

        final res = await req.close().timeout(requestTimeout);
        final status = res.statusCode;

        if (res.isRedirect || (status >= 300 && status < 400)) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await _discardResponse(res);
          if (location == null || location.isEmpty) {
            if (lastTokenGrant != null) return lastTokenGrant;
            throw StreamTokenException(
              StreamTokenFailure.noToken,
              'Redirección $status sin cabecera Location.',
              statusCode: status,
            );
          }
          uri = uri.resolve(location);
          final hopToken = extractToken(uri);
          if (hopToken != null) {
            lastTokenGrant = _grantFromUri(uri, hopToken);
          }
          continue;
        }

        // Llegamos al destino final (sin descargar el cuerpo del manifiesto).
        await _discardResponse(res);

        // Igual que http.get -> response.request?.url: si la URL final ya trae
        // `tok_`, devolvemos su host + token incluso si la ruta cenc devolviera
        // 403/404, ya que el sufijo real (mpd_suffix) es el que reproduciremos.
        final finalToken = extractToken(uri);
        if (finalToken != null) {
          return _grantFromUri(uri, finalToken);
        }
        if (lastTokenGrant != null) {
          return lastTokenGrant;
        }

        if (status >= 400) {
          throw StreamTokenException(
            StreamTokenFailure.httpError,
            'El origen respondió HTTP $status (posible bloqueo o canal fuera de aire).',
            statusCode: status,
          );
        }

        throw StreamTokenException(
          StreamTokenFailure.noToken,
          'El servidor no devolvió un token válido (tok_). Posible bloqueo o canal fuera de aire.',
          statusCode: status,
        );
      }

      if (lastTokenGrant != null) return lastTokenGrant;
      throw const StreamTokenException(
        StreamTokenFailure.noToken,
        'Demasiadas redirecciones sin token.',
      );
    } on StreamTokenException {
      rethrow;
    } on TimeoutException {
      throw const StreamTokenException(
        StreamTokenFailure.timeout,
        'Tiempo de espera agotado al generar el token.',
      );
    } on SocketException catch (e) {
      throw StreamTokenException(StreamTokenFailure.network, e.message);
    } on HandshakeException catch (e) {
      throw StreamTokenException(StreamTokenFailure.network, e.message);
    } on HttpException catch (e) {
      throw StreamTokenException(StreamTokenFailure.network, e.message);
    } finally {
      client.close(force: true);
    }
  }

  /// Cancela la lectura del cuerpo sin bufferizar manifiestos innecesarios.
  Future<void> _discardResponse(HttpClientResponse res) async {
    try {
      await res.listen((_) {}).cancel();
    } catch (_) {}
  }

  StreamTokenGrant _grantFromUri(Uri uri, String token) => StreamTokenGrant(
        scheme: uri.scheme.isEmpty ? 'https' : uri.scheme,
        authority: uri.hasPort ? '${uri.host}:${uri.port}' : uri.host,
        token: token,
        obtainedAt: _clock(),
      );

  static String _maskToken(String url) => url.replaceAllMapped(
        RegExp(r'tok_([^/]{0,6})[^/]*'),
        (m) => 'tok_${m.group(1)}…',
      );
}
