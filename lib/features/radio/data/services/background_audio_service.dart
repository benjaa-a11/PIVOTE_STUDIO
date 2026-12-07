import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:pivote/core/services/image_cache_helper.dart';

/// Handler único de `audio_service` conectado al reproductor de `AudioManager`.
///
/// Mantiene la sesión multimedia activa con el SO (notificación y MediaSession)
/// para que la radio siga reproduciéndose en segundo plano al apagar/bloquear
/// la pantalla, y se detenga limpiamente al salir del reproductor.
class BackgroundAudioHandler extends BaseAudioHandler {
  Future<void> Function()? onPlayRequested;
  Future<void> Function()? onPauseRequested;
  Future<void> Function()? onStopRequested;

  void updateStation(MediaItem item) {
    mediaItem.add(item);
  }

  void syncState({
    required AudioProcessingState processingState,
    required bool playing,
    required Duration position,
    required Duration bufferedPosition,
    required double speed,
  }) {
    final List<MediaControl> controls;
    final List<int>? compactIndices;

    if (processingState == AudioProcessingState.idle) {
      controls = const [];
      compactIndices = null;
    } else if (playing ||
        processingState == AudioProcessingState.loading ||
        processingState == AudioProcessingState.buffering) {
      controls = const [MediaControl.pause, MediaControl.stop];
      compactIndices = const [0, 1];
    } else {
      controls = const [MediaControl.play, MediaControl.stop];
      compactIndices = const [0, 1];
    }

    playbackState.add(
      PlaybackState(
        controls: controls,
        androidCompactActionIndices: compactIndices,
        processingState: processingState,
        playing: playing,
        updatePosition: position,
        bufferedPosition: bufferedPosition,
        speed: speed,
      ),
    );
  }

  Future<void> clearSession() async {
    mediaItem.add(null);
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
  }

  @override
  Future<void> play() async {
    await onPlayRequested?.call();
  }

  @override
  Future<void> pause() async {
    await onPauseRequested?.call();
  }

  @override
  Future<void> stop() async {
    await onStopRequested?.call();
    await clearSession();
  }

  @override
  Future<void> onTaskRemoved() async {
    // Mantiene la sesión si la pantalla está apagada o en segundo plano activo.
  }

  @override
  Future<void> onNotificationDeleted() async {
    await onStopRequested?.call();
    await clearSession();
  }
}

/// Inicializador singleton de `AudioService` (solo puede ejecutarse una vez por isolate).
class AudioServiceHelper {
  static BackgroundAudioHandler? _handler;
  static Future<BackgroundAudioHandler?>? _initFuture;

  static BackgroundAudioHandler? get handler => _handler;

  static Future<BackgroundAudioHandler?> init({
    Future<void> Function()? onPlayRequested,
    Future<void> Function()? onPauseRequested,
    Future<void> Function()? onStopRequested,
  }) {
    if (kIsWeb) return Future.value(null);

    if (_handler != null) {
      _handler!
        ..onPlayRequested = onPlayRequested
        ..onPauseRequested = onPauseRequested
        ..onStopRequested = onStopRequested;
      return Future.value(_handler);
    }

    return _initFuture ??= _doInit(
      onPlayRequested: onPlayRequested,
      onPauseRequested: onPauseRequested,
      onStopRequested: onStopRequested,
    );
  }

  static Future<BackgroundAudioHandler?> _doInit({
    Future<void> Function()? onPlayRequested,
    Future<void> Function()? onPauseRequested,
    Future<void> Function()? onStopRequested,
  }) async {
    try {
      final handler = BackgroundAudioHandler()
        ..onPlayRequested = onPlayRequested
        ..onPauseRequested = onPauseRequested
        ..onStopRequested = onStopRequested;

      _handler = await AudioService.init(
        builder: () => handler,
        cacheManager: ImageCacheHelper.logoCacheManager,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.pivote.radio',
          androidNotificationChannelName: 'Radio en vivo',
          androidNotificationChannelDescription:
              'Reproducción de radio en segundo plano',
          androidNotificationIcon: 'drawable/ic_stat_pivote',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
          androidShowNotificationBadge: false,
          androidNotificationClickStartsActivity: true,
          androidResumeOnClick: true,
        ),
      );
      return _handler;
    } catch (e) {
      debugPrint('AudioService init error: $e');
      _initFuture = null;
      return null;
    }
  }
}
