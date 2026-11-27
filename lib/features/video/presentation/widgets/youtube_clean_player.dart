import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/theme/app_colors.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/app_typography.dart';
import 'package:pivote/features/video/data/services/youtube_live_resolver.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ════════════════════════════════════════════════════════════════════════════
// PIVOTE CLEAN YOUTUBE CONTROLLER & PLATFORM VIEW (ZERO YOUTUBE CONTROLS)
// ════════════════════════════════════════════════════════════════════════════

class YouTubeCleanController extends ChangeNotifier {
  MethodChannel? _methodChannel;
  EventChannel? _eventChannel;
  StreamSubscription? _eventSub;
  int? _viewId;
  bool _disposed = false;

  int _currentSessionId = 0;
  Timer? _revealTimer;

  String? videoId;
  bool isLive = true;
  bool isReady = false;
  bool isPlaying = false;
  bool isBuffering = true;
  bool hasStarted = false;
  bool isVideoRevealed = false;
  bool isMuted = false;
  bool hasError = false;
  int errorCode = -1;
  String? errorMessage;

  Map<String, dynamic>? _pendingLoadParams;

  void attach(int viewId) {
    if (_disposed) return;

    if (_viewId == viewId && _methodChannel != null) {
      if (_pendingLoadParams != null) {
        final params = _pendingLoadParams!;
        _pendingLoadParams = null;
        _methodChannel?.invokeMethod('loadVideo', params);
      }
      return;
    }

    _eventSub?.cancel();
    _viewId = viewId;
    _methodChannel = MethodChannel('pivote/yt_methods_$viewId');
    _eventChannel = EventChannel('pivote/yt_events_$viewId');

    _eventSub = _eventChannel!.receiveBroadcastStream().listen(
      _handleNativeEvent,
      onError: (Object error) {
        if (_disposed) return;
        hasError = true;
        isBuffering = false;
        errorMessage = 'Error de comunicación con el reproductor de YouTube.';
        notifyListeners();
      },
    );

    if (_pendingLoadParams != null) {
      final params = _pendingLoadParams!;
      _pendingLoadParams = null;
      _methodChannel?.invokeMethod('loadVideo', params);
    }
  }

  void _handleNativeEvent(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final eventSession = (raw['sessionId'] as num?)?.toInt() ?? 0;
    if (eventSession != 0 &&
        _currentSessionId != 0 &&
        eventSession != _currentSessionId) {
      return;
    }

    final event = raw['event']?.toString() ?? '';
    Map<String, dynamic> payload = const {};
    final rawPayload = raw['payload']?.toString();
    if (rawPayload != null && rawPayload.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPayload);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    switch (event) {
      case 'ready':
        isReady = true;
        if (payload['muted'] is bool) {
          isMuted = payload['muted'] as bool;
        }
        notifyListeners();
        break;

      case 'playing':
        isReady = true;
        isPlaying = true;
        isBuffering = false;
        hasError = false;
        errorMessage = null;
        if (payload['muted'] is bool) {
          isMuted = payload['muted'] as bool;
        }
        if (!hasStarted) {
          hasStarted = true;
          // Breve margen para que el título inicial de YouTube desaparezca
          // completamente detrás del loader de Pivote antes de revelar el video.
          _revealTimer?.cancel();
          _revealTimer = Timer(const Duration(milliseconds: 420), () {
            if (_disposed) return;
            isVideoRevealed = true;
            notifyListeners();
          });
        } else {
          isVideoRevealed = true;
        }
        notifyListeners();
        break;

      case 'buffering':
        isBuffering = true;
        notifyListeners();
        break;

      case 'paused':
        isPlaying = false;
        isBuffering = false;
        notifyListeners();
        break;

      case 'ended':
        isPlaying = false;
        isBuffering = false;
        notifyListeners();
        break;

      case 'error':
        hasError = true;
        isBuffering = false;
        isPlaying = false;
        errorCode = (payload['code'] as num?)?.toInt() ?? -1;
        errorMessage = _mapErrorCode(errorCode);
        notifyListeners();
        break;
    }
  }

  static String _mapErrorCode(int code) {
    switch (code) {
      case 2:
        return 'El enlace de transmisión de YouTube no es válido.';
      case 5:
        return 'Error temporal al decodificar el video de YouTube.';
      case 100:
        return 'La transmisión no está disponible o fue marcada como privada.';
      case 101:
      case 150:
      case 153:
        return 'El canal restringió la reproducción incrustada de este directo.';
      default:
        return 'No se pudo iniciar la transmisión de YouTube.';
    }
  }

  Future<void> loadVideo(
    String targetVideoId, {
    bool live = true,
    bool muted = false,
  }) async {
    if (_disposed) return;
    _revealTimer?.cancel();

    _currentSessionId = (_currentSessionId + 1) & 0x3FFFFFFF;
    if (_currentSessionId == 0) _currentSessionId = 1;

    videoId = targetVideoId;
    isLive = live;
    isMuted = muted;
    isReady = false;
    isPlaying = false;
    isBuffering = true;
    hasStarted = false;
    isVideoRevealed = false;
    hasError = false;
    errorCode = -1;
    errorMessage = null;
    notifyListeners();

    final params = <String, dynamic>{
      'sessionId': _currentSessionId,
      'videoId': targetVideoId,
      'muted': muted,
    };

    if (_methodChannel != null) {
      try {
        await _methodChannel!.invokeMethod('loadVideo', params);
      } catch (e) {
        debugPrint('Error loading YouTube clean video: $e');
      }
    } else {
      _pendingLoadParams = params;
    }
  }

  Future<void> play() async {
    if (_disposed || _methodChannel == null) return;
    try {
      await _methodChannel!.invokeMethod('play');
    } catch (_) {}
  }

  Future<void> pause() async {
    if (_disposed || _methodChannel == null) return;
    try {
      await _methodChannel!.invokeMethod('pause');
      isPlaying = false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> setMuted(bool muted) async {
    if (_disposed) return;
    isMuted = muted;
    notifyListeners();
    try {
      await _methodChannel?.invokeMethod('setMuted', {'muted': muted});
    } catch (_) {}
  }

  Future<void> toggleMute() => setMuted(!isMuted);

  Future<void> seekToLiveEdge() async {
    if (_disposed || _methodChannel == null) return;
    try {
      await _methodChannel!.invokeMethod('seekToLiveEdge');
    } catch (_) {}
  }

  Future<void> stop() async {
    _revealTimer?.cancel();
    isPlaying = false;
    isBuffering = false;
    hasStarted = false;
    isVideoRevealed = false;
    notifyListeners();
    try {
      await _methodChannel?.invokeMethod('stop');
    } catch (_) {}
  }

  Future<void> release() async {
    _revealTimer?.cancel();
    _pendingLoadParams = null;
    videoId = null;
    isPlaying = false;
    isBuffering = false;
    hasStarted = false;
    isVideoRevealed = false;
    notifyListeners();
    try {
      await _methodChannel?.invokeMethod('release');
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _revealTimer?.cancel();
    _eventSub?.cancel();
    _methodChannel?.invokeMethod('release');
    _methodChannel = null;
    _eventChannel = null;
    super.dispose();
  }
}

class YouTubeCleanPlayerView extends StatefulWidget {
  final YouTubeCleanController controller;

  const YouTubeCleanPlayerView({
    super.key,
    required this.controller,
  });

  @override
  State<YouTubeCleanPlayerView> createState() => _YouTubeCleanPlayerViewState();
}

class _YouTubeCleanPlayerViewState extends State<YouTubeCleanPlayerView> {
  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Text(
            'Reproductor YouTube disponible en Android',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return IgnorePointer(
      ignoring: true,
      child: AndroidView(
        viewType: 'pivote-youtube-webview',
        onPlatformViewCreated: (viewId) {
          widget.controller.attach(viewId);
        },
        creationParams: {
          if (widget.controller.videoId != null)
            'videoId': widget.controller.videoId,
          'muted': widget.controller.isMuted,
        },
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// CONTROLES PROPIOS DE PIVOTE PARA YOUTUBE (OCULTA 100% LOS CONTROLES DE YT)
// ════════════════════════════════════════════════════════════════════════════

class YouTubeCleanOverlayControls extends StatefulWidget {
  final YouTubeCleanController controller;
  final String channelName;
  final String? streamTitle;
  final int? concurrentViewers;
  final bool isLive;
  final bool isFullScreen;
  final VoidCallback? onFullScreenToggle;

  const YouTubeCleanOverlayControls({
    super.key,
    required this.controller,
    required this.channelName,
    this.streamTitle,
    this.concurrentViewers,
    this.isLive = true,
    this.isFullScreen = false,
    this.onFullScreenToggle,
  });

  @override
  State<YouTubeCleanOverlayControls> createState() =>
      _YouTubeCleanOverlayControlsState();
}

class _YouTubeCleanOverlayControlsState
    extends State<YouTubeCleanOverlayControls>
    with SingleTickerProviderStateMixin {
  bool _showControls = true;
  bool _wasRevealed = false;
  Timer? _hideTimer;
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  static const Duration _inactivityTimeout = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
      value: 1.0,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    widget.controller.addListener(_onControllerChanged);
    _scheduleAutoHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _fadeController.dispose();
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final revealed = widget.controller.isVideoRevealed;
    if (revealed && !_wasRevealed) {
      _wasRevealed = true;
      _scheduleAutoHide();
    } else if (!revealed) {
      _wasRevealed = false;
    }
    setState(() {});
  }

  void _toggleControls() {
    HapticFeedback.selectionClick();
    if (_showControls) {
      _hideControlsNow();
    } else {
      _revealControlsAndScheduleHide();
    }
  }

  void _revealControlsAndScheduleHide() {
    _hideTimer?.cancel();
    if (!_showControls) {
      setState(() => _showControls = true);
      _fadeController.forward();
    }
    _scheduleAutoHide();
  }

  void _hideControlsNow() {
    _hideTimer?.cancel();
    if (_showControls) {
      setState(() => _showControls = false);
      _fadeController.reverse();
    }
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_inactivityTimeout, () {
      if (!mounted) return;
      if (widget.controller.isPlaying &&
          widget.controller.isVideoRevealed &&
          _showControls) {
        setState(() => _showControls = false);
        _fadeController.reverse();
      }
    });
  }

  String _formatViewers(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)} M viendo';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)} mil viendo';
    }
    return '$count viendo';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    // Mantener el velo oscuro hasta que el video empiece realmente (incluso ante error)
    // para que jamás se vea ninguna pantalla interna de YouTube.
    final showInitialLoader = !c.isVideoRevealed;
    final showRebuffering = c.isVideoRevealed && c.isBuffering && !c.hasError;
    final showPauseVeil = c.isVideoRevealed && !c.isPlaying && !c.isBuffering;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Velo oscuro inicial: oculta cualquier spinner, título o error interno de YouTube
          if (showInitialLoader)
            Container(
              color: Colors.black,
              child: c.hasError
                  ? const SizedBox.shrink()
                  : const Center(
                      child: PivoteLoader(size: 44, strokeWidth: 4),
                    ),
            ),

          // 2. Velo limpio en pausa: oculta el panel de "Más videos" de YouTube
          if (showPauseVeil)
            Container(
              color: Colors.black.withValues(alpha: 0.72),
              child: Center(
                child: Material(
                  color: AppColors.accent,
                  shape: const CircleBorder(),
                  elevation: 8,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      c.play();
                      _revealControlsAndScheduleHide();
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(14),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: AppColors.ink0,
                        size: 32,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 3. Indicador liviano de rebuffering
          if (showRebuffering)
            const Center(
              child: IgnorePointer(
                child: PivoteLoader(size: 38, strokeWidth: 3.5),
              ),
            ),

          // 4. Controles personalizados de Pivote
          if (!showInitialLoader)
            FadeTransition(
              opacity: _fadeAnimation,
              child: IgnorePointer(
                ignoring: !_showControls,
                child: _buildControls(c),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControls(YouTubeCleanController c) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.84),
          ],
          stops: const [0.0, 0.25, 0.72, 1.0],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: widget.isFullScreen ? 10 : 12,
              ),
              child: Row(
                children: [
                  if (widget.isFullScreen &&
                      widget.onFullScreenToggle != null) ...[
                    _controlBox(
                      onTap: () {
                        _revealControlsAndScheduleHide();
                        widget.onFullScreenToggle!();
                      },
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.channelName,
                          style: AppFont.primary(
                            fontSize: widget.isFullScreen ? 17 : 15.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.4,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: widget.isLive
                                    ? AppColors.darkAccent
                                    : AppColors.slate,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (widget.isLive
                                            ? AppColors.darkAccent
                                            : AppColors.slate)
                                        .withValues(alpha: 0.6),
                                    blurRadius: 6,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              widget.isLive ? 'EN VIVO' : 'VIDEO',
                              style: AppFont.primary(
                                fontWeight: FontWeight.w900,
                                fontSize: 10.5,
                                color: Colors.white,
                                letterSpacing: 1.0,
                              ),
                            ),
                            if (widget.concurrentViewers != null &&
                                widget.concurrentViewers! > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                '· ${_formatViewers(widget.concurrentViewers!)}',
                                style: AppFont.primary(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10.5,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                children: [
                  _controlBox(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      c.togglePlayPause();
                      _revealControlsAndScheduleHide();
                    },
                    child: Icon(
                      c.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _controlBox(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      c.toggleMute();
                      _revealControlsAndScheduleHide();
                    },
                    child: SvgPicture.asset(
                      c.isMuted
                          ? 'assets/icons/volume_off_16.svg'
                          : 'assets/icons/volume_16.svg',
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                      width: 18,
                      height: 18,
                    ),
                  ),
                  if (widget.isLive) ...[
                    const SizedBox(width: 8),
                    _controlBox(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        c.seekToLiveEdge();
                        _revealControlsAndScheduleHide();
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.darkAccent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Directo',
                            style: AppFont.primary(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (widget.onFullScreenToggle != null)
                    _controlBox(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        _revealControlsAndScheduleHide();
                        widget.onFullScreenToggle!();
                      },
                      child: SvgPicture.asset(
                        widget.isFullScreen
                            ? 'assets/icons/player/salir-pantalla-completa.svg'
                            : 'assets/icons/player/pantalla-completa.svg',
                        colorFilter: const ColorFilter.mode(
                          Colors.white,
                          BlendMode.srcIn,
                        ),
                        width: 18,
                        height: 18,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controlBox({
    required VoidCallback onTap,
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(9),
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// OVERLAY: TRANSMISIÓN PROGRAMADA (CON CUENTA REGRESIVA EN TIEMPO REAL)
// ════════════════════════════════════════════════════════════════════════════

class YouTubeUpcomingOverlay extends StatefulWidget {
  final YouTubeLiveResult result;
  final String fallbackChannelName;
  final bool isChecking;
  final bool isFullScreen;
  final bool hasAlternateServer;
  final VoidCallback onRefresh;
  final VoidCallback? onNextServer;
  final VoidCallback? onExitFullScreen;

  const YouTubeUpcomingOverlay({
    super.key,
    required this.result,
    required this.fallbackChannelName,
    required this.isChecking,
    required this.isFullScreen,
    required this.hasAlternateServer,
    required this.onRefresh,
    this.onNextServer,
    this.onExitFullScreen,
  });

  @override
  State<YouTubeUpcomingOverlay> createState() => _YouTubeUpcomingOverlayState();
}

class _YouTubeUpcomingOverlayState extends State<YouTubeUpcomingOverlay> {
  Timer? _countdownTimer;
  Duration? _remaining;
  bool _triggeredZeroRefresh = false;

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _syncRemaining();
    });
  }

  @override
  void didUpdateWidget(covariant YouTubeUpcomingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.result.scheduledStartTime !=
        widget.result.scheduledStartTime) {
      _triggeredZeroRefresh = false;
      _syncRemaining();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _syncRemaining() {
    final start = widget.result.scheduledStartTime;
    if (start == null) {
      if (_remaining != null) setState(() => _remaining = null);
      return;
    }
    final diff = start.difference(DateTime.now());
    if (diff.isNegative || diff.inSeconds == 0) {
      setState(() => _remaining = Duration.zero);
      if (!_triggeredZeroRefresh && !widget.isChecking) {
        _triggeredZeroRefresh = true;
        widget.onRefresh();
      }
    } else {
      setState(() => _remaining = diff);
    }
  }

  String _formatCountdown(Duration d) {
    if (d <= Duration.zero) return 'Comienza en instantes…';
    final days = d.inDays;
    final hours = d.inHours.remainder(24);
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    String pad(int n) => n.toString().padLeft(2, '0');
    if (days > 0) {
      return 'En ${days}d ${pad(hours)}h ${pad(minutes)}m';
    }
    if (hours > 0) {
      return 'Comienza en ${pad(hours)}h ${pad(minutes)}m ${pad(seconds)}s';
    }
    return 'Comienza en ${pad(minutes)}m ${pad(seconds)}s';
  }

  String _formatSpanishDateTime(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final dayDiff = target.difference(today).inDays;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');

    if (dayDiff == 0) return 'Hoy · $hh:$mm hs';
    if (dayDiff == 1) return 'Mañana · $hh:$mm hs';

    const weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    const months = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
    ];
    final wd = weekdays[(dt.weekday - 1).clamp(0, 6)];
    final mo = months[(dt.month - 1).clamp(0, 11)];
    return '$wd ${dt.day} $mo · $hh:$mm hs';
  }

  @override
  Widget build(BuildContext context) {
    final thumb = widget.result.effectiveThumbnailUrl;
    final title = (widget.result.title ?? '').trim().isNotEmpty
        ? widget.result.title!.trim()
        : (widget.result.channelName ?? widget.fallbackChannelName);
    final start = widget.result.scheduledStartTime;

    return Container(
      color: AppColors.ink0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumb.isNotEmpty)
            Opacity(
              opacity: 0.28,
              child: CachedNetworkImage(
                imageUrl: thumb,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.ink0.withValues(alpha: 0.80),
                  AppColors.ink0.withValues(alpha: 0.92),
                ],
              ),
            ),
          ),
          if (widget.isFullScreen && widget.onExitFullScreen != null)
            Positioned(
              top: 12,
              left: 14,
              child: SafeArea(
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: widget.onExitFullScreen,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(9),
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Pill PROGRAMADO
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'TRANSMISIÓN PROGRAMADA',
                          style: AppFont.primary(
                            color: AppColors.warning,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: AppFont.primary(
                      color: AppColors.darkText,
                      fontSize: widget.isFullScreen ? 17 : 14.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.25,
                      height: 1.25,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  if (_remaining != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Text(
                        _formatCountdown(_remaining!),
                        style: AppFont.mono(
                          color: AppColors.darkAccent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (start != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      _formatSpanishDateTime(start),
                      style: AppFont.primary(
                        color: AppColors.slate,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Material(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: InkWell(
                          onTap: widget.isChecking ? null : widget.onRefresh,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.isChecking)
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.ink0,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.refresh_rounded,
                                    size: 15,
                                    color: AppColors.ink0,
                                  ),
                                const SizedBox(width: 6),
                                Text(
                                  widget.isChecking
                                      ? 'Comprobando…'
                                      : 'Comprobar ahora',
                                  style: AppFont.primary(
                                    color: AppColors.ink0,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (widget.hasAlternateServer &&
                          widget.onNextServer != null)
                        Material(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: InkWell(
                            onTap: widget.onNextServer,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Text(
                                'Otra opción',
                                style: AppFont.primary(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// OVERLAY: CANAL NO ESTÁ EN VIVO
// ════════════════════════════════════════════════════════════════════════════

class YouTubeOfflineOverlay extends StatelessWidget {
  final YouTubeLiveResult result;
  final String fallbackChannelName;
  final bool isChecking;
  final bool isFullScreen;
  final bool hasAlternateServer;
  final VoidCallback onRefresh;
  final VoidCallback? onNextServer;
  final VoidCallback? onExitFullScreen;

  const YouTubeOfflineOverlay({
    super.key,
    required this.result,
    required this.fallbackChannelName,
    required this.isChecking,
    required this.isFullScreen,
    required this.hasAlternateServer,
    required this.onRefresh,
    this.onNextServer,
    this.onExitFullScreen,
  });

  @override
  Widget build(BuildContext context) {
    final isNotFound = result.status == YouTubeLiveStatus.notFound;
    final displayChannel = (result.channelName ?? '').trim().isNotEmpty
        ? result.channelName!.trim()
        : fallbackChannelName;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.ink0,
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 0.95,
          colors: [
            AppColors.ink2.withValues(alpha: 0.65),
            AppColors.ink0,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isFullScreen && onExitFullScreen != null)
            Positioned(
              top: 12,
              left: 14,
              child: SafeArea(
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: onExitFullScreen,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(9),
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Icon(
                      isNotFound
                          ? Icons.search_off_rounded
                          : Icons.sensors_off_rounded,
                      color: AppColors.slate,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isNotFound
                        ? 'Canal de YouTube no encontrado'
                        : 'Este canal no está en vivo',
                    style: AppFont.primary(
                      color: AppColors.darkText,
                      fontSize: isFullScreen ? 17 : 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.25,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isNotFound
                        ? 'Verifica el enlace o el nombre del canal configurado.'
                        : '$displayChannel no tiene ninguna transmisión en vivo ni programada ahora.',
                    style: AppFont.primary(
                      color: AppColors.slate,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Material(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: InkWell(
                          onTap: isChecking ? null : onRefresh,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isChecking)
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.ink0,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.refresh_rounded,
                                    size: 15,
                                    color: AppColors.ink0,
                                  ),
                                const SizedBox(width: 6),
                                Text(
                                  isChecking
                                      ? 'Comprobando…'
                                      : 'Volver a comprobar',
                                  style: AppFont.primary(
                                    color: AppColors.ink0,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (hasAlternateServer && onNextServer != null)
                        Material(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: InkWell(
                            onTap: onNextServer,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Text(
                                'Probar otra opción',
                                style: AppFont.primary(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
