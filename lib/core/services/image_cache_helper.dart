import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;

/// Servicio centralizado de caché de imágenes para toda la app.
///
/// Provee:
/// - [customCacheManager]: Manager principal con User-Agent personalizado (evita bloqueos CDN)
/// - [logoCacheManager]: Manager optimizado para logos pequeños (escudos, radios, canales)
/// - [warmUpCache]: Pre-carga imágenes en background para evitar el "primer arranque lento"
/// - [configurePaintingCache]: Configura el caché de imágenes en RAM de Flutter
class ImageCacheHelper {
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/121.0.0.0 Safari/537.36';

  /// Manager principal para imágenes de alta calidad (banners, fondos)
  /// - 500 objetos en caché
  /// - 30 días de retención (logos/imágenes rara vez cambian)
  static final CacheManager customCacheManager = CacheManager(
    Config(
      'pivote_custom_cache_v2',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 500,
      repo: kIsWeb
          ? NonStoringObjectProvider()
          : JsonCacheInfoRepository(databaseName: 'pivote_custom_cache_v2'),
      fileService: HttpFileService(
        httpClient: _UserAgentClient(http.Client(), _userAgent),
      ),
    ),
  );

  /// Manager especializado para logos pequeños (escudos, radios, canales)
  /// Configurado con retención máxima — estos logos cambian muy raramente.
  static final CacheManager logoCacheManager = CacheManager(
    Config(
      'pivote_logo_cache_v2',
      stalePeriod: const Duration(days: 60),
      maxNrOfCacheObjects: 1000,
      repo: kIsWeb
          ? NonStoringObjectProvider()
          : JsonCacheInfoRepository(databaseName: 'pivote_logo_cache_v2'),
      fileService: HttpFileService(
        httpClient: _UserAgentClient(http.Client(), _userAgent),
      ),
    ),
  );

  /// Configura los límites del caché de imágenes en RAM de Flutter.
  /// Debe llamarse una sola vez al inicio de la app (en main()).
  ///
  /// 1500 imágenes / 150 MB: equilibrio entre retención de logos y
  /// presión de RAM en dispositivos de gama media (2-4 GB RAM).
  static void configurePaintingCache() {
    // 1500 imágenes en RAM (default: 1000)
    PaintingBinding.instance.imageCache.maximumSize = 1500;
    // 150 MB en RAM (default: 100 MB). 300 MB causaba OOM en gama media.
    PaintingBinding.instance.imageCache.maximumSizeBytes = 150 * 1024 * 1024;
    debugPrint('✅ Flutter image cache configurado: 1500 imgs / 150 MB');
  }

  static final Set<String> _queuedOrWarmedUrls = <String>{};
  static final Queue<({String url, bool isLogos})> _warmUpQueue =
      Queue<({String url, bool isLogos})>();
  static int _activeWarmUpWorkers = 0;
  static const int _maxConcurrentWarmUps = 4;
  static Timer? _warmUpStartTimer;

  /// Pre-carga una lista de URLs en el caché en background usando [logoCacheManager]
  /// con concurrencia limitada y retardo de cortesía para no competir con el arranque.
  static void warmUpCache(List<String> urls, {bool isLogos = true}) {
    if (kIsWeb || urls.isEmpty) return;

    // Filtrar URLs válidas y limitar a las prioritarias visibles en el viewport inicial
    final urlsToPreload = urls
        .where((url) => url.isNotEmpty && url.startsWith('http'))
        .take(28)
        .toList();

    var added = 0;
    for (final url in urlsToPreload) {
      if (_queuedOrWarmedUrls.add(url)) {
        _warmUpQueue.add((url: url, isLogos: isLogos));
        added++;
      }
    }

    if (added == 0) return;

    // Esperar a que termine la transición inicial y las lecturas de Firestore
    _warmUpStartTimer ??= Timer(const Duration(milliseconds: 900), () {
      _warmUpStartTimer = null;
      _pumpWarmUpQueue();
    });
  }

  static void _pumpWarmUpQueue() {
    while (_activeWarmUpWorkers < _maxConcurrentWarmUps &&
        _warmUpQueue.isNotEmpty) {
      final item = _warmUpQueue.removeFirst();
      _activeWarmUpWorkers++;
      final manager = item.isLogos ? logoCacheManager : customCacheManager;
      unawaited(
        manager.getSingleFile(item.url).then<void>((_) {}, onError: (_) {}).whenComplete(() {
          _activeWarmUpWorkers--;
          if (_warmUpQueue.isNotEmpty) {
            _pumpWarmUpQueue();
          }
        }),
      );
    }
  }
}

/// Cliente HTTP que inyecta un User-Agent personalizado en todas las requests.
/// Necesario para evitar que CDNs bloqueen las peticiones del cliente Dart por defecto.
class _UserAgentClient extends http.BaseClient {
  final http.Client _inner;
  final String _userAgent;

  _UserAgentClient(this._inner, this._userAgent);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!kIsWeb) {
      request.headers['user-agent'] = _userAgent;
      request.headers['accept'] = 'image/webp,image/apng,image/*,*/*;q=0.8';
      request.headers['accept-language'] = 'es-AR,es;q=0.9,en;q=0.8';
    }
    return _inner.send(request);
  }
}
