import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_colors.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/app_typography.dart';

import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/stream_token_service.dart';
import 'package:pivote/features/video/data/services/youtube_live_resolver.dart';
import 'package:pivote/features/video/presentation/widgets/custom_video_controls.dart';
import 'package:pivote/features/video/presentation/widgets/exo_player_widget.dart';
import 'package:pivote/features/video/presentation/widgets/player_enums.dart';
import 'package:pivote/features/video/presentation/widgets/stream_url_resolver.dart';
import 'package:pivote/features/video/presentation/widgets/youtube_clean_player.dart';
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
  final GlobalKey _ytViewKey = GlobalKey();

  // ── State ─────────────────────────────────────────────────────────────────
  StreamSource? _currentStream;
  bool _isFullScreen = false;
  AspectRatioType _aspectRatio = AspectRatioType.ratio16_9;
  int _serverIndex = 0;
  bool _disposed = false;
  bool _allServersFailed = false;
  bool _isFailoverInProgress = false;

  // ── YouTube Live Dual-Engine State ────────────────────────────────────────
  YouTubeCleanController? _ytController;
  YouTubeLiveResult? _ytResult;
  bool _isYouTubeSource = false;
  bool _useYouTubeWebView = false;
  bool _isCheckingYouTube = false;
  int _ytHlsAttempts = 0;
  Timer? _ytPollTimer;

  Timer? _orientationTimer;
  Timer? _serverTimeout;
  int _lastObservedRetryCount = 0;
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

    _playCurrentServer();
    _startOrientationMonitor();
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channel.id != widget.channel.id ||
        oldWidget.channel.name != widget.channel.name) {
      _serverIndex = 0;
      _allServersFailed = false;
      _isFailoverInProgress = false;
      _ytHlsAttempts = 0;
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
      if (_useYouTubeWebView) {
        _ytController?.pause();
      } else {
        _controller.pause();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_allServersFailed) {
        if (_useYouTubeWebView) {
          _ytController?.play();
        } else if (!_isYouTubeStatusBlockingVideo) {
          _controller.play();
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ytPollTimer?.cancel();
    if (_currentlyObservedSourcePage != null) {
      StreamUrlResolver.removeRenewalListener(_currentlyObservedSourcePage!, _onStreamAutoRenewed);
      _currentlyObservedSourcePage = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _orientationTimer?.cancel();
    _serverTimeout?.cancel();
    _controller.removeListener(_onPlayerState);
    _controller.dispose();
    _ytController?.removeListener(_onYouTubeWebViewState);
    _ytController?.dispose();
    super.dispose();
  }

  bool get _isYouTubeStatusBlockingVideo =>
      _isYouTubeSource &&
      (_ytResult?.status == YouTubeLiveStatus.upcoming ||
          _ytResult?.status == YouTubeLiveStatus.offline ||
          _ytResult?.status == YouTubeLiveStatus.notFound);

  void _resetYouTubeState({bool releaseWebView = true}) {
    _ytPollTimer?.cancel();
    _ytPollTimer = null;
    _isYouTubeSource = false;
    _useYouTubeWebView = false;
    _isCheckingYouTube = false;
    _ytHlsAttempts = 0;
    _ytResult = null;
    if (releaseWebView) {
      _ytController?.release();
    }
  }

  YouTubeCleanController _ensureYouTubeController() {
    if (_ytController == null) {
      _ytController = YouTubeCleanController();
      _ytController!.addListener(_onYouTubeWebViewState);
    }
    return _ytController!;
  }

  void _onYouTubeWebViewState() {
    if (_disposed || !mounted || !_useYouTubeWebView) return;
    final yt = _ytController;
    if (yt == null) return;

    if (yt.isVideoRevealed || yt.isPlaying) {
      _allServersFailed = false;
      _isFailoverInProgress = false;
      _serverTimeout?.cancel();
    }

    if (yt.hasError && !_isFailoverInProgress && !_isResolvingSource) {
      _serverTimeout?.cancel();
      _resolutionErrorMessage = yt.errorMessage;
      // Si hay otro servidor de respaldo, conmutar automáticamente; si no, mostrar mensaje
      if (_serverIndex + 1 < widget.channel.streamUrl.length) {
        _isFailoverInProgress = true;
        _nextServer();
        return;
      } else {
        setState(() {
          _allServersFailed = true;
        });
        return;
      }
    }

    setState(() {});
  }

  void _onStreamAutoRenewed(ResolveResult newResult) {
    if (_disposed || !mounted) return;
    debugPrint('🔄 VideoPlayerWidget: Recibida renovación automática para stream en segundo plano.');
    // Si el reproductor está activo y reproduciendo sin problemas, ExoPlayer seguirá
    // con los segmentos actuales; actualizamos el caché interno para que cualquier
    // reconexión inmediata o seek use el token fresco.
  }

  void _onPlayerState() {
    if (_disposed || !mounted) return;

    if (_controller.firstFrameRendered ||
        _controller.isReady ||
        _controller.isPlaying) {
      _allServersFailed = false;
      _isFailoverInProgress = false;
      if (_isYouTubeSource && !_useYouTubeWebView) {
        _ytHlsAttempts = 0;
      }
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

    setState(() {});
  }

  void _handlePlaybackError() async {
    if (_isFailoverInProgress || _disposed || !mounted) return;
    _serverTimeout?.cancel();

    // Si estamos reproduciendo un directo de YouTube vía HLS en ExoPlayer y falló
    // (por ej. expiración del googlevideo.com HLS o bloqueo de token):
    // 1) re-resolver una vez con token fresco; 2) conmutar sin cortes al WebView limpio sin controles de YouTube.
    if (_isYouTubeSource && !_useYouTubeWebView && _currentStream != null) {
      final (cleanYtUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
      if (_ytHlsAttempts < 2) {
        debugPrint('🔄 YouTube HLS falló en ExoPlayer (intento $_ytHlsAttempts); re-resolviendo manifiesto fresco…');
        YouTubeLiveResolver.invalidate(cleanYtUrl);
        await _playCurrentServer(forceRefresh: true);
        return;
      }
      final fallbackVid = _ytResult?.videoId;
      if (fallbackVid != null && fallbackVid.isNotEmpty) {
        debugPrint('🎬 Activando fallback YouTube limpio sin controles para videoId=$fallbackVid');
        await _activateYouTubeWebView(
          fallbackVid,
          isLive: _ytResult?.status == YouTubeLiveStatus.live,
        );
        return;
      }
    }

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

    // Twitch usa URLs firmadas de corta duración. Ante un rechazo HTTP,
    // volver a consultar el Worker una sola vez; nunca scrapear la página Twitch.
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
        debugPrint('🔄 Twitch: renovando manifiesto firmado tras HTTP ' +
            _controller.httpStatus.toString() + '…');
        await _playCurrentServer(forceRefresh: true);
        return;
      }
    }

    // Mantener la re-resolución existente para páginas web/PHP de otros proveedores.
    if ((_controller.tokenExpired || _controller.httpStatus == 401 || _controller.httpStatus == 403) &&
        _currentStream != null &&
        !_isReResolvingCurrentServer &&
        !_currentStream!.isTokenized &&
        !_currentStream!.hasDrm &&
        !_isTwitchChannelUrl(_currentStream!.url)) {
      final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
      if (cleanUrl.toLowerCase().contains('.php') ||
          !StreamSource.isDirectMediaUrl(cleanUrl)) {
        _isReResolvingCurrentServer = true;
        debugPrint('🔄 Intentando re-resolución forzada de token para servidor actual: $cleanUrl');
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
      _ytHlsAttempts = 0;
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

  /// Acepta únicamente URLs públicas de canales Twitch, no páginas de VOD
  /// ni hosts arbitrarios. El Worker valida el canal y resuelve el HLS firmado.
  bool _isTwitchChannelUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        !{'twitch.tv', 'www.twitch.tv', 'm.twitch.tv'}.contains(uri.host.toLowerCase()) ||
        uri.pathSegments.length != 1) {
      return false;
    }
    final channel = uri.pathSegments.single;
    return channel.length <= 25 &&
        RegExp(r'^[a-zA-Z0-9_]+').firstMatch(channel)?.group(0) == channel;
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
    final requestId = ++_playRequestId;
    bool isStale() => _disposed || requestId != _playRequestId;

    _currentStream = widget.channel.streamUrl[_serverIndex];
    final (cleanInitialUrl, pipeHeaders) =
        StreamSource.splitPipeHeaders(_currentStream!.url);

    // Rama dedicada para enlaces/canales de YouTube (Live / Programado / Offline / VOD)
    if (_currentStream!.isYouTube ||
        (widget.channel.type?.toLowerCase() == 'youtube' &&
            YouTubeUrlParser.isYouTubeUrl(cleanInitialUrl))) {
      await _playYouTubeServer(
        cleanInitialUrl,
        requestId: requestId,
        forceRefresh: forceRefresh,
      );
      return;
    }

    // Si veníamos de un servidor YouTube, limpiar su estado y WebView antes de usar ExoPlayer
    if (_isYouTubeSource) {
      _resetYouTubeState();
    }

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
      // Twitch: el Worker obtiene un PlaybackAccessToken nuevo y redirige
      // al manifiesto HLS maestro. ExoPlayer sigue el 302 y mantiene ABR.
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        url = Uri.https(
          'pivo-twitch.provip.workers.dev',
          '/',
          {'id': cleanInitialUrl},
        ).toString();
        headers.clear();
        debugPrint('🎮 Twitch: solicitando manifiesto HLS actualizado para $cleanInitialUrl');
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
        if (_currentlyObservedSourcePage != null && _currentlyObservedSourcePage != cleanInitialUrl) {
          StreamUrlResolver.removeRenewalListener(_currentlyObservedSourcePage!, _onStreamAutoRenewed);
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
            StreamUrlResolver.onStreamRenewed(cleanInitialUrl, _onStreamAutoRenewed);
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

  List<ServerInfo> _buildServerInfoList() {
    final list = <ServerInfo>[];
    for (int i = 0; i < widget.channel.streamUrl.length; i++) {
      final s = widget.channel.streamUrl[i];
      final rawLabel = s.label?.trim() ?? '';
      final label = rawLabel.isNotEmpty ? rawLabel : 'Opción ${i + 1}';
      final ServerType type = s.isDash
          ? ServerType.dash
          : (s.isYouTube
              ? ServerType.youtube
              : (s.isHls
                  ? ServerType.hls
                  : (s.isFlv ? ServerType.flv : ServerType.unknown)));
      list.add(ServerInfo(index: i, label: label, type: type));
    }
    return list;
  }

  // ── YouTube Live Dual-Engine Pipeline ─────────────────────────────────────

  Future<void> _playYouTubeServer(
    String cleanUrl, {
    required int requestId,
    bool forceRefresh = false,
  }) async {
    bool isStale() => _disposed || requestId != _playRequestId;

    _ytPollTimer?.cancel();
    _isYouTubeSource = true;
    _useYouTubeWebView = false;
    _isResolvingSource = true;
    _isCheckingYouTube = true;
    if (mounted) setState(() {});

    // Detener audio previo de ExoPlayer para evitar solapamientos
    await _controller.stop();
    if (isStale()) return;

    final result = await YouTubeLiveResolver.resolve(
      cleanUrl,
      forceRefresh: forceRefresh,
    );
    if (isStale()) return;

    _isResolvingSource = false;
    _isCheckingYouTube = false;
    _ytResult = result;

    debugPrint(
      '📺 YouTubeLiveResolver → status=${result.status.name} '
      'videoId=${result.videoId} directHls=${result.hasDirectHls} '
      'scheduled=${result.scheduledStartTime}',
    );

    switch (result.status) {
      case YouTubeLiveStatus.live:
        // Motor primario: HLS nativo en Media3 ExoPlayer (0 controles de YT, 100% nativo)
        if (result.hasDirectHls && _ytHlsAttempts < 2) {
          _ytHlsAttempts++;
          _useYouTubeWebView = false;
          await _ytController?.release();
          if (isStale()) return;
          if (mounted) setState(() {});
          _scheduleServerTimeout(const Duration(seconds: 12));
          await _controller.prepare(
            url: result.hlsManifestUrl!,
            type: 'hls',
            channelName: widget.channel.name,
            icono: widget.channel.logoUrl.isNotEmpty
                ? widget.channel.logoUrl.first
                : null,
            headers: {
              'User-Agent':
                  result.hlsUserAgent ?? YouTubeLiveResolver.androidVrUa,
              'Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
            },
          );
          return;
        }
        // Motor secundario automático: WebView nativo limpio sin controles de YouTube
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: true);
          return;
        }
        break;

      case YouTubeLiveStatus.vod:
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: false);
          return;
        }
        break;

      case YouTubeLiveStatus.upcoming:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        _scheduleYouTubeAutoPoll(cleanUrl, result);
        return;

      case YouTubeLiveStatus.offline:
      case YouTubeLiveStatus.notFound:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        if (result.status == YouTubeLiveStatus.offline) {
          _scheduleYouTubeAutoPoll(cleanUrl, result);
        }
        return;

      case YouTubeLiveStatus.error:
        await _ytController?.release();
        if (isStale()) return;
        _resolutionErrorMessage = result.statusMessage;
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _isFailoverInProgress = true;
          _nextServer();
        } else if (mounted) {
          setState(() {
            _allServersFailed = true;
          });
        }
        return;
    }

    // Fallback de seguridad si faltó videoId
    _resolutionErrorMessage =
        result.statusMessage ?? 'No se pudo iniciar la transmisión de YouTube.';
    if (mounted) {
      setState(() => _allServersFailed = true);
    }
  }

  Future<void> _activateYouTubeWebView(
    String videoId, {
    required bool isLive,
  }) async {
    if (_disposed || !mounted) return;
    await _controller.stop();
    final yt = _ensureYouTubeController();
    _useYouTubeWebView = true;
    _allServersFailed = false;
    _isFailoverInProgress = false;
    if (mounted) setState(() {});

    _serverTimeout?.cancel();
    _serverTimeout = Timer(const Duration(seconds: 16), () {
      if (!_disposed &&
          mounted &&
          _useYouTubeWebView &&
          !yt.isVideoRevealed &&
          !yt.isPlaying) {
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _nextServer();
        } else {
          setState(() {
            _resolutionErrorMessage =
                'La transmisión de YouTube tardó demasiado en responder.';
            _allServersFailed = true;
          });
        }
      }
    });

    await yt.loadVideo(
      videoId,
      live: isLive,
      muted: _controller.isMuted,
    );
  }

  void _scheduleYouTubeAutoPoll(String cleanUrl, YouTubeLiveResult current) {
    _ytPollTimer?.cancel();

    Duration interval;
    if (current.status == YouTubeLiveStatus.upcoming) {
      final start = current.scheduledStartTime;
      final remaining = start?.difference(DateTime.now());
      if (remaining != null && remaining <= const Duration(minutes: 2)) {
        interval = const Duration(seconds: 12);
      } else {
        interval = const Duration(seconds: 30);
      }
    } else {
      interval = const Duration(seconds: 60);
    }

    _ytPollTimer = Timer(interval, () async {
      if (_disposed || !mounted || !_isYouTubeSource) return;
      final fresh = await YouTubeLiveResolver.resolve(
        cleanUrl,
        forceRefresh: true,
      );
      if (_disposed || !mounted || !_isYouTubeSource) return;

      if (fresh.status == YouTubeLiveStatus.live) {
        _ytHlsAttempts = 0;
        await _playCurrentServer(forceRefresh: true);
      } else if (fresh.status == YouTubeLiveStatus.upcoming ||
          fresh.status == YouTubeLiveStatus.offline) {
        setState(() => _ytResult = fresh);
        _scheduleYouTubeAutoPoll(cleanUrl, fresh);
      }
    });
  }

  Future<void> _manualRefreshYouTube() async {
    if (_disposed || !mounted || _currentStream == null) return;
    final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
    YouTubeLiveResolver.invalidate(cleanUrl);
    _ytHlsAttempts = 0;
    await _playCurrentServer(forceRefresh: true);
  }

  // ── Fullscreen & Aspect Ratio ─────────────────────────────────────────────

  void _startOrientationMonitor() {
    _orientationTimer?.cancel();
    _orientationTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (_disposed || !mounted) return;
      final landscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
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

  void _changeAspectRatio() {
    setState(() {
      _aspectRatio = _aspectRatio.next;
    });

    if (_aspectRatio == AspectRatioType.stretch) {
      _controller.setResizeMode('stretch');
    } else {
      _controller.setResizeMode('fit');
    }
  }

  void _toggleMute() {
    _controller.toggleMute();
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isYouTubeUpcoming = _isYouTubeSource &&
        !_isResolvingSource &&
        _ytResult?.status == YouTubeLiveStatus.upcoming;
    final bool isYouTubeOffline = _isYouTubeSource &&
        !_isResolvingSource &&
        (_ytResult?.status == YouTubeLiveStatus.offline ||
            _ytResult?.status == YouTubeLiveStatus.notFound);
    final bool hasAlternateServer = widget.channel.streamUrl.length > 1;

    final bool isVideoVisible = !_isResolvingSource &&
        (_useYouTubeWebView
            ? (_ytController?.isVideoRevealed ?? false)
            : (_controller.firstFrameRendered ||
                _controller.isReady ||
                _controller.isPlaying));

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
        borderRadius:
            _isFullScreen ? BorderRadius.zero : BorderRadius.circular(16),
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Capa de Video Nativo ExoPlayer (GlobalKey fijo para preservar el surface)
              Positioned.fill(
                child: PivotePlayerView(
                  key: _nativeViewKey,
                  controller: _controller,
                ),
              ),

              // 1b. Capa de Video Limpio YouTube (solo en fallback WebView / VOD; 0 controles YT)
              if (_useYouTubeWebView && _ytController != null)
                Positioned.fill(
                  child: YouTubeCleanPlayerView(
                    key: _ytViewKey,
                    controller: _ytController!,
                  ),
                ),

              // 2. Loader limpio inicial (SOLO mientras conecta por primera vez)
              if (!isVideoVisible &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline &&
                  !_useYouTubeWebView)
                Container(
                  color: Colors.black,
                  child: const Center(
                    child: PivoteLoader(size: 44, strokeWidth: 4),
                  ),
                ),

              // 2b. Overlay de Transmisión Programada de YouTube (con cuenta regresiva en vivo)
              if (isYouTubeUpcoming && _ytResult != null)
                Positioned.fill(
                  child: YouTubeUpcomingOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 2c. Overlay de Canal Fuera de Aire de YouTube
              if (isYouTubeOffline && _ytResult != null)
                Positioned.fill(
                  child: YouTubeOfflineOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 3. Pantalla de Error si todos los servidores fallaron
              if (_allServersFailed && !isYouTubeUpcoming && !isYouTubeOffline)
                _buildErrorOverlay(),

              // 4a. Controles propios de Pivote para modo YouTube WebView (0 controles de YT)
              if (_useYouTubeWebView &&
                  _ytController != null &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
                Positioned.fill(
                  child: YouTubeCleanOverlayControls(
                    controller: _ytController!,
                    channelName: widget.channel.name,
                    streamTitle: _ytResult?.title,
                    concurrentViewers: _ytResult?.concurrentViewers,
                    isLive: _ytResult?.status != YouTubeLiveStatus.vod,
                    isFullScreen: _isFullScreen,
                    onFullScreenToggle: _toggleFullScreen,
                  ),
                ),

              // 4b. Controles personalizados de Video para ExoPlayer nativo (incluye YouTube HLS)
              if (!_allServersFailed &&
                  !_useYouTubeWebView &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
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
                          aspectRatioLabel: _aspectRatio.label,
                          onAspectRatioChange: _changeAspectRatio,
                          onMuteToggle: _toggleMute,
                          isMuted: _controller.isMuted,
                          currentServer: _serverIndex + 1,
                          totalServers: widget.channel.streamUrl.length,
                          serverList: _buildServerInfoList(),
                          onServerSelect: (idx) {
                            if (idx == _serverIndex && !_allServersFailed) {
                              return;
                            }
                            _serverIndex = idx;
                            _allServersFailed = false;
                            _isFailoverInProgress = false;
                            _ytHlsAttempts = 0;
                            _playCurrentServer();
                          },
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
      color: AppColors.ink0.withValues(alpha: 0.94),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.32),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.wifi_tethering_error_rounded,
                  color: AppColors.error,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Señal temporalmente no disponible',
                style: AppFont.primary(
                  color: AppColors.darkText,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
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
                  color: AppColors.slate,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  onTap: () {
                    _serverIndex = 0;
                    _allServersFailed = false;
                    _isFailoverInProgress = false;
                    _ytHlsAttempts = 0;
                    _tokenRefreshAt.clear();
                    YouTubeLiveResolver.clearCache();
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
                          size: 17,
                          color: AppColors.ink0,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Reintentar conexión',
                          style: AppFont.primary(
                            color: AppColors.ink0,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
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
 + '{_controller.httpStatus}…');
        await _playCurrentServer(forceRefresh: true);
        return;
      }
    }

    // Si el error es de token expirado o HTTP 401/403 y este servidor provino de una página
    // resoluble, intentamos re-resolverlo en caliente antes de cambiar de servidor.
    if ((_controller.tokenExpired || _controller.httpStatus == 401 || _controller.httpStatus == 403) &&
        _currentStream != null &&
        !_isReResolvingCurrentServer &&
        !_currentStream!.isTokenized &&
        !_currentStream!.hasDrm) {
      final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
      if (cleanUrl.toLowerCase().contains('.php') ||
          !StreamSource.isDirectMediaUrl(cleanUrl)) {
        _isReResolvingCurrentServer = true;
        debugPrint('🔄 Intentando re-resolución forzada de token para servidor actual: $cleanUrl');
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
      _ytHlsAttempts = 0;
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
    final requestId = ++_playRequestId;
    bool isStale() => _disposed || requestId != _playRequestId;

    _currentStream = widget.channel.streamUrl[_serverIndex];
    final (cleanInitialUrl, pipeHeaders) =
        StreamSource.splitPipeHeaders(_currentStream!.url);

    // Rama dedicada para enlaces/canales de YouTube (Live / Programado / Offline / VOD)
    if (_currentStream!.isYouTube ||
        (widget.channel.type?.toLowerCase() == 'youtube' &&
            YouTubeUrlParser.isYouTubeUrl(cleanInitialUrl))) {
      await _playYouTubeServer(
        cleanInitialUrl,
        requestId: requestId,
        forceRefresh: forceRefresh,
      );
      return;
    }

    // Si veníamos de un servidor YouTube, limpiar su estado y WebView antes de usar ExoPlayer
    if (_isYouTubeSource) {
      _resetYouTubeState();
    }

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
      // Twitch: el Worker obtiene un PlaybackAccessToken nuevo y redirige
      // al manifiesto HLS maestro. ExoPlayer sigue el 302 y mantiene ABR.
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        url = Uri.https(
          'pivo-twitch.provip.workers.dev',
          '/',
          {'id': cleanInitialUrl},
        ).toString();
        headers.clear();
        debugPrint('🎮 Twitch: solicitando manifiesto HLS actualizado para $cleanInitialUrl');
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
        if (_currentlyObservedSourcePage != null && _currentlyObservedSourcePage != cleanInitialUrl) {
          StreamUrlResolver.removeRenewalListener(_currentlyObservedSourcePage!, _onStreamAutoRenewed);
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
            StreamUrlResolver.onStreamRenewed(cleanInitialUrl, _onStreamAutoRenewed);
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

  List<ServerInfo> _buildServerInfoList() {
    final list = <ServerInfo>[];
    for (int i = 0; i < widget.channel.streamUrl.length; i++) {
      final s = widget.channel.streamUrl[i];
      final rawLabel = s.label?.trim() ?? '';
      final label = rawLabel.isNotEmpty ? rawLabel : 'Opción ${i + 1}';
      final ServerType type = s.isDash
          ? ServerType.dash
          : (s.isYouTube
              ? ServerType.youtube
              : (s.isHls
                  ? ServerType.hls
                  : (s.isFlv ? ServerType.flv : ServerType.unknown)));
      list.add(ServerInfo(index: i, label: label, type: type));
    }
    return list;
  }

  // ── YouTube Live Dual-Engine Pipeline ─────────────────────────────────────

  Future<void> _playYouTubeServer(
    String cleanUrl, {
    required int requestId,
    bool forceRefresh = false,
  }) async {
    bool isStale() => _disposed || requestId != _playRequestId;

    _ytPollTimer?.cancel();
    _isYouTubeSource = true;
    _useYouTubeWebView = false;
    _isResolvingSource = true;
    _isCheckingYouTube = true;
    if (mounted) setState(() {});

    // Detener audio previo de ExoPlayer para evitar solapamientos
    await _controller.stop();
    if (isStale()) return;

    final result = await YouTubeLiveResolver.resolve(
      cleanUrl,
      forceRefresh: forceRefresh,
    );
    if (isStale()) return;

    _isResolvingSource = false;
    _isCheckingYouTube = false;
    _ytResult = result;

    debugPrint(
      '📺 YouTubeLiveResolver → status=${result.status.name} '
      'videoId=${result.videoId} directHls=${result.hasDirectHls} '
      'scheduled=${result.scheduledStartTime}',
    );

    switch (result.status) {
      case YouTubeLiveStatus.live:
        // Motor primario: HLS nativo en Media3 ExoPlayer (0 controles de YT, 100% nativo)
        if (result.hasDirectHls && _ytHlsAttempts < 2) {
          _ytHlsAttempts++;
          _useYouTubeWebView = false;
          await _ytController?.release();
          if (isStale()) return;
          if (mounted) setState(() {});
          _scheduleServerTimeout(const Duration(seconds: 12));
          await _controller.prepare(
            url: result.hlsManifestUrl!,
            type: 'hls',
            channelName: widget.channel.name,
            icono: widget.channel.logoUrl.isNotEmpty
                ? widget.channel.logoUrl.first
                : null,
            headers: {
              'User-Agent':
                  result.hlsUserAgent ?? YouTubeLiveResolver.androidVrUa,
              'Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
            },
          );
          return;
        }
        // Motor secundario automático: WebView nativo limpio sin controles de YouTube
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: true);
          return;
        }
        break;

      case YouTubeLiveStatus.vod:
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: false);
          return;
        }
        break;

      case YouTubeLiveStatus.upcoming:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        _scheduleYouTubeAutoPoll(cleanUrl, result);
        return;

      case YouTubeLiveStatus.offline:
      case YouTubeLiveStatus.notFound:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        if (result.status == YouTubeLiveStatus.offline) {
          _scheduleYouTubeAutoPoll(cleanUrl, result);
        }
        return;

      case YouTubeLiveStatus.error:
        await _ytController?.release();
        if (isStale()) return;
        _resolutionErrorMessage = result.statusMessage;
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _isFailoverInProgress = true;
          _nextServer();
        } else if (mounted) {
          setState(() {
            _allServersFailed = true;
          });
        }
        return;
    }

    // Fallback de seguridad si faltó videoId
    _resolutionErrorMessage =
        result.statusMessage ?? 'No se pudo iniciar la transmisión de YouTube.';
    if (mounted) {
      setState(() => _allServersFailed = true);
    }
  }

  Future<void> _activateYouTubeWebView(
    String videoId, {
    required bool isLive,
  }) async {
    if (_disposed || !mounted) return;
    await _controller.stop();
    final yt = _ensureYouTubeController();
    _useYouTubeWebView = true;
    _allServersFailed = false;
    _isFailoverInProgress = false;
    if (mounted) setState(() {});

    _serverTimeout?.cancel();
    _serverTimeout = Timer(const Duration(seconds: 16), () {
      if (!_disposed &&
          mounted &&
          _useYouTubeWebView &&
          !yt.isVideoRevealed &&
          !yt.isPlaying) {
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _nextServer();
        } else {
          setState(() {
            _resolutionErrorMessage =
                'La transmisión de YouTube tardó demasiado en responder.';
            _allServersFailed = true;
          });
        }
      }
    });

    await yt.loadVideo(
      videoId,
      live: isLive,
      muted: _controller.isMuted,
    );
  }

  void _scheduleYouTubeAutoPoll(String cleanUrl, YouTubeLiveResult current) {
    _ytPollTimer?.cancel();

    Duration interval;
    if (current.status == YouTubeLiveStatus.upcoming) {
      final start = current.scheduledStartTime;
      final remaining = start?.difference(DateTime.now());
      if (remaining != null && remaining <= const Duration(minutes: 2)) {
        interval = const Duration(seconds: 12);
      } else {
        interval = const Duration(seconds: 30);
      }
    } else {
      interval = const Duration(seconds: 60);
    }

    _ytPollTimer = Timer(interval, () async {
      if (_disposed || !mounted || !_isYouTubeSource) return;
      final fresh = await YouTubeLiveResolver.resolve(
        cleanUrl,
        forceRefresh: true,
      );
      if (_disposed || !mounted || !_isYouTubeSource) return;

      if (fresh.status == YouTubeLiveStatus.live) {
        _ytHlsAttempts = 0;
        await _playCurrentServer(forceRefresh: true);
      } else if (fresh.status == YouTubeLiveStatus.upcoming ||
          fresh.status == YouTubeLiveStatus.offline) {
        setState(() => _ytResult = fresh);
        _scheduleYouTubeAutoPoll(cleanUrl, fresh);
      }
    });
  }

  Future<void> _manualRefreshYouTube() async {
    if (_disposed || !mounted || _currentStream == null) return;
    final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
    YouTubeLiveResolver.invalidate(cleanUrl);
    _ytHlsAttempts = 0;
    await _playCurrentServer(forceRefresh: true);
  }

  // ── Fullscreen & Aspect Ratio ─────────────────────────────────────────────

  void _startOrientationMonitor() {
    _orientationTimer?.cancel();
    _orientationTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (_disposed || !mounted) return;
      final landscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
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

  void _changeAspectRatio() {
    setState(() {
      _aspectRatio = _aspectRatio.next;
    });

    if (_aspectRatio == AspectRatioType.stretch) {
      _controller.setResizeMode('stretch');
    } else {
      _controller.setResizeMode('fit');
    }
  }

  void _toggleMute() {
    _controller.toggleMute();
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isYouTubeUpcoming = _isYouTubeSource &&
        !_isResolvingSource &&
        _ytResult?.status == YouTubeLiveStatus.upcoming;
    final bool isYouTubeOffline = _isYouTubeSource &&
        !_isResolvingSource &&
        (_ytResult?.status == YouTubeLiveStatus.offline ||
            _ytResult?.status == YouTubeLiveStatus.notFound);
    final bool hasAlternateServer = widget.channel.streamUrl.length > 1;

    final bool isVideoVisible = !_isResolvingSource &&
        (_useYouTubeWebView
            ? (_ytController?.isVideoRevealed ?? false)
            : (_controller.firstFrameRendered ||
                _controller.isReady ||
                _controller.isPlaying));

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
        borderRadius:
            _isFullScreen ? BorderRadius.zero : BorderRadius.circular(16),
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Capa de Video Nativo ExoPlayer (GlobalKey fijo para preservar el surface)
              Positioned.fill(
                child: PivotePlayerView(
                  key: _nativeViewKey,
                  controller: _controller,
                ),
              ),

              // 1b. Capa de Video Limpio YouTube (solo en fallback WebView / VOD; 0 controles YT)
              if (_useYouTubeWebView && _ytController != null)
                Positioned.fill(
                  child: YouTubeCleanPlayerView(
                    key: _ytViewKey,
                    controller: _ytController!,
                  ),
                ),

              // 2. Loader limpio inicial (SOLO mientras conecta por primera vez)
              if (!isVideoVisible &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline &&
                  !_useYouTubeWebView)
                Container(
                  color: Colors.black,
                  child: const Center(
                    child: PivoteLoader(size: 44, strokeWidth: 4),
                  ),
                ),

              // 2b. Overlay de Transmisión Programada de YouTube (con cuenta regresiva en vivo)
              if (isYouTubeUpcoming && _ytResult != null)
                Positioned.fill(
                  child: YouTubeUpcomingOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 2c. Overlay de Canal Fuera de Aire de YouTube
              if (isYouTubeOffline && _ytResult != null)
                Positioned.fill(
                  child: YouTubeOfflineOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 3. Pantalla de Error si todos los servidores fallaron
              if (_allServersFailed && !isYouTubeUpcoming && !isYouTubeOffline)
                _buildErrorOverlay(),

              // 4a. Controles propios de Pivote para modo YouTube WebView (0 controles de YT)
              if (_useYouTubeWebView &&
                  _ytController != null &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
                Positioned.fill(
                  child: YouTubeCleanOverlayControls(
                    controller: _ytController!,
                    channelName: widget.channel.name,
                    streamTitle: _ytResult?.title,
                    concurrentViewers: _ytResult?.concurrentViewers,
                    isLive: _ytResult?.status != YouTubeLiveStatus.vod,
                    isFullScreen: _isFullScreen,
                    onFullScreenToggle: _toggleFullScreen,
                  ),
                ),

              // 4b. Controles personalizados de Video para ExoPlayer nativo (incluye YouTube HLS)
              if (!_allServersFailed &&
                  !_useYouTubeWebView &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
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
                          aspectRatioLabel: _aspectRatio.label,
                          onAspectRatioChange: _changeAspectRatio,
                          onMuteToggle: _toggleMute,
                          isMuted: _controller.isMuted,
                          currentServer: _serverIndex + 1,
                          totalServers: widget.channel.streamUrl.length,
                          serverList: _buildServerInfoList(),
                          onServerSelect: (idx) {
                            if (idx == _serverIndex && !_allServersFailed) {
                              return;
                            }
                            _serverIndex = idx;
                            _allServersFailed = false;
                            _isFailoverInProgress = false;
                            _ytHlsAttempts = 0;
                            _playCurrentServer();
                          },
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
      color: AppColors.ink0.withValues(alpha: 0.94),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.32),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.wifi_tethering_error_rounded,
                  color: AppColors.error,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Señal temporalmente no disponible',
                style: AppFont.primary(
                  color: AppColors.darkText,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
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
                  color: AppColors.slate,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  onTap: () {
                    _serverIndex = 0;
                    _allServersFailed = false;
                    _isFailoverInProgress = false;
                    _ytHlsAttempts = 0;
                    _tokenRefreshAt.clear();
                    YouTubeLiveResolver.clearCache();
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
                          size: 17,
                          color: AppColors.ink0,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Reintentar conexión',
                          style: AppFont.primary(
                            color: AppColors.ink0,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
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
).hasMatch(uri.pathSegments.single);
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
    final requestId = ++_playRequestId;
    bool isStale() => _disposed || requestId != _playRequestId;

    _currentStream = widget.channel.streamUrl[_serverIndex];
    final (cleanInitialUrl, pipeHeaders) =
        StreamSource.splitPipeHeaders(_currentStream!.url);

    // Rama dedicada para enlaces/canales de YouTube (Live / Programado / Offline / VOD)
    if (_currentStream!.isYouTube ||
        (widget.channel.type?.toLowerCase() == 'youtube' &&
            YouTubeUrlParser.isYouTubeUrl(cleanInitialUrl))) {
      await _playYouTubeServer(
        cleanInitialUrl,
        requestId: requestId,
        forceRefresh: forceRefresh,
      );
      return;
    }

    // Si veníamos de un servidor YouTube, limpiar su estado y WebView antes de usar ExoPlayer
    if (_isYouTubeSource) {
      _resetYouTubeState();
    }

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
      // Twitch: el Worker obtiene un PlaybackAccessToken nuevo y redirige
      // al manifiesto HLS maestro. ExoPlayer sigue el 302 y mantiene ABR.
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        url = Uri.https(
          'pivo-twitch.provip.workers.dev',
          '/',
          {'id': cleanInitialUrl},
        ).toString();
        headers.clear();
        debugPrint('🎮 Twitch: solicitando manifiesto HLS actualizado para $cleanInitialUrl');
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
        if (_currentlyObservedSourcePage != null && _currentlyObservedSourcePage != cleanInitialUrl) {
          StreamUrlResolver.removeRenewalListener(_currentlyObservedSourcePage!, _onStreamAutoRenewed);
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
            StreamUrlResolver.onStreamRenewed(cleanInitialUrl, _onStreamAutoRenewed);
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

  List<ServerInfo> _buildServerInfoList() {
    final list = <ServerInfo>[];
    for (int i = 0; i < widget.channel.streamUrl.length; i++) {
      final s = widget.channel.streamUrl[i];
      final rawLabel = s.label?.trim() ?? '';
      final label = rawLabel.isNotEmpty ? rawLabel : 'Opción ${i + 1}';
      final ServerType type = s.isDash
          ? ServerType.dash
          : (s.isYouTube
              ? ServerType.youtube
              : (s.isHls
                  ? ServerType.hls
                  : (s.isFlv ? ServerType.flv : ServerType.unknown)));
      list.add(ServerInfo(index: i, label: label, type: type));
    }
    return list;
  }

  // ── YouTube Live Dual-Engine Pipeline ─────────────────────────────────────

  Future<void> _playYouTubeServer(
    String cleanUrl, {
    required int requestId,
    bool forceRefresh = false,
  }) async {
    bool isStale() => _disposed || requestId != _playRequestId;

    _ytPollTimer?.cancel();
    _isYouTubeSource = true;
    _useYouTubeWebView = false;
    _isResolvingSource = true;
    _isCheckingYouTube = true;
    if (mounted) setState(() {});

    // Detener audio previo de ExoPlayer para evitar solapamientos
    await _controller.stop();
    if (isStale()) return;

    final result = await YouTubeLiveResolver.resolve(
      cleanUrl,
      forceRefresh: forceRefresh,
    );
    if (isStale()) return;

    _isResolvingSource = false;
    _isCheckingYouTube = false;
    _ytResult = result;

    debugPrint(
      '📺 YouTubeLiveResolver → status=${result.status.name} '
      'videoId=${result.videoId} directHls=${result.hasDirectHls} '
      'scheduled=${result.scheduledStartTime}',
    );

    switch (result.status) {
      case YouTubeLiveStatus.live:
        // Motor primario: HLS nativo en Media3 ExoPlayer (0 controles de YT, 100% nativo)
        if (result.hasDirectHls && _ytHlsAttempts < 2) {
          _ytHlsAttempts++;
          _useYouTubeWebView = false;
          await _ytController?.release();
          if (isStale()) return;
          if (mounted) setState(() {});
          _scheduleServerTimeout(const Duration(seconds: 12));
          await _controller.prepare(
            url: result.hlsManifestUrl!,
            type: 'hls',
            channelName: widget.channel.name,
            icono: widget.channel.logoUrl.isNotEmpty
                ? widget.channel.logoUrl.first
                : null,
            headers: {
              'User-Agent':
                  result.hlsUserAgent ?? YouTubeLiveResolver.androidVrUa,
              'Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
            },
          );
          return;
        }
        // Motor secundario automático: WebView nativo limpio sin controles de YouTube
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: true);
          return;
        }
        break;

      case YouTubeLiveStatus.vod:
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: false);
          return;
        }
        break;

      case YouTubeLiveStatus.upcoming:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        _scheduleYouTubeAutoPoll(cleanUrl, result);
        return;

      case YouTubeLiveStatus.offline:
      case YouTubeLiveStatus.notFound:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        if (result.status == YouTubeLiveStatus.offline) {
          _scheduleYouTubeAutoPoll(cleanUrl, result);
        }
        return;

      case YouTubeLiveStatus.error:
        await _ytController?.release();
        if (isStale()) return;
        _resolutionErrorMessage = result.statusMessage;
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _isFailoverInProgress = true;
          _nextServer();
        } else if (mounted) {
          setState(() {
            _allServersFailed = true;
          });
        }
        return;
    }

    // Fallback de seguridad si faltó videoId
    _resolutionErrorMessage =
        result.statusMessage ?? 'No se pudo iniciar la transmisión de YouTube.';
    if (mounted) {
      setState(() => _allServersFailed = true);
    }
  }

  Future<void> _activateYouTubeWebView(
    String videoId, {
    required bool isLive,
  }) async {
    if (_disposed || !mounted) return;
    await _controller.stop();
    final yt = _ensureYouTubeController();
    _useYouTubeWebView = true;
    _allServersFailed = false;
    _isFailoverInProgress = false;
    if (mounted) setState(() {});

    _serverTimeout?.cancel();
    _serverTimeout = Timer(const Duration(seconds: 16), () {
      if (!_disposed &&
          mounted &&
          _useYouTubeWebView &&
          !yt.isVideoRevealed &&
          !yt.isPlaying) {
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _nextServer();
        } else {
          setState(() {
            _resolutionErrorMessage =
                'La transmisión de YouTube tardó demasiado en responder.';
            _allServersFailed = true;
          });
        }
      }
    });

    await yt.loadVideo(
      videoId,
      live: isLive,
      muted: _controller.isMuted,
    );
  }

  void _scheduleYouTubeAutoPoll(String cleanUrl, YouTubeLiveResult current) {
    _ytPollTimer?.cancel();

    Duration interval;
    if (current.status == YouTubeLiveStatus.upcoming) {
      final start = current.scheduledStartTime;
      final remaining = start?.difference(DateTime.now());
      if (remaining != null && remaining <= const Duration(minutes: 2)) {
        interval = const Duration(seconds: 12);
      } else {
        interval = const Duration(seconds: 30);
      }
    } else {
      interval = const Duration(seconds: 60);
    }

    _ytPollTimer = Timer(interval, () async {
      if (_disposed || !mounted || !_isYouTubeSource) return;
      final fresh = await YouTubeLiveResolver.resolve(
        cleanUrl,
        forceRefresh: true,
      );
      if (_disposed || !mounted || !_isYouTubeSource) return;

      if (fresh.status == YouTubeLiveStatus.live) {
        _ytHlsAttempts = 0;
        await _playCurrentServer(forceRefresh: true);
      } else if (fresh.status == YouTubeLiveStatus.upcoming ||
          fresh.status == YouTubeLiveStatus.offline) {
        setState(() => _ytResult = fresh);
        _scheduleYouTubeAutoPoll(cleanUrl, fresh);
      }
    });
  }

  Future<void> _manualRefreshYouTube() async {
    if (_disposed || !mounted || _currentStream == null) return;
    final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
    YouTubeLiveResolver.invalidate(cleanUrl);
    _ytHlsAttempts = 0;
    await _playCurrentServer(forceRefresh: true);
  }

  // ── Fullscreen & Aspect Ratio ─────────────────────────────────────────────

  void _startOrientationMonitor() {
    _orientationTimer?.cancel();
    _orientationTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (_disposed || !mounted) return;
      final landscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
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

  void _changeAspectRatio() {
    setState(() {
      _aspectRatio = _aspectRatio.next;
    });

    if (_aspectRatio == AspectRatioType.stretch) {
      _controller.setResizeMode('stretch');
    } else {
      _controller.setResizeMode('fit');
    }
  }

  void _toggleMute() {
    _controller.toggleMute();
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isYouTubeUpcoming = _isYouTubeSource &&
        !_isResolvingSource &&
        _ytResult?.status == YouTubeLiveStatus.upcoming;
    final bool isYouTubeOffline = _isYouTubeSource &&
        !_isResolvingSource &&
        (_ytResult?.status == YouTubeLiveStatus.offline ||
            _ytResult?.status == YouTubeLiveStatus.notFound);
    final bool hasAlternateServer = widget.channel.streamUrl.length > 1;

    final bool isVideoVisible = !_isResolvingSource &&
        (_useYouTubeWebView
            ? (_ytController?.isVideoRevealed ?? false)
            : (_controller.firstFrameRendered ||
                _controller.isReady ||
                _controller.isPlaying));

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
        borderRadius:
            _isFullScreen ? BorderRadius.zero : BorderRadius.circular(16),
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Capa de Video Nativo ExoPlayer (GlobalKey fijo para preservar el surface)
              Positioned.fill(
                child: PivotePlayerView(
                  key: _nativeViewKey,
                  controller: _controller,
                ),
              ),

              // 1b. Capa de Video Limpio YouTube (solo en fallback WebView / VOD; 0 controles YT)
              if (_useYouTubeWebView && _ytController != null)
                Positioned.fill(
                  child: YouTubeCleanPlayerView(
                    key: _ytViewKey,
                    controller: _ytController!,
                  ),
                ),

              // 2. Loader limpio inicial (SOLO mientras conecta por primera vez)
              if (!isVideoVisible &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline &&
                  !_useYouTubeWebView)
                Container(
                  color: Colors.black,
                  child: const Center(
                    child: PivoteLoader(size: 44, strokeWidth: 4),
                  ),
                ),

              // 2b. Overlay de Transmisión Programada de YouTube (con cuenta regresiva en vivo)
              if (isYouTubeUpcoming && _ytResult != null)
                Positioned.fill(
                  child: YouTubeUpcomingOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 2c. Overlay de Canal Fuera de Aire de YouTube
              if (isYouTubeOffline && _ytResult != null)
                Positioned.fill(
                  child: YouTubeOfflineOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 3. Pantalla de Error si todos los servidores fallaron
              if (_allServersFailed && !isYouTubeUpcoming && !isYouTubeOffline)
                _buildErrorOverlay(),

              // 4a. Controles propios de Pivote para modo YouTube WebView (0 controles de YT)
              if (_useYouTubeWebView &&
                  _ytController != null &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
                Positioned.fill(
                  child: YouTubeCleanOverlayControls(
                    controller: _ytController!,
                    channelName: widget.channel.name,
                    streamTitle: _ytResult?.title,
                    concurrentViewers: _ytResult?.concurrentViewers,
                    isLive: _ytResult?.status != YouTubeLiveStatus.vod,
                    isFullScreen: _isFullScreen,
                    onFullScreenToggle: _toggleFullScreen,
                  ),
                ),

              // 4b. Controles personalizados de Video para ExoPlayer nativo (incluye YouTube HLS)
              if (!_allServersFailed &&
                  !_useYouTubeWebView &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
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
                          aspectRatioLabel: _aspectRatio.label,
                          onAspectRatioChange: _changeAspectRatio,
                          onMuteToggle: _toggleMute,
                          isMuted: _controller.isMuted,
                          currentServer: _serverIndex + 1,
                          totalServers: widget.channel.streamUrl.length,
                          serverList: _buildServerInfoList(),
                          onServerSelect: (idx) {
                            if (idx == _serverIndex && !_allServersFailed) {
                              return;
                            }
                            _serverIndex = idx;
                            _allServersFailed = false;
                            _isFailoverInProgress = false;
                            _ytHlsAttempts = 0;
                            _playCurrentServer();
                          },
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
      color: AppColors.ink0.withValues(alpha: 0.94),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.32),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.wifi_tethering_error_rounded,
                  color: AppColors.error,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Señal temporalmente no disponible',
                style: AppFont.primary(
                  color: AppColors.darkText,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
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
                  color: AppColors.slate,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  onTap: () {
                    _serverIndex = 0;
                    _allServersFailed = false;
                    _isFailoverInProgress = false;
                    _ytHlsAttempts = 0;
                    _tokenRefreshAt.clear();
                    YouTubeLiveResolver.clearCache();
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
                          size: 17,
                          color: AppColors.ink0,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Reintentar conexión',
                          style: AppFont.primary(
                            color: AppColors.ink0,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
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
 + '{_controller.httpStatus}…');
        await _playCurrentServer(forceRefresh: true);
        return;
      }
    }

    // Si el error es de token expirado o HTTP 401/403 y este servidor provino de una página
    // resoluble, intentamos re-resolverlo en caliente antes de cambiar de servidor.
    if ((_controller.tokenExpired || _controller.httpStatus == 401 || _controller.httpStatus == 403) &&
        _currentStream != null &&
        !_isReResolvingCurrentServer &&
        !_currentStream!.isTokenized &&
        !_currentStream!.hasDrm) {
      final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
      if (cleanUrl.toLowerCase().contains('.php') ||
          !StreamSource.isDirectMediaUrl(cleanUrl)) {
        _isReResolvingCurrentServer = true;
        debugPrint('🔄 Intentando re-resolución forzada de token para servidor actual: $cleanUrl');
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
      _ytHlsAttempts = 0;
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
    final requestId = ++_playRequestId;
    bool isStale() => _disposed || requestId != _playRequestId;

    _currentStream = widget.channel.streamUrl[_serverIndex];
    final (cleanInitialUrl, pipeHeaders) =
        StreamSource.splitPipeHeaders(_currentStream!.url);

    // Rama dedicada para enlaces/canales de YouTube (Live / Programado / Offline / VOD)
    if (_currentStream!.isYouTube ||
        (widget.channel.type?.toLowerCase() == 'youtube' &&
            YouTubeUrlParser.isYouTubeUrl(cleanInitialUrl))) {
      await _playYouTubeServer(
        cleanInitialUrl,
        requestId: requestId,
        forceRefresh: forceRefresh,
      );
      return;
    }

    // Si veníamos de un servidor YouTube, limpiar su estado y WebView antes de usar ExoPlayer
    if (_isYouTubeSource) {
      _resetYouTubeState();
    }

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
      // Twitch: el Worker obtiene un PlaybackAccessToken nuevo y redirige
      // al manifiesto HLS maestro. ExoPlayer sigue el 302 y mantiene ABR.
      _isResolvingSource = true;
      if (mounted) setState(() {});
      try {
        url = Uri.https(
          'pivo-twitch.provip.workers.dev',
          '/',
          {'id': cleanInitialUrl},
        ).toString();
        headers.clear();
        debugPrint('🎮 Twitch: solicitando manifiesto HLS actualizado para $cleanInitialUrl');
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
        if (_currentlyObservedSourcePage != null && _currentlyObservedSourcePage != cleanInitialUrl) {
          StreamUrlResolver.removeRenewalListener(_currentlyObservedSourcePage!, _onStreamAutoRenewed);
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
            StreamUrlResolver.onStreamRenewed(cleanInitialUrl, _onStreamAutoRenewed);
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

  List<ServerInfo> _buildServerInfoList() {
    final list = <ServerInfo>[];
    for (int i = 0; i < widget.channel.streamUrl.length; i++) {
      final s = widget.channel.streamUrl[i];
      final rawLabel = s.label?.trim() ?? '';
      final label = rawLabel.isNotEmpty ? rawLabel : 'Opción ${i + 1}';
      final ServerType type = s.isDash
          ? ServerType.dash
          : (s.isYouTube
              ? ServerType.youtube
              : (s.isHls
                  ? ServerType.hls
                  : (s.isFlv ? ServerType.flv : ServerType.unknown)));
      list.add(ServerInfo(index: i, label: label, type: type));
    }
    return list;
  }

  // ── YouTube Live Dual-Engine Pipeline ─────────────────────────────────────

  Future<void> _playYouTubeServer(
    String cleanUrl, {
    required int requestId,
    bool forceRefresh = false,
  }) async {
    bool isStale() => _disposed || requestId != _playRequestId;

    _ytPollTimer?.cancel();
    _isYouTubeSource = true;
    _useYouTubeWebView = false;
    _isResolvingSource = true;
    _isCheckingYouTube = true;
    if (mounted) setState(() {});

    // Detener audio previo de ExoPlayer para evitar solapamientos
    await _controller.stop();
    if (isStale()) return;

    final result = await YouTubeLiveResolver.resolve(
      cleanUrl,
      forceRefresh: forceRefresh,
    );
    if (isStale()) return;

    _isResolvingSource = false;
    _isCheckingYouTube = false;
    _ytResult = result;

    debugPrint(
      '📺 YouTubeLiveResolver → status=${result.status.name} '
      'videoId=${result.videoId} directHls=${result.hasDirectHls} '
      'scheduled=${result.scheduledStartTime}',
    );

    switch (result.status) {
      case YouTubeLiveStatus.live:
        // Motor primario: HLS nativo en Media3 ExoPlayer (0 controles de YT, 100% nativo)
        if (result.hasDirectHls && _ytHlsAttempts < 2) {
          _ytHlsAttempts++;
          _useYouTubeWebView = false;
          await _ytController?.release();
          if (isStale()) return;
          if (mounted) setState(() {});
          _scheduleServerTimeout(const Duration(seconds: 12));
          await _controller.prepare(
            url: result.hlsManifestUrl!,
            type: 'hls',
            channelName: widget.channel.name,
            icono: widget.channel.logoUrl.isNotEmpty
                ? widget.channel.logoUrl.first
                : null,
            headers: {
              'User-Agent':
                  result.hlsUserAgent ?? YouTubeLiveResolver.androidVrUa,
              'Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
            },
          );
          return;
        }
        // Motor secundario automático: WebView nativo limpio sin controles de YouTube
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: true);
          return;
        }
        break;

      case YouTubeLiveStatus.vod:
        if (result.videoId != null && result.videoId!.isNotEmpty) {
          await _activateYouTubeWebView(result.videoId!, isLive: false);
          return;
        }
        break;

      case YouTubeLiveStatus.upcoming:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        _scheduleYouTubeAutoPoll(cleanUrl, result);
        return;

      case YouTubeLiveStatus.offline:
      case YouTubeLiveStatus.notFound:
        await _ytController?.release();
        if (isStale()) return;
        if (mounted) setState(() {});
        if (result.status == YouTubeLiveStatus.offline) {
          _scheduleYouTubeAutoPoll(cleanUrl, result);
        }
        return;

      case YouTubeLiveStatus.error:
        await _ytController?.release();
        if (isStale()) return;
        _resolutionErrorMessage = result.statusMessage;
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _isFailoverInProgress = true;
          _nextServer();
        } else if (mounted) {
          setState(() {
            _allServersFailed = true;
          });
        }
        return;
    }

    // Fallback de seguridad si faltó videoId
    _resolutionErrorMessage =
        result.statusMessage ?? 'No se pudo iniciar la transmisión de YouTube.';
    if (mounted) {
      setState(() => _allServersFailed = true);
    }
  }

  Future<void> _activateYouTubeWebView(
    String videoId, {
    required bool isLive,
  }) async {
    if (_disposed || !mounted) return;
    await _controller.stop();
    final yt = _ensureYouTubeController();
    _useYouTubeWebView = true;
    _allServersFailed = false;
    _isFailoverInProgress = false;
    if (mounted) setState(() {});

    _serverTimeout?.cancel();
    _serverTimeout = Timer(const Duration(seconds: 16), () {
      if (!_disposed &&
          mounted &&
          _useYouTubeWebView &&
          !yt.isVideoRevealed &&
          !yt.isPlaying) {
        if (_serverIndex + 1 < widget.channel.streamUrl.length) {
          _nextServer();
        } else {
          setState(() {
            _resolutionErrorMessage =
                'La transmisión de YouTube tardó demasiado en responder.';
            _allServersFailed = true;
          });
        }
      }
    });

    await yt.loadVideo(
      videoId,
      live: isLive,
      muted: _controller.isMuted,
    );
  }

  void _scheduleYouTubeAutoPoll(String cleanUrl, YouTubeLiveResult current) {
    _ytPollTimer?.cancel();

    Duration interval;
    if (current.status == YouTubeLiveStatus.upcoming) {
      final start = current.scheduledStartTime;
      final remaining = start?.difference(DateTime.now());
      if (remaining != null && remaining <= const Duration(minutes: 2)) {
        interval = const Duration(seconds: 12);
      } else {
        interval = const Duration(seconds: 30);
      }
    } else {
      interval = const Duration(seconds: 60);
    }

    _ytPollTimer = Timer(interval, () async {
      if (_disposed || !mounted || !_isYouTubeSource) return;
      final fresh = await YouTubeLiveResolver.resolve(
        cleanUrl,
        forceRefresh: true,
      );
      if (_disposed || !mounted || !_isYouTubeSource) return;

      if (fresh.status == YouTubeLiveStatus.live) {
        _ytHlsAttempts = 0;
        await _playCurrentServer(forceRefresh: true);
      } else if (fresh.status == YouTubeLiveStatus.upcoming ||
          fresh.status == YouTubeLiveStatus.offline) {
        setState(() => _ytResult = fresh);
        _scheduleYouTubeAutoPoll(cleanUrl, fresh);
      }
    });
  }

  Future<void> _manualRefreshYouTube() async {
    if (_disposed || !mounted || _currentStream == null) return;
    final (cleanUrl, _) = StreamSource.splitPipeHeaders(_currentStream!.url);
    YouTubeLiveResolver.invalidate(cleanUrl);
    _ytHlsAttempts = 0;
    await _playCurrentServer(forceRefresh: true);
  }

  // ── Fullscreen & Aspect Ratio ─────────────────────────────────────────────

  void _startOrientationMonitor() {
    _orientationTimer?.cancel();
    _orientationTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (_disposed || !mounted) return;
      final landscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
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

  void _changeAspectRatio() {
    setState(() {
      _aspectRatio = _aspectRatio.next;
    });

    if (_aspectRatio == AspectRatioType.stretch) {
      _controller.setResizeMode('stretch');
    } else {
      _controller.setResizeMode('fit');
    }
  }

  void _toggleMute() {
    _controller.toggleMute();
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isYouTubeUpcoming = _isYouTubeSource &&
        !_isResolvingSource &&
        _ytResult?.status == YouTubeLiveStatus.upcoming;
    final bool isYouTubeOffline = _isYouTubeSource &&
        !_isResolvingSource &&
        (_ytResult?.status == YouTubeLiveStatus.offline ||
            _ytResult?.status == YouTubeLiveStatus.notFound);
    final bool hasAlternateServer = widget.channel.streamUrl.length > 1;

    final bool isVideoVisible = !_isResolvingSource &&
        (_useYouTubeWebView
            ? (_ytController?.isVideoRevealed ?? false)
            : (_controller.firstFrameRendered ||
                _controller.isReady ||
                _controller.isPlaying));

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
        borderRadius:
            _isFullScreen ? BorderRadius.zero : BorderRadius.circular(16),
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Capa de Video Nativo ExoPlayer (GlobalKey fijo para preservar el surface)
              Positioned.fill(
                child: PivotePlayerView(
                  key: _nativeViewKey,
                  controller: _controller,
                ),
              ),

              // 1b. Capa de Video Limpio YouTube (solo en fallback WebView / VOD; 0 controles YT)
              if (_useYouTubeWebView && _ytController != null)
                Positioned.fill(
                  child: YouTubeCleanPlayerView(
                    key: _ytViewKey,
                    controller: _ytController!,
                  ),
                ),

              // 2. Loader limpio inicial (SOLO mientras conecta por primera vez)
              if (!isVideoVisible &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline &&
                  !_useYouTubeWebView)
                Container(
                  color: Colors.black,
                  child: const Center(
                    child: PivoteLoader(size: 44, strokeWidth: 4),
                  ),
                ),

              // 2b. Overlay de Transmisión Programada de YouTube (con cuenta regresiva en vivo)
              if (isYouTubeUpcoming && _ytResult != null)
                Positioned.fill(
                  child: YouTubeUpcomingOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 2c. Overlay de Canal Fuera de Aire de YouTube
              if (isYouTubeOffline && _ytResult != null)
                Positioned.fill(
                  child: YouTubeOfflineOverlay(
                    result: _ytResult!,
                    fallbackChannelName: widget.channel.name,
                    isChecking: _isCheckingYouTube,
                    isFullScreen: _isFullScreen,
                    hasAlternateServer: hasAlternateServer,
                    onRefresh: _manualRefreshYouTube,
                    onNextServer: hasAlternateServer
                        ? () {
                            _serverIndex =
                                (_serverIndex + 1) % widget.channel.streamUrl.length;
                            _playCurrentServer();
                          }
                        : null,
                    onExitFullScreen: _isFullScreen ? _toggleFullScreen : null,
                  ),
                ),

              // 3. Pantalla de Error si todos los servidores fallaron
              if (_allServersFailed && !isYouTubeUpcoming && !isYouTubeOffline)
                _buildErrorOverlay(),

              // 4a. Controles propios de Pivote para modo YouTube WebView (0 controles de YT)
              if (_useYouTubeWebView &&
                  _ytController != null &&
                  !_allServersFailed &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
                Positioned.fill(
                  child: YouTubeCleanOverlayControls(
                    controller: _ytController!,
                    channelName: widget.channel.name,
                    streamTitle: _ytResult?.title,
                    concurrentViewers: _ytResult?.concurrentViewers,
                    isLive: _ytResult?.status != YouTubeLiveStatus.vod,
                    isFullScreen: _isFullScreen,
                    onFullScreenToggle: _toggleFullScreen,
                  ),
                ),

              // 4b. Controles personalizados de Video para ExoPlayer nativo (incluye YouTube HLS)
              if (!_allServersFailed &&
                  !_useYouTubeWebView &&
                  !isYouTubeUpcoming &&
                  !isYouTubeOffline)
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
                          aspectRatioLabel: _aspectRatio.label,
                          onAspectRatioChange: _changeAspectRatio,
                          onMuteToggle: _toggleMute,
                          isMuted: _controller.isMuted,
                          currentServer: _serverIndex + 1,
                          totalServers: widget.channel.streamUrl.length,
                          serverList: _buildServerInfoList(),
                          onServerSelect: (idx) {
                            if (idx == _serverIndex && !_allServersFailed) {
                              return;
                            }
                            _serverIndex = idx;
                            _allServersFailed = false;
                            _isFailoverInProgress = false;
                            _ytHlsAttempts = 0;
                            _playCurrentServer();
                          },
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
      color: AppColors.ink0.withValues(alpha: 0.94),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.32),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.wifi_tethering_error_rounded,
                  color: AppColors.error,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Señal temporalmente no disponible',
                style: AppFont.primary(
                  color: AppColors.darkText,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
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
                  color: AppColors.slate,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  onTap: () {
                    _serverIndex = 0;
                    _allServersFailed = false;
                    _isFailoverInProgress = false;
                    _ytHlsAttempts = 0;
                    _tokenRefreshAt.clear();
                    YouTubeLiveResolver.clearCache();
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
                          size: 17,
                          color: AppColors.ink0,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Reintentar conexión',
                          style: AppFont.primary(
                            color: AppColors.ink0,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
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
