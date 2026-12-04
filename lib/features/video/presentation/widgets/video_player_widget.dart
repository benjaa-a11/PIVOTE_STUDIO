import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_colors.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/app_typography.dart';

import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_token_service.dart';
import 'package:pivote/features/video/presentation/widgets/custom_video_controls.dart';
import 'package:pivote/features/video/presentation/widgets/exo_player_widget.dart';
import 'package:pivote/features/video/presentation/widgets/stream_url_resolver.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ════════════════════════════════════════════════════════════════════════════
// Pivote VideoPlayerWidget — Native Media3 ExoPlayer Engine (Clean & Fast)
// ════════════════════════════════════════════════════════════════════════════

class VideoPlayerWidget extends StatefulWidget {
  final Channel channel;
  final Widget Function(
    BuildContext context,
    PivotePlayerController controller,
    bool isFullScreen,
    VoidCallback toggleFullScreen,
  )? controlsBuilder;

  const VideoPlayerWidget({
    super.key,
    required this.channel,
    this.controlsBuilder,
  });

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget>
    with WidgetsBindingObserver {
  late final PivotePlayerController _controller;

  /// Key constante para que el AndroidView nativo JAMÁS se desmonte ni recree
  /// al cambiar entre pantalla completa, retrato o modos de relación de aspecto.
  final GlobalKey _nativeViewKey = GlobalKey();

  // ── State ─────────────────────────────────────────────────────────────────
  StreamSource? _currentStream;
  bool _isFullScreen = false;
  int _serverIndex = 0;
  bool _disposed = false;
  bool _allServersFailed = false;
  bool _isFailoverInProgress = false;

  Timer? _nativeMountTimer;
  Timer? _serverTimeout;
  bool _mountNativeSurface = kIsWeb;
  int _lastObservedRetryCount = 0;
  bool _lastVideoVisible = false;
  String? _currentlyObservedSourcePage;
  bool _isReResolvingCurrentServer = false;

  /// Identificador incremental de cada carga: descarta resultados asíncronos
  /// obsoletos (cambio de canal/servidor mientras se generaba un token).
  int _playRequestId = 0;

  /// True mientras se resuelve la URL (token / página) antes de `prepare`.
  bool _isResolvingSource = false;

  /// Mensaje de error amigable si falla la generación de token antes de `prepare`.
  String? _resolutionErrorMessage;

  /// Última regeneración de token por índice de servidor (anti-bucle 403).
  final Map<int, DateTime> _tokenRefreshAt = {};
  static const Duration _tokenRefreshCooldown = Duration(seconds: 45);

  @override
  void initState() {
    super.initState();
    _disposed = false;
    _controller = PivotePlayerController();

    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onPlayerState);

    // Iniciar resolución de stream inmediatamente en paralelo
    _playCurrentServer();

    // En Android diferimos la inflación JNI del PlatformView unos milisegundos tras el
    // primer frame para que la animación de entrada de PlayerScreen corra a 120 fps sin tirones.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_disposed || !mounted) return;
        _nativeMountTimer = Timer(const Duration(milliseconds: 55), () {
          if (!_disposed && mounted && !_mountNativeSurface) {
            setState(() => _mountNativeSurface = true);
          }
        });
      });
    } else {
      _mountNativeSurface = true;
    }
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channel.id != widget.channel.id ||
        oldWidget.channel.name != widget.channel.name) {
      _serverIndex = 0;
      _allServersFailed = false;
      _isFailoverInProgress = false;
      _tokenRefreshAt.clear();
      _playCurrentServer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    // IMPORTANTE: Solo pausar en `paused` o `hidden` (cuando la app va a segundo plano real).
    // NUNCA pausar en `inactive`, porque Android dispara `inactive` durante el giro de
    // orientación (entrar/salir de pantalla completa) o al bajar la barra de estado.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller.pause();
    } else if (state == AppLifecycleState.resumed) {
      if (!_allServersFailed) {
        _controller.play();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_currentlyObservedSourcePage != null) {
      StreamUrlResolver.removeRenewalListener(
          _currentlyObservedSourcePage!, _onStreamAutoRenewed);
      _currentlyObservedSourcePage = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _nativeMountTimer?.cancel();
    _serverTimeout?.cancel();
    _controller.removeListener(_onPlayerState);
    _controller.dispose();
    super.dispose();
  }

  void _onStreamAutoRenewed(ResolveResult newResult) {
    if (_disposed || !mounted) return;
    debugPrint(
        '🔄 VideoPlayerWidget: Recibida renovación automática para stream en segundo plano.');
    // Si el reproductor está activo y reproduciendo sin problemas, ExoPlayer seguirá
    // con los segmentos actuales; actualizamos el caché interno para que cualquier
    // reconexión inmediata o seek use el token fresco.
  }

  void _onPlayerState() {
    if (_disposed || !mounted) return;

    final isVisible = _controller.firstFrameRendered ||
        _controller.isReady ||
        _controller.isPlaying;

    if (isVisible) {
      _allServersFailed = false;
      _isFailoverInProgress = false;
      _serverTimeout?.cancel();
    } else if (_controller.retryCount != _lastObservedRetryCount) {
      // Si el motor nativo está probando otro perfil de cabeceras o extractor,
      // extendemos la ventana del servidor (máximo 3 veces para que complete
      // presets HLS/proxy sin quedar colgado en servidores caídos).
      _lastObservedRetryCount = _controller.retryCount;
      if (_controller.retryCount <= 3) {
        _scheduleServerTimeout(const Duration(seconds: 9));
      }
    }

    if (_controller.hasError &&
        !_isFailoverInProgress &&
        !_isResolvingSource) {
      _handlePlaybackError();
      return;
    }

    // Evita reconstruir todo el reproductor en cada actualización de posición:
    // los controles escuchan al controlador por su cuenta.
    if (isVisible != _lastVideoVisible) {
      _lastVideoVisible = isVisible;
      setState(() {});
    }
  }

  void _handlePlaybackError() async {
    if (_isFailoverInProgress || _disposed || !mounted) return;
    _serverTimeout?.cancel();

    // Servidores tokenizados (mpd_suffix): ante token vencido o rechazo del
    // edge, regeneramos el token UNA vez (con cooldown) antes de conmutar.
    final current = _currentStream;
    if (current != null && current.isTokenized) {
      final errCode = _controller.errorCode ?? '';
      if (errCode.startsWith('DRM_') || errCode == 'CLEARKEY_ERROR') {
        debugPrint(
            '🔐 Error de claves ClearKey en servidor tokenizado ${_serverIndex + 1} '
            '($errCode): verifica que k1/k2 coincidan con el default_KID del MPD.');
      } else {
        final status = _controller.httpStatus;
        final isTokenError = _controller.tokenExpired ||
            status == 401 ||
            status == 403 ||
            status == 404 ||
            status == 410;
        final lastRefresh = _tokenRefreshAt[_serverIndex];
        final canRefresh = lastRefresh == null ||
            DateTime.now().difference(lastRefresh) > _tokenRefreshCooldown;
        if (isTokenError && canRefresh) {
          _tokenRefreshAt[_serverIndex] = DateTime.now();
          debugPrint(
              '🔑 Token rechazado (HTTP $status) en servidor ${_serverIndex + 1}: regenerando…');
          StreamTokenService.instance.invalidate(widget.channel, current);
          await _playCurrentServer(forceRefresh: true);
          return;
        }
      }
    }

    // Los manifiestos Twitch son firmados y pueden expirar: pedir uno nuevo al Worker.
    if (_currentStream != null &&
        _isTwitchChannelUrl(_currentStream!.url) &&
        (_controller.tokenExpired ||
            _controller.httpStatus == 401 ||
            _controller.httpStatus == 403 ||
            _controller.httpStatus == 404 ||
            _controller.httpStatus == 410)) {
      final lastRefresh = _tokenRefreshAt[_serverIndex];
      final canRefresh = lastRefresh == null ||
          DateTime.now().difference(lastRefresh) > _tokenRefreshCooldown;
      if (canRefresh) {
        _tokenRefreshAt[_serverIndex] = DateTime.now();
        await _playCurrentServer(forceRefresh: true);
        return;
      }
    }

    // Si el error es de token expirado o HTTP 401/403 y este servidor provino de una página
    // resoluble, intentamos re-resolverlo en caliente antes de cambiar de servidor.
    if ((_controller.tokenExpired ||
            _controller.httpStatus == 401 ||
            _controller.httpStatus == 403) &&
        _currentStream != null &&
        !_isReResolvingCurrentServer &&
        !_currentStream!.isTokenized &&
        !_currentStream!.hasDrm &&
        !_isTwitchChannelUrl(_currentStream!.url)) {
      final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
      if (cleanUrl.toLowerCase().contains('.php') ||
          !StreamSource.isDirectMediaUrl(cleanUrl)) {
        _isReResolvingCurrentServer = true;
        debugPrint(
            '🔄 Intentando re-resolución forzada de token para servidor actual: $cleanUrl');
        StreamUrlResolver.invalidate(cleanUrl);
        await _playCurrentServer(forceRefresh: true);
        _isReResolvingCurrentServer = false;
        return;
      }
    }

    _isFailoverInProgress = true;
    debugPrint(
        '⚠️ Error en servidor ${_serverIndex + 1}/${widget.channel.streamUrl.length}: ${_controller.errorMessage} (${_controller.errorCode})');
    _nextServer();
  }

  void _nextServer() {
    if (_disposed || !mounted) return;
    if (_serverIndex + 1 < widget.channel.streamUrl.length) {
      _serverIndex++;
      debugPrint(
          '➡️ Conmutando automáticamente al servidor ${_serverIndex + 1}/${widget.channel.streamUrl.length}...');
      _playCurrentServer();
    } else {
      debugPrint('❌ Se agotaron todos los servidores del canal.');
      setState(() {
        _isFailoverInProgress = false;
        _allServersFailed = true;
      });
    }
  }

  void _scheduleServerTimeout([Duration duration = const Duration(seconds: 12)]) {
    _serverTimeout?.cancel();
    _serverTimeout = Timer(duration, () {
      if (!_disposed &&
          mounted &&
          !_controller.isReady &&
          !_controller.firstFrameRendered &&
          !_controller.isPlaying) {
        debugPrint(
            '⏱️ Timeout en servidor ${_serverIndex + 1} — cambiando automáticamente al siguiente...');
        _nextServer();
      }
    });
  }

  /// Acepta URLs públicas de canales Twitch, no páginas de VOD.
  bool _isTwitchChannelUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        !{'twitch.tv', 'www.twitch.tv', 'm.twitch.tv'}
            .contains(uri.host.toLowerCase()) ||
        uri.pathSegments.length != 1) {
      return false;
    }
    return RegExp(r'^[a-zA-Z0-9_]{1,25}$').hasMatch(uri.pathSegments.single);
  }

  Future<void> _playCurrentServer({bool forceRefresh = false}) async {
    if (_disposed || widget.channel.streamUrl.isEmpty) return;

    if (_serverIndex >= widget.channel.streamUrl.length) {
      _serverIndex = 0;
    }

    _allServersFailed = false;
    _isFailoverInProgress = false;
    _resolutionErrorMessage = null;
    _lastObservedRetryCount = 0;
    _serverTimeout?.cancel();
    // Refresca de inmediato para quitar el overlay de error/loader obsoleto
    // cuando el usuario reintenta o se conmuta de servidor.
    if (mounted) setState(() {});
    final requestId = ++_playRequestId;
    bool isStale() => _disposed || requestId != _playRequestId;

    _currentStream = widget.channel.streamUrl[_serverIndex];
    final (cleanInitialUrl, pipeHeaders) =
        StreamSource.splitPipeHeaders(_currentStream!.url);

    String url = cleanInitialUrl;
    bool resolvedAsDirectHls = false;
    final Map<String, String> headers = {
      ...?StreamSource.resolveSmartHeaders(url, {
        if (_currentStream!.headers != null) ..._currentStream!.headers!,
        ...pipeHeaders,
      }),
    };

    if (_currentStream!.isTokenized) {
      // Limpiar listener de renovación de páginas web si veníamos de otro servidor.
      if (_currentlyObservedSourcePage != null) {
        StreamUrlResolver.removeRenewalListener(
            _currentlyObservedSourcePage!, _onStreamAutoRenewed);
        _currentlyObservedSourcePage = null;
      }

      // Servidor automatizado: arma la URL MPD con un token fresco.
      final stream = _currentStream!;
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        final tokenized = await StreamTokenService.instance.resolve(
          channel: widget.channel,
          stream: stream,
          forceRefresh: forceRefresh,
        );
        if (isStale()) return;
        url = tokenized.url;
        headers
          ..clear()
          ..addAll(tokenized.headers);
      } on StreamTokenException catch (e) {
        if (isStale()) return;
        debugPrint(
            '❌ No se pudo generar token para servidor ${_serverIndex + 1}: $e');
        _resolutionErrorMessage = e.userMessage;
        _isResolvingSource = false;
        _isFailoverInProgress = true;
        _nextServer();
        return;
      } finally {
        if (!isStale()) _isResolvingSource = false;
      }
    } else if (_isTwitchChannelUrl(cleanInitialUrl)) {
      // El Worker resuelve el token firmado y redirige al HLS maestro.
      // ExoPlayer sigue el 302 y mantiene la selección adaptativa de calidad.
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        url = Uri.https(
          'pivo-twitch.provip.workers.dev',
          '/',
          {'id': cleanInitialUrl},
        ).toString();
        headers.clear();
      } finally {
        if (!isStale()) _isResolvingSource = false;
      }
    } else if (!_currentStream!.hasDrm &&
        !url.toLowerCase().contains('.mpd') &&
        !_currentStream!.isHls &&
        !_currentStream!.isFlv &&
        !StreamSource.isDirectMediaUrl(url)) {
      // Si es una página PHP / Web sin extensión directa ni DRM, resolver a M3U8 primero
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        if (_currentlyObservedSourcePage != null &&
            _currentlyObservedSourcePage != cleanInitialUrl) {
          StreamUrlResolver.removeRenewalListener(
              _currentlyObservedSourcePage!, _onStreamAutoRenewed);
          _currentlyObservedSourcePage = null;
        }

        final resolved = await StreamUrlResolver.resolve(
          url,
          headers: headers,
          forceRefresh: forceRefresh,
        ).timeout(const Duration(seconds: 10));
        if (isStale()) return;
        if (resolved.url.isNotEmpty) {
          resolvedAsDirectHls = resolved.strategy == 'direct-body';
          // Suscribirse a la renovación silenciosa solo para páginas renovables
          if (resolved.isRefreshable &&
              _currentlyObservedSourcePage != cleanInitialUrl) {
            _currentlyObservedSourcePage = cleanInitialUrl;
            StreamUrlResolver.onStreamRenewed(
                cleanInitialUrl, _onStreamAutoRenewed);
          }

          final (cleanResolvedUrl, resolvedPipe) =
              StreamSource.splitPipeHeaders(resolved.url);
          url = cleanResolvedUrl;
          for (final entry in resolved.headers.entries) {
            headers.putIfAbsent(entry.key, () => entry.value);
          }
          for (final entry in resolvedPipe.entries) {
            headers[entry.key] = entry.value;
          }
          if (resolved.referer != null && !headers.containsKey('Referer')) {
            headers['Referer'] = resolved.referer!;
          }
          final updatedSmart = StreamSource.resolveSmartHeaders(url, headers);
          if (updatedSmart != null) {
            headers
              ..clear()
              ..addAll(updatedSmart);
          }
        }
      } catch (_) {
        if (isStale()) return;
      } finally {
        if (!isStale()) _isResolvingSource = false;
      }
    }

    if (url.trim().isEmpty) {
      debugPrint(
          '⚠️ Servidor ${_serverIndex + 1} sin URL utilizable — pasando al siguiente...');
      _isFailoverInProgress = true;
      _nextServer();
      return;
    }

    // Iniciamos el timeout del servidor DESPUÉS de resolver la URL para darle
    // tiempo real a ExoPlayer y a sus presets de cabeceras HLS/proxy.
    _scheduleServerTimeout(const Duration(seconds: 14));

    final clearkeys = _currentStream!.effectiveClearkeys;
    final drmLicenseUri =
        _currentStream!.effectiveDrmLicenseUri ?? _currentStream!.drmLicenseUri;
    final isWidevine =
        _currentStream!.drmLicenseUri?.contains('widevine') == true;
    final drmType = isWidevine
        ? 'WIDEVINE'
        : (_currentStream!.hasDrm ||
                (drmLicenseUri != null && drmLicenseUri.isNotEmpty)
            ? 'CLEARKEY'
            : null);

    // Determinar el tipo específico de este servidor (para que un servidor .m3u8,
    // API HLS sin extensión (/api/hls?...) o .flv se cargue con su motor nativo
    // óptimo incluso dentro de un canal con otro tipo por defecto).
    final String? effectiveType =
        (resolvedAsDirectHls ||
                StreamSource.isHlsUrl(url) ||
                _currentStream!.isHls)
            ? 'hls'
            : ((StreamSource.isFlvUrl(url) || _currentStream!.isFlv)
                ? 'flv'
                : (_currentStream!.isDash ? 'dash' : widget.channel.type));

    debugPrint(
        '▶️ Preparando servidor ${_serverIndex + 1}/${widget.channel.streamUrl.length} (type: $effectiveType, DRM: $drmType): $url');

    await _controller.prepare(
      url: url,
      type: effectiveType,
      channelName: widget.channel.name,
      icono: widget.channel.logoUrl.isNotEmpty
          ? widget.channel.logoUrl.first
          : null,
      headers: headers,
      clearkeys: clearkeys,
      k1: _currentStream!.k1,
      k2: _currentStream!.k2,
      drmType: drmType,
      drmLicenseUri: drmLicenseUri,
      widevineLicenseUrl: isWidevine ? _currentStream!.drmLicenseUri : null,
    );
  }

  // ── Fullscreen & Aspect Ratio ─────────────────────────────────────────────

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    if (landscape != _isFullScreen) {
      _isFullScreen = landscape;
    }
  }

  @override
  void didChangeMetrics() {
    if (_disposed || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted) return;
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      if (landscape != _isFullScreen) {
        setState(() => _isFullScreen = landscape);
      }
    });
  }

  void _toggleFullScreen() {
    final targetFullScreen = !_isFullScreen;
    setState(() {
      _isFullScreen = targetFullScreen;
    });

    if (targetFullScreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }
  }

  void _toggleMute() {
    _controller.toggleMute();
  }

  void _syncToLiveEdge() {
    if (_disposed) return;
    if (_controller.hasError ||
        (!_controller.isReady && !_controller.isBuffering)) {
      unawaited(_playCurrentServer(forceRefresh: true));
      return;
    }
    unawaited(_controller.seekToLiveEdge());
    if (!_controller.isPlaying) {
      unawaited(_controller.play());
    }
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isVideoVisible = !_isResolvingSource &&
        (_controller.firstFrameRendered ||
            _controller.isReady ||
            _controller.isPlaying);

    // IMPORTANTE: Mantener SIEMPRE la misma estructura de árbol de widgets tanto en
    // retrato como en pantalla completa para que Flutter jamás desmonte el PlatformView
    // nativo ni detenga la reproducción de video al rotar la pantalla.
    return PopScope(
      canPop: !_isFullScreen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isFullScreen) {
          _toggleFullScreen();
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.zero,
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Capa de Video Nativo ExoPlayer (GlobalKey fijo para preservar el surface)
              if (_mountNativeSurface)
                Positioned.fill(
                  child: PivotePlayerView(
                    key: _nativeViewKey,
                    controller: _controller,
                  ),
                ),

              // 2. Loader limpio inicial (SOLO mientras conecta por primera vez)
              if (!isVideoVisible && !_allServersFailed)
                Container(
                  color: Colors.black,
                  child: const Center(
                    child: PivoteLoader(size: 44, strokeWidth: 4),
                  ),
                ),

              // 3. Pantalla de Error si todos los servidores fallaron
              if (_allServersFailed) _buildErrorOverlay(),

              // 4. Controles personalizados de Video para ExoPlayer nativo
              if (!_allServersFailed)
                Positioned.fill(
                  child: widget.controlsBuilder != null
                      ? widget.controlsBuilder!(
                          context,
                          _controller,
                          _isFullScreen,
                          _toggleFullScreen,
                        )
                      : CustomVideoControls(
                          controller: _controller,
                          channelName: widget.channel.name,
                          onFullScreenToggle: _toggleFullScreen,
                          isFullScreen: _isFullScreen,
                          onMuteToggle: _toggleMute,
                          isMuted: _controller.isMuted,
                          onGoLive: _syncToLiveEdge,
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorOverlay() {
    return Container(
      color: const Color(0xF5050508),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.30),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.wifi_tethering_error_rounded,
                  color: AppColors.error,
                  size: 24,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Señal temporalmente no disponible',
                style: AppFont.primary(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.25,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 5),
              Text(
                (_controller.hasError ? _controller.userMessage : null) ??
                    _resolutionErrorMessage ??
                    _controller.userMessage ??
                    'No se pudo conectar con los servidores de este canal.',
                style: AppFont.primary(
                  color: AppColors.slate400,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w400,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  onTap: () {
                    _serverIndex = 0;
                    _allServersFailed = false;
                    _isFailoverInProgress = false;
                    _tokenRefreshAt.clear();
                    _playCurrentServer(forceRefresh: true);
                  },
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: Color(0xFF050507),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Reintentar conexión',
                          style: AppFont.primary(
                            color: const Color(0xFF050507),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
