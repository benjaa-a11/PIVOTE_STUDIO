import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pivote/core/services/app_remote_config_service.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';

class SoccerService {
  SoccerService({http.Client? client}) : _client = client;

  final http.Client? _client;

  // === PREFETCHING OPTIMIZATION ===
  static Future<SoccerData>? _prefetchFuture;

  /// Pre-carga partidos únicamente cuando la sesión activa y `config/app` están listos.
  static void prefetchLiveSoccerData() {
    debugPrint('🚀 SoccerService: Iniciando pre-fetch de partidos de hoy...');
    final future = SoccerService()._executeFetch(date: 'today');
    _prefetchFuture = future;
    unawaited(future.then((_) {}, onError: (Object e) {
      debugPrint('⚠️ SoccerService: Pre-fetch en background falló: $e');
      if (identical(_prefetchFuture, future)) {
        _prefetchFuture = null;
      }
    }));
  }

  static void resetPrefetch() {
    _prefetchFuture = null;
  }

  /// Normaliza `matchesApiUrl` para tolerar variantes configuradas desde el panel
  /// (por ejemplo con `?date=today`, barra final, solo dominio o `/api/v1`).
  @visibleForTesting
  static String normalizeMatchesBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(trimmed)) {
      trimmed = 'https://$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      final withoutQuery = trimmed.split('?').first.split('#').first;
      return withoutQuery.endsWith('/')
          ? withoutQuery.substring(0, withoutQuery.length - 1)
          : withoutQuery;
    }

    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final lowerPath = path.toLowerCase();
    if (path.isEmpty) {
      path = '/api/v1/matches';
    } else if (lowerPath.endsWith('/api/v1')) {
      path = '$path/matches';
    } else if (lowerPath.endsWith('/api/v1/live')) {
      path = '${path.substring(0, path.length - 5)}/matches';
    }

    return Uri(
      scheme: uri.scheme.toLowerCase(),
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }

  @visibleForTesting
  static Uri buildMatchesUri(String baseUrl, String date) {
    final normalized = normalizeMatchesBaseUrl(baseUrl);
    final uri = Uri.parse(normalized);
    return uri.replace(queryParameters: {'date': date});
  }

  @visibleForTesting
  static Uri buildMatchDetailUri(String baseUrl, String matchId) {
    final normalized = normalizeMatchesBaseUrl(baseUrl);
    return Uri.parse('$normalized/${Uri.encodeComponent(matchId)}');
  }

  Future<SoccerData> fetchLiveSoccerData() => fetchMatches(date: 'today');

  Future<SoccerData> fetchMatches({String date = 'today'}) async {
    if (date == 'today' && _prefetchFuture != null) {
      debugPrint('⚡ SoccerService: Consumiendo data pre-cargada!');
      try {
        final data = await _prefetchFuture!;
        _prefetchFuture = null;
        return data;
      } catch (e) {
        _prefetchFuture = null;
        debugPrint('⚠️ Pre-fetch falló, re-intentando: $e');
        return _executeFetch(date: date);
      }
    }
    return _executeFetch(date: date);
  }

  Future<String> _requireMatchesBaseUrl() async {
    if (!AppRemoteConfigService.isLoaded) {
      await AppRemoteConfigService.load();
    }
    var rawUrl = AppRemoteConfigService.matchesApiUrl;
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      await AppRemoteConfigService.load(forceRefresh: true);
      rawUrl = AppRemoteConfigService.matchesApiUrl;
    }
    final normalized =
        rawUrl != null ? normalizeMatchesBaseUrl(rawUrl) : '';
    if (normalized.isEmpty) {
      throw Exception(
        'Falta configurar `matchesApiUrl` en Firestore (colección `config`, doc `app`).',
      );
    }
    return normalized;
  }

  Future<http.Response> _performGet(Uri uri, Map<String, String> headers) {
    final client = _client;
    if (client != null) {
      return client.get(uri, headers: headers);
    }
    return http.get(uri, headers: headers);
  }

  Future<http.Response> _authorizedGet(Uri uri) async {
    // En Web no enviamos Cache-Control/Pragma/Expires porque la API solo expone
    // Content-Type, Authorization, X-Admin-Token y X-Requested-With en CORS.
    final headers = await AppRemoteConfigService.buildAuthorizedHeaders(
      extra: kIsWeb
          ? const {
              'Accept': 'application/json',
            }
          : const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Pragma': 'no-cache',
              'Expires': '0',
            },
    );

    if (kIsWeb) {
      try {
        return await _performGet(uri, headers)
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        final proxyBase = AppRemoteConfigService.webProxyUrl;
        if (proxyBase == null || proxyBase.isEmpty) rethrow;
        final sep = proxyBase.contains('?') ? '&' : '?';
        final proxiedUrl =
            '$proxyBase${sep}url=${Uri.encodeComponent(uri.toString())}';
        return await _performGet(Uri.parse(proxiedUrl), headers)
            .timeout(const Duration(seconds: 12));
      }
    }

    return await _performGet(uri, headers).timeout(const Duration(seconds: 12));
  }

  Map<String, dynamic> _decodeJsonResponse(
    http.Response response, {
    required String errorContext,
  }) {
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode != 200) {
      String? apiMessage;
      try {
        final errJson = json.decode(bodyText);
        if (errJson is Map && errJson['error'] != null) {
          apiMessage = errJson['error'].toString();
        }
      } catch (_) {}
      throw Exception(
        apiMessage != null && apiMessage.isNotEmpty
            ? '$errorContext (${response.statusCode}): $apiMessage'
            : '$errorContext: ${response.statusCode}',
      );
    }

    final decoded = json.decode(bodyText);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('$errorContext: formato JSON inesperado');
    }
    if (decoded['ok'] == false) {
      throw Exception(
        (decoded['error'] ?? '$errorContext: respuesta inválida').toString(),
      );
    }
    return decoded;
  }

  Future<SoccerData> _executeFetch({String date = 'today'}) async {
    try {
      final baseUrl = await _requireMatchesBaseUrl();
      final uri = buildMatchesUri(baseUrl, date);
      final response = await _authorizedGet(uri);
      final decoded = _decodeJsonResponse(
        response,
        errorContext: 'Error al cargar datos',
      );
      return SoccerData.fromJson(decoded);
    } catch (e) {
      debugPrint('❌ Error en SoccerService._executeFetch($date): $e');
      rethrow;
    }
  }

  Future<SoccerMatchDetail> fetchMatchDetail(String matchId) async {
    try {
      final baseUrl = await _requireMatchesBaseUrl();
      final uri = buildMatchDetailUri(baseUrl, matchId);
      final response = await _authorizedGet(uri);
      final decoded = _decodeJsonResponse(
        response,
        errorContext: 'Error al cargar detalle',
      );
      return SoccerMatchDetail.fromJson(decoded);
    } catch (e) {
      debugPrint('❌ Error en SoccerService.fetchMatchDetail($matchId): $e');
      rethrow;
    }
  }
}
