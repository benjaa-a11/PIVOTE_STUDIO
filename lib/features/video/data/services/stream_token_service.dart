import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pivote/features/video/data/models/channel.dart';

// ════════════════════════════════════════════════════════════════════════════
// StreamTokenService — Generador automático de URLs MPD tokenizadas.
//
// Flujo para un servidor con `mpd_suffix` (INVARIANTE: la URL trigger es
// SIEMPRE la misma; no depende del canal, del `base64_code` ni del
// `server_number`):
//   1. Dispara UNA SOLA petición a la URL fija canónica de Viajar:
//      `https://chromecast.cvattv.com.ar/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd`
//      El CDN responde 302 (o 503 con cabecera `Location`, según el cliente)
//      y apunta a un edge con un token JWT fresco:
//      `https://edge-liveXX-YY.cvattv.com.ar/tok_<JWT>/live/c6eds/Viajar/SA_Live_dash_enc/Viajar.mpd`
//   2. De esa redirección se toman SOLO el **host** (edge) y el **token**
//      (`tok_…`). El tramo `/live/.../Viajar.mpd` se descarta por completo.
//   3. Se compone la URL final con el `mpd_suffix` del canal:
//      `https://<edge-host>/<tok_…>/<mpd_suffix_del_canal>`
//
// El sufijo puede venir explícito en Firestore (`mpd_suffix`) o inferirse
// automáticamente en `StreamSource.fromJson` desde un `url` que contenga
// solamente la ruta (`/live/c3eds/ESPN2HD/.../ESPN2HD.mpd`) o desde una URL
// completa de Flow con un `tok_` viejo. Las URLs completas sin token y los
// links `.m3u8` NO se modifican.
//
// Escalabilidad y resiliencia:
//   • Caché GLOBAL del grant (host+token) compartido por todos los canales,
//     porque la petición trigger es siempre la misma URL de Viajar.
//   • Respeta el `exp` real del JWT (con tope TTL de 5 min).
//   • Deduplicación de peticiones concurrentes (`_inFlight`).
//   • Reintento automático ante errores de red / timeout / 5xx.
//   • Invalidación explícita cuando el reproductor recibe 401/403/410.
//   • Inyección opcional de `triggerUri`, `httpClientFactory` y `clock`.
// ════════════════════════════════════════════════════════════════════════════

/// Motivo tipado de fallo para que el failover y la UI decidan la acción.
enum StreamTokenFailure {
  missingConfig,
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
  final DateTime? expiresAt;

  const TokenizedStream({
    required this.url,
    required this.headers,
    required this.generatedAt,
    this.expiresAt,
  });
}

/// Prefijo dinámico (host edge + token) devuelto por la redirección.
class StreamTokenGrant {
  final String scheme;
  final String authority; // host o host:port no estándar
  final String token; // tok_...
  final DateTime obtainedAt;
  final DateTime? expiresAt;

  const StreamTokenGrant({
    required this.scheme,
    required this.authority,
    required this.token,
    required this.obtainedAt,
    this.expiresAt,
  });

  bool isFresh(Duration ttl, {DateTime? now}) {
    final current = now ?? DateTime.now();
    if (current.difference(obtainedAt) >= ttl) return false;
    if (expiresAt != null &&
        current.isAfter(expiresAt!.subtract(const Duration(seconds: 30)))) {
      return false;
    }
    return true;
  }
}

class StreamTokenService {
  /// [triggerUri] sólo se inyecta en tests (servidor HTTP local). En producción
  /// se usa [_defaultTriggerUri], que es la URL fija de Viajar.
  StreamTokenService({
    Uri? triggerUri,
    this.requestTimeout = defaultRequestTimeout,
    this.tokenCacheTtl = defaultTokenCacheTtl,
    this.maxRedirects = defaultMaxRedirects,
    this.maxAttempts = defaultMaxAttempts,
    HttpClient Function()? httpClientFactory,
    DateTime Function()? clock,
  })  : _triggerUri = triggerUri ?? _defaultTriggerUri,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _clock = clock ?? DateTime.now;

  /// Instancia compartida para toda la app.
  static final StreamTokenService instance = StreamTokenService();

  // ── Configuración por defecto ───────────────────────────────────────────
  static const String triggerHost = 'chromecast.cvattv.com.ar';

  /// URL trigger fija: siempre Viajar. El CDN responde 302 (o 503 con
  /// `Location`) y entrega un token JWT válido para cualquier canal.
  static final Uri _defaultTriggerUri = Uri.https(
    triggerHost,
    '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
  );

  static const Duration defaultRequestTimeout = Duration(seconds: 10);
  static const Duration defaultTokenCacheTtl = Duration(minutes: 5);
  static const int defaultMaxRedirects = 6;
  static const int defaultMaxAttempts = 2;

  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36';

  static const String defaultReferer = 'https://portal.app.flow.com.py/';

  /// Cabeceras para la petición disparador (`chromecast.cvattv.com.ar`).
  ///
  /// IMPORTANTE: NO incluir `X-Flow-Origin` ni `Origin` en el trigger:
  /// NEA-CDN-SW rechaza ambos con `HTTP 403 Token required`.
  static const Map<String, String> defaultTriggerHeaders = {
    'Referer': defaultReferer,
    'User-Agent': defaultUserAgent,
  };

  /// Cabeceras base de reproducción para el edge MPD y sus segmentos.
  static const Map<String, String> defaultPlaybackHeaders = {
    'Referer': defaultReferer,
    'User-Agent': defaultUserAgent,
  };

  final Uri _triggerUri;
  final Duration requestTimeout;
  final Duration tokenCacheTtl;
  final int maxRedirects;
  final int maxAttempts;
  final HttpClient Function() _httpClientFactory;
  final DateTime Function() _clock;

  /// Caché GLOBAL: un solo grant (host+token) compartido por todos los canales,
  /// porque el trigger es siempre la misma URL de Viajar.
  StreamTokenGrant? _globalGrant;
  Future<StreamTokenGrant>? _inFlightGlobal;

  /// Cabeceras base de reproducción para servidores tokenizados.
  Map<String, String> get playbackHeaders => defaultPlaybackHeaders;

  // ── API pública ─────────────────────────────────────────────────────────

  /// Genera la URL MPD completa y válida (con token fresco) y las cabeceras
  /// efectivas para [stream].
  ///
  /// La petición trigger es SIEMPRE la URL fija de Viajar; sólo se necesita
  /// el `mpd_suffix` del canal para componer la URL final. Éste puede estar
  /// escrito en Firestore o haberse inferido automáticamente desde un `url`
  /// con sólo la ruta (ver `StreamSource.resolveMpdSuffix`).
  /// Ya NO se necesitan `base64_code` ni `server_number`.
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

    if (forceRefresh) _globalGrant = null;

    final grant = await _getGlobalGrant(forceRefresh: forceRefresh);
    final url = composeMpdUrl(grant, suffix);

    final basePlayback = _buildPlaybackHeaders(stream);
    final effectiveHeaders =
        StreamSource.resolveSmartHeaders(url, basePlayback) ?? basePlayback;

    debugPrint('✅ StreamTokenService: URL generada para "${channel.name}": '
        '${_maskToken(url)}');

    return TokenizedStream(
      url: url,
      headers: Map.unmodifiable(effectiveHeaders),
      generatedAt: grant.obtainedAt,
      expiresAt: grant.expiresAt,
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

  /// Descarta el token global en caché (usar ante 401/403/token vencido).
  /// Como el grant es global (compartido por todos los canales), invalidar
  /// cualquier canal invalida el token para todos.
  void invalidate(Channel channel, StreamSource stream) {
    _globalGrant = null;
  }

  void clearCache() {
    _globalGrant = null;
    _inFlightGlobal = null;
  }

  /// La URI trigger es SIEMPRE la misma (Viajar). Este getter la expone
  /// para logging, debugging y tests.
  Uri get triggerUri => _triggerUri;

  /// URI trigger como string.
  String get triggerUrlString => _triggerUri.toString();

  // ── Helpers puros (testeables) ──────────────────────────────────────────

  /// URL trigger fija de Viajar como String (uso directo).
  static String get fixedTriggerUrl => _defaultTriggerUri.toString();

  /// Devuelve el segmento `tok_...` de [uri] o null.
  static String? extractToken(Uri uri) {
    for (final segment in uri.pathSegments) {
      if (segment.startsWith('tok_') && segment.length > 4) return segment;
    }
    return null;
  }

  /// Extrae la fecha de expiración (`exp`, Unix segundos) si el token `tok_`
  /// contiene un JWT estándar. Devuelve `null` si no aplica.
  static DateTime? extractTokenExpiry(String token) {
    if (!token.startsWith('tok_')) return null;
    final parts = token.substring(4).split('.');
    if (parts.length < 2) return null;
    try {
      var payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (payload.length % 4 != 0) {
        payload += '=';
      }
      final decoded = jsonDecode(utf8.decode(base64.decode(payload)));
      if (decoded is! Map) return null;
      final rawExp = decoded['exp'];
      final expSeconds = rawExp is int
          ? rawExp
          : int.tryParse(rawExp?.toString() ?? '');
      if (expSeconds == null || expSeconds <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(
        expSeconds * 1000,
        isUtc: true,
      ).toLocal();
    } catch (_) {
      return null;
    }
  }

  /// Extrae de una URL de redirección --TODO lo que necesitamos: el host del
  /// edge y el token `tok_…`. El resto del path (el `Viajar.mpd` del trigger)
  /// se ignora porque se reemplazará por el `mpd_suffix` del canal.
  ///
  /// Normaliza el puerto por defecto (`https://host:443` → `host`) y lee la
  /// expiración real del JWT cuando está disponible. Devuelve `null` si la
  /// URI no contiene un token.
  static StreamTokenGrant? grantFromRedirect(
    Uri uri, {
    DateTime? obtainedAt,
  }) {
    final token = extractToken(uri);
    if (token == null) return null;

    final scheme = uri.scheme.isEmpty ? 'https' : uri.scheme;
    final isDefaultPort = (scheme == 'https' && uri.port == 443) ||
        (scheme == 'http' && uri.port == 80);
    final authority =
        (uri.hasPort && !isDefaultPort) ? '${uri.host}:${uri.port}' : uri.host;

    return StreamTokenGrant(
      scheme: scheme,
      authority: authority,
      token: token,
      obtainedAt: obtainedAt ?? DateTime.now(),
      expiresAt: extractTokenExpiry(token),
    );
  }

  /// Une el prefijo dinámico (`https://<host>/<tok_...>`) con el sufijo
  /// permanente de Firestore (`mpd_suffix`).
  static String composeMpdUrl(StreamTokenGrant grant, String mpdSuffix) {
    final suffix = mpdSuffix.startsWith('/') ? mpdSuffix : '/$mpdSuffix';
    return '${grant.scheme}://${grant.authority}/${grant.token}$suffix';
  }

  // ── Internos ────────────────────────────────────────────────────────────

  /// Cabeceras del trigger: son FIJAS. Nunca se mezclan cabeceras del canal
  /// (ni `X-Flow-Origin` ni `Origin`) porque NEA-CDN-SW responde
  /// `403 Token required`.
  Map<String, String> _buildTriggerHeaders() =>
      Map<String, String>.from(defaultTriggerHeaders);

  /// Perfiles de respaldo en caso de que el trigger rechace con 403.
  List<Map<String, String>> _triggerHeaderProfiles() {
    final primary = _buildTriggerHeaders();
    final minimalUa = <String, String>{
      'User-Agent': primary['User-Agent'] ?? defaultUserAgent,
    };
    return [primary, minimalUa];
  }

  Map<String, String> _buildPlaybackHeaders(StreamSource stream) {
    final merged = <String, String>{...defaultPlaybackHeaders};
    stream.headers?.forEach((k, v) {
      final trimmed = v.trim();
      if (trimmed.isNotEmpty) {
        merged[StreamSource.normalizeHeaderKey(k)] = trimmed;
      }
    });
    return merged;
  }

  /// Obtiene el grant global (host + token), reutilizando el que esté en caché
  /// si aún es válido, o pidiendo uno nuevo a la URL fija de Viajar.
  Future<StreamTokenGrant> _getGlobalGrant({bool forceRefresh = false}) {
    final now = _clock();

    // 1. Caché válida
    if (!forceRefresh &&
        _globalGrant != null &&
        _globalGrant!.isFresh(tokenCacheTtl, now: now)) {
      return Future.value(_globalGrant!);
    }

    // 2. Petición en vuelo (deduplicación)
    if (_inFlightGlobal != null) return _inFlightGlobal!;

    // 3. Disparar petición nueva a la URL FIJA de Viajar. El canal no interviene.
    final profiles = _triggerHeaderProfiles();
    final future = _fetchWithRetry(_triggerUri, profiles).then((grant) {
      _globalGrant = grant;
      return grant;
    }).whenComplete(() => _inFlightGlobal = null);

    _inFlightGlobal = future;
    return future;
  }

  Future<StreamTokenGrant> _fetchWithRetry(
    Uri triggerUri,
    List<Map<String, String>> headerProfiles,
  ) async {
    StreamTokenException? lastError;

    for (var profileIdx = 0; profileIdx < headerProfiles.length; profileIdx++) {
      final headers = headerProfiles[profileIdx];
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          return await _fetchGrant(triggerUri, headers);
        } on StreamTokenException catch (e) {
          lastError = e;
          debugPrint(
            '⚠️ StreamTokenService perfil ${profileIdx + 1}/${headerProfiles.length} '
            'intento $attempt/$maxAttempts: $e',
          );
          if (e.reason == StreamTokenFailure.httpError &&
              e.statusCode == 403 &&
              profileIdx + 1 < headerProfiles.length) {
            // Probar inmediatamente el siguiente perfil de cabeceras.
            break;
          }
          if (!e.isTransient || attempt == maxAttempts) rethrow;
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
        }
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
      ..autoUncompress = true
      ..badCertificateCallback = (cert, host, port) =>
          host == 'cvattv.com.ar' || host.endsWith('.cvattv.com.ar');

    try {
      var uri = triggerUri;
      StreamTokenGrant? lastTokenGrant;

      for (var hop = 0; hop <= maxRedirects; hop++) {
        final req = await client.getUrl(uri).timeout(requestTimeout);
        req.followRedirects = false; // Manual: capturamos el Location
        headers.forEach(
          (k, v) => req.headers.set(k, v, preserveHeaderCase: true),
        );
        req.headers.set(HttpHeaders.acceptHeader, '*/*');

        final res = await req.close().timeout(requestTimeout);
        final status = res.statusCode;
        final location = res.headers.value(HttpHeaders.locationHeader);
        final isRedirect = res.isRedirect || (status >= 300 && status < 400);

        // El trigger puede responder 302 o 503 "Service Unavailable" con una
        // cabecera `Location` hacia el edge. En ambos casos lo único que
        // importa es el host + el `tok_`. Para 5xx sólo seguimos el Location
        // si contiene un token, para no perseguir páginas de error.
        Uri? nextUri;
        if (location != null && location.isNotEmpty) {
          final resolved = uri.resolve(location);
          if (isRedirect || (status >= 500 && extractToken(resolved) != null)) {
            nextUri = resolved;
          }
        }

        if (nextUri != null) {
          await _discardResponse(res);
          uri = nextUri;
          final hopGrant = grantFromRedirect(uri, obtainedAt: _clock());
          if (hopGrant != null) {
            lastTokenGrant = hopGrant;
            // En producción `chromecast.cvattv.com.ar` cambia al edge en el
            // primer salto: devolvemos host+token sin pedir el manifiesto cenc.
            if (uri.host != triggerUri.host) return hopGrant;
          }
          continue;
        }

        if (isRedirect) {
          await _discardResponse(res);
          if (lastTokenGrant != null) return lastTokenGrant;
          throw StreamTokenException(
            StreamTokenFailure.noToken,
            'Redirección $status sin cabecera Location útil.',
            statusCode: status,
          );
        }

        await _discardResponse(res);

        final finalGrant = grantFromRedirect(uri, obtainedAt: _clock());
        if (finalGrant != null) return finalGrant;
        if (lastTokenGrant != null) return lastTokenGrant;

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

  static String _maskToken(String url) => url.replaceAllMapped(
        RegExp(r'tok_([^/]{0,6})[^/]*'),
        (m) => 'tok_${m.group(1)}…',
      );
}
