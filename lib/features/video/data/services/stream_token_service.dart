import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pivote/features/video/data/models/channel.dart';

// ════════════════════════════════════════════════════════════════════════════
// StreamTokenService — Generador automático de URLs MPD tokenizadas.
//
// Flujo para un servidor con `mpd_suffix`:
//   1. Dispara UNA SOLA petición a la URL fija canónica de Viajar:
//      `https://chromecast.cvattv.com.ar/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd`
//      Esa URL devuelve un 503 (Service Unavailable) que redirige
//      automáticamente a un edge con un token JWT fresco:
//      `https://edge-liveXX-YY.cvattv.com.ar/tok_<JWT>/live/c6eds/Viajar/...`
//   2. De la URL de redirección se extraen el **host** (edge) y el **token**
//      (`tok_…`). NO se necesita `base64_code` ni `server_number`.
//   3. Compone la URL final reemplazando el final por el `mpd_suffix`
//      propio de cada canal:
//      `https://<edge-host>/<tok_…>/<mpd_suffix_del_canal>`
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

/// Firma del builder de URI trigger para testing/inyección.
typedef TriggerUriBuilder = Uri Function(int serverNumber, String channelName);

class StreamTokenService {
  StreamTokenService({
    Uri? triggerUri,
    @Deprecated('Ya no se usa: la URL trigger es fija (Viajar). '
        'Usar triggerUri en su lugar.')
    TriggerUriBuilder? triggerUriBuilder,
    this.requestTimeout = defaultRequestTimeout,
    this.tokenCacheTtl = defaultTokenCacheTtl,
    this.maxRedirects = defaultMaxRedirects,
    this.maxAttempts = defaultMaxAttempts,
    HttpClient Function()? httpClientFactory,
    DateTime Function()? clock,
  })  : _triggerUri = triggerUri ?? _defaultTriggerUri,
        // Mantener compatibilidad con tests existentes que inyectan el builder
        _legacyTriggerUriBuilder = triggerUriBuilder,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _clock = clock ?? DateTime.now;

  /// Instancia compartida para toda la app.
  static final StreamTokenService instance = StreamTokenService();

  // ── Configuración por defecto ───────────────────────────────────────────
  static const String triggerHost = 'chromecast.cvattv.com.ar';

  /// URL trigger fija: siempre Viajar. Genera un 503 que redirige al edge
  /// con un token JWT fresco válido para cualquier canal.
  static final Uri _defaultTriggerUri = Uri.https(
    triggerHost,
    '/live/c6eds/Viajar/SA_Live_dash_cenc/Viajar.mpd',
  );

  @Deprecated('Ya no se necesita: el trigger es siempre Viajar.')
  static const int defaultServerNumber = 3;
  static const Duration defaultRequestTimeout = Duration(seconds: 10);
  static const Duration defaultTokenCacheTtl = Duration(minutes: 5);
  static const int defaultMaxRedirects = 6;
  static const int defaultMaxAttempts = 2;
  static const int _maxCacheEntries = 64;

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

  /// Cabeceras que disparan `403 Token required` en el endpoint trigger.
  static const Set<String> _forbiddenTriggerHeaders = {
    'x-flow-origin',
    'origin',
  };

  final Uri _triggerUri;
  final TriggerUriBuilder? _legacyTriggerUriBuilder;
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
  /// el `mpd_suffix` del canal para componer la URL final.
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

    final grant = await _getGlobalGrant(stream, forceRefresh: forceRefresh);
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

  /// Mantiene la firma legacy para retrocompatibilidad de tests que ya
  /// llaman `triggerUriFor(channel, stream)`.
  @Deprecated('El trigger ya no depende del canal. Usar `triggerUri` directamente.')
  Uri triggerUriFor(Channel channel, StreamSource stream) {
    // Si hay un legacy builder inyectado (tests), usarlo.
    if (_legacyTriggerUriBuilder != null) {
      final inferred = inferFromMpdSuffix(stream.mpdSuffix);
      final rawCode = stream.base64Code ?? channel.base64Code;
      final String channelName;
      if (rawCode != null && rawCode.trim().isNotEmpty) {
        channelName = decodeChannelCode(rawCode);
      } else if (inferred?.channelName != null) {
        channelName = inferred!.channelName;
      } else {
        throw StreamTokenException(
          StreamTokenFailure.missingConfig,
          'El canal "${channel.name}" no tiene base64_code ni un mpd_suffix inferible.',
        );
      }
      // ignore: deprecated_member_use_from_same_package
      final server = stream.serverNumber ?? channel.serverNumber ?? inferred?.serverNumber ?? defaultServerNumber;
      return _legacyTriggerUriBuilder!(server, channelName);
    }
    return _triggerUri;
  }

  /// URL disparador como string para [stream] dentro de [channel].
  @Deprecated('El trigger ya no depende del canal. Usar `triggerUrlString` directamente.')
  String triggerUrlFor(Channel channel, StreamSource stream) =>
      // ignore: deprecated_member_use_from_same_package
      triggerUriFor(channel, stream).toString();

  // ── Helpers puros (testeables) ──────────────────────────────────────────

  /// Decodifica `base64_code` (acepta base64 estándar o url-safe, con o sin
  /// padding) y valida que el resultado sea un nombre de canal seguro.
  static String decodeChannelCode(String code) {
    var b64 = code.trim().replaceAll('-', '+').replaceAll('_', '/');
    b64 = b64.replaceAll(RegExp(r'\s'), '');
    if (b64.isEmpty) {
      throw const StreamTokenException(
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

  /// Extrae `(serverNumber, channelName)` de un `mpd_suffix` con formato
  /// estándar `/live/c<N>eds/<Canal>/...` como respaldo cero-configuración.
  static ({int serverNumber, String channelName})? inferFromMpdSuffix(
    String? mpdSuffix,
  ) {
    if (mpdSuffix == null || mpdSuffix.isEmpty) return null;
    final match = RegExp(
      r'^/?live/c(\d+)eds/([A-Za-z0-9_.\-+]+)/',
      caseSensitive: false,
    ).firstMatch(mpdSuffix.trim());
    if (match == null) return null;
    final server = int.tryParse(match.group(1)!);
    final name = match.group(2);
    if (server == null || server <= 0 || name == null || name.isEmpty) {
      return null;
    }
    return (serverNumber: server, channelName: name);
  }

  /// URI trigger por defecto (siempre Viajar).
  @Deprecated('Usar _defaultTriggerUri directamente. Este método se mantiene '
      'solo para retrocompatibilidad de tests.')
  static Uri defaultTriggerUri(int serverNumber, String channelName) =>
      Uri.https(
        triggerHost,
        '/live/c${serverNumber}eds/$channelName/'
        'SA_Live_dash_cenc/$channelName.mpd',
      );

  /// URL trigger fija de Viajar como String (uso directo).
  static String get fixedTriggerUrl => _defaultTriggerUri.toString();

  /// URL trigger por defecto en formato String (legacy).
  @Deprecated('Usar fixedTriggerUrl. Ya no se necesita serverNumber ni channelName.')
  static String buildTriggerUrl(int serverNumber, String channelName) =>
      // ignore: deprecated_member_use_from_same_package
      defaultTriggerUri(serverNumber, channelName).toString();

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

  /// Une el prefijo dinámico (`https://<host>/<tok_...>`) con el sufijo
  /// permanente de Firestore (`mpd_suffix`).
  static String composeMpdUrl(StreamTokenGrant grant, String mpdSuffix) {
    final suffix = mpdSuffix.startsWith('/') ? mpdSuffix : '/$mpdSuffix';
    return '${grant.scheme}://${grant.authority}/${grant.token}$suffix';
  }

  // ── Internos ────────────────────────────────────────────────────────────

  /// Cabeceras para el trigger: omite `X-Flow-Origin` y `Origin` para evitar
  /// `403 Token required` en NEA-CDN-SW.
  Map<String, String> _buildTriggerHeaders(StreamSource stream) {
    final merged = <String, String>{...defaultTriggerHeaders};
    stream.headers?.forEach((k, v) {
      final norm = StreamSource.normalizeHeaderKey(k);
      final trimmed = v.trim();
      if (trimmed.isNotEmpty &&
          !_forbiddenTriggerHeaders.contains(norm.toLowerCase())) {
        merged[norm] = trimmed;
      }
    });
    return merged;
  }

  /// Perfiles de respaldo en caso de que el trigger rechace con 403.
  List<Map<String, String>> _triggerHeaderProfiles(StreamSource stream) {
    final primary = _buildTriggerHeaders(stream);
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
  Future<StreamTokenGrant> _getGlobalGrant(
    StreamSource stream, {
    bool forceRefresh = false,
  }) {
    final now = _clock();

    // 1. Caché válida
    if (!forceRefresh &&
        _globalGrant != null &&
        _globalGrant!.isFresh(tokenCacheTtl, now: now)) {
      return Future.value(_globalGrant!);
    }

    // 2. Petición en vuelo (deduplicación)
    if (_inFlightGlobal != null) return _inFlightGlobal!;

    // 3. Disparar petición nueva
    final effectiveTriggerUri =
        _legacyTriggerUriBuilder != null ? _resolveLegacyTrigger(stream) : _triggerUri;
    final profiles = _triggerHeaderProfiles(stream);
    final future = _fetchWithRetry(effectiveTriggerUri, profiles).then((grant) {
      _globalGrant = grant;
      return grant;
    }).whenComplete(() => _inFlightGlobal = null);

    _inFlightGlobal = future;
    return future;
  }

  /// Resuelve la URI trigger usando el legacy builder (para tests existentes).
  Uri _resolveLegacyTrigger(StreamSource stream) {
    // Con legacy builder, intentamos inferir canal y servidor del mpd_suffix.
    final inferred = inferFromMpdSuffix(stream.mpdSuffix);
    final channelName = inferred?.channelName ?? 'Viajar';
    // ignore: deprecated_member_use_from_same_package
    final server = stream.serverNumber ?? inferred?.serverNumber ?? defaultServerNumber;
    return _legacyTriggerUriBuilder!(server, channelName);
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
        req.followRedirects = false; // Manual: capturamos el 302 Location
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
            // En producción `chromecast.cvattv.com.ar` redirige directamente
            // al edge final (`edge-*.cvattv.com.ar`) en 1 salto: devolver de
            // inmediato ahorra un round-trip completo al manifiesto cenc.
            if (uri.host != triggerUri.host) {
              return lastTokenGrant;
            }
          }
          continue;
        }

        await _discardResponse(res);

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

  StreamTokenGrant _grantFromUri(Uri uri, String token) {
    final scheme = uri.scheme.isEmpty ? 'https' : uri.scheme;
    final isDefaultPort = (scheme == 'https' && uri.port == 443) ||
        (scheme == 'http' && uri.port == 80);
    final authority =
        (uri.hasPort && !isDefaultPort) ? '${uri.host}:${uri.port}' : uri.host;
    return StreamTokenGrant(
      scheme: scheme,
      authority: authority,
      token: token,
      obtainedAt: _clock(),
      expiresAt: extractTokenExpiry(token),
    );
  }

  static String _maskToken(String url) => url.replaceAllMapped(
        RegExp(r'tok_([^/]{0,6})[^/]*'),
        (m) => 'tok_${m.group(1)}…',
      );
}
