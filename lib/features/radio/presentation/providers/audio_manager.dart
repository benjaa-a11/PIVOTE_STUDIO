import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/data/services/background_audio_service.dart';

enum AudioManagerStatus { initial, loading, playing, paused, error }

class AudioManager extends ChangeNotifier {
  static final AudioManager _instance = AudioManager._internal();
  factory AudioManager() => _instance;
  AudioManager._internal();

  bool _isInitialized = false;
  bool _isStopping = false;
  Future<void>? _initFuture;
  AudioPlayer? _audioPlayer;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  double _volume = 1.0;
  int _playRequestId = 0;

  // State
  AudioManagerStatus _status = AudioManagerStatus.initial;
  radio_model.Radio? _currentRadio;
  String? _errorMessage;

  // Getters
  AudioManagerStatus get status => _status;
  radio_model.Radio? get currentRadio => _currentRadio;
  String? get errorMessage => _errorMessage;
  bool get isPlaying => _status == AudioManagerStatus.playing;
  bool get isLoading => _status == AudioManagerStatus.loading;

  // Streams for UI consumption (seguros antes de inicializar el motor nativo)
  Stream<Duration> get positionStream =>
      _audioPlayer?.positionStream ?? const Stream<Duration>.empty();
  Stream<Duration> get bufferedPositionStream =>
      _audioPlayer?.bufferedPositionStream ?? const Stream<Duration>.empty();

  // Volume control
  double get volume => _audioPlayer?.volume ?? _volume;
  Stream<double> get volumeStream =>
      _audioPlayer?.volumeStream ?? Stream<double>.value(_volume);

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    if (_audioPlayer != null) {
      await _audioPlayer!.setVolume(_volume);
    }
    notifyListeners();
  }

  /// Inicialización perezosa: evita instanciar ExoPlayer, AudioSession y
  /// MediaBrowserService durante el arranque si aún no se reprodujo una radio.
  Future<void> initialize() {
    if (_isInitialized && _audioPlayer != null) return Future.value();
    return _initFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    try {
      if (!kIsWeb) {
        try {
          final session = await AudioSession.instance;
          await session.configure(const AudioSessionConfiguration.music());
        } catch (e) {
          debugPrint('AudioSession configure error: $e');
        }
      }

      final player = _audioPlayer ??= AudioPlayer();
      await player.setVolume(_volume);

      if (!kIsWeb) {
        try {
          await AudioServiceHelper.init(
            onPlayRequested: resume,
            onPauseRequested: pause,
            onStopRequested: stop,
          ).timeout(const Duration(seconds: 4));
        } catch (e) {
          debugPrint('AudioService init error: $e');
        }
      }

      await _playerStateSub?.cancel();
      _playerStateSub = player.playerStateStream.listen((playerState) {
        if (_isStopping || _currentRadio == null) return;

        final processingState = playerState.processingState;
        final playing = playerState.playing;

        if (processingState == ProcessingState.loading ||
            processingState == ProcessingState.buffering) {
          _status = AudioManagerStatus.loading;
        } else if (!playing) {
          if (_status != AudioManagerStatus.error) {
            _status = AudioManagerStatus.paused;
          }
        } else if (processingState != ProcessingState.completed) {
          _status = AudioManagerStatus.playing;
          _errorMessage = null;
        } else {
          unawaited(player.seek(Duration.zero));
          unawaited(player.pause());
        }

        _syncBackgroundState(player, playerState);
        notifyListeners();
      });

      await _playbackEventSub?.cancel();
      _playbackEventSub = player.playbackEventStream.listen(
        (_) {},
        onError: (Object e, StackTrace stackTrace) {
          if (_isStopping || _currentRadio == null || _isAbortedError(e)) {
            return;
          }
          debugPrint('Radio stream error: $e');
          _status = AudioManagerStatus.error;
          _errorMessage = e.toString();
          _syncBackgroundError();
          notifyListeners();
        },
      );

      _isInitialized = true;
    } finally {
      _initFuture = null;
    }
  }

  void _syncBackgroundState(AudioPlayer player, PlayerState playerState) {
    final handler = AudioServiceHelper.handler;
    if (kIsWeb || handler == null) return;

    if (_isStopping || _currentRadio == null) {
      return;
    }

    final AudioProcessingState mappedState;
    switch (playerState.processingState) {
      case ProcessingState.idle:
        mappedState = AudioProcessingState.idle;
        break;
      case ProcessingState.loading:
        mappedState = AudioProcessingState.loading;
        break;
      case ProcessingState.buffering:
        mappedState = AudioProcessingState.buffering;
        break;
      case ProcessingState.ready:
        mappedState = AudioProcessingState.ready;
        break;
      case ProcessingState.completed:
        mappedState = AudioProcessingState.completed;
        break;
    }

    handler.syncState(
      processingState: mappedState,
      playing: playerState.playing,
      position: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
    );
  }

  void _syncBackgroundError() {
    final handler = AudioServiceHelper.handler;
    if (kIsWeb || handler == null) return;
    handler.syncState(
      processingState: AudioProcessingState.error,
      playing: false,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
      speed: 1.0,
    );
  }

  bool _isAbortedError(Object error) {
    if (error is PlayerInterruptedException) return true;
    if (error is PlatformException) {
      final msg = '${error.code} ${error.message ?? ''}'.toLowerCase();
      if (msg.contains('abort') ||
          msg.contains('interrupt') ||
          msg.contains('cancel')) {
        return true;
      }
    }
    final text = error.toString().toLowerCase();
    return text.contains('loading interrupted') ||
        text.contains('connection aborted') ||
        text.contains('cancelled');
  }

  static const Map<String, String> _streamHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    'Accept': '*/*',
    'Connection': 'keep-alive',
    'Icy-MetaData': '1',
  };

  Uri? _validArtUri(String logoUrl) {
    final trimmed = logoUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;
    return uri;
  }

  Future<void> playRadio(radio_model.Radio radio) async {
    // Si es la misma radio y ya está activa o en pausa
    if (_currentRadio?.id == radio.id && _status != AudioManagerStatus.error) {
      if (_status == AudioManagerStatus.playing) {
        await pause();
      } else if (_status != AudioManagerStatus.loading) {
        await resume();
      }
      return;
    }

    final candidates = radio.streamUrl
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toList();
    if (candidates.isEmpty) {
      _currentRadio = radio;
      _status = AudioManagerStatus.error;
      _errorMessage = 'Esta emisora no tiene una señal disponible.';
      notifyListeners();
      return;
    }

    final requestId = ++_playRequestId;
    _isStopping = false;

    try {
      _currentRadio = radio;
      _status = AudioManagerStatus.loading;
      _errorMessage = null;
      notifyListeners();

      await initialize();
      if (requestId != _playRequestId || _isStopping) return;
      final player = _audioPlayer!;

      final mediaItem = MediaItem(
        id: radio.id,
        album: (radio.category ?? '').trim().isNotEmpty
            ? radio.category!.trim()
            : 'Radio en vivo',
        title: radio.name,
        artist: radio.frequency.trim().isNotEmpty
            ? radio.frequency.trim()
            : 'En vivo',
        artUri: _validArtUri(radio.logoUrl),
        isLive: true,
      );

      if (player.playing || player.processingState != ProcessingState.idle) {
        try {
          await player.stop();
        } catch (_) {}
      }
      if (requestId != _playRequestId || _isStopping) return;

      if (!kIsWeb && AudioServiceHelper.handler != null) {
        AudioServiceHelper.handler!.updateStation(mediaItem);
      }

      Object? lastError;
      var connected = false;

      for (final url in candidates) {
        if (requestId != _playRequestId || _isStopping) return;
        try {
          await player.setUrl(
            url,
            headers: kIsWeb ? null : _streamHeaders,
          );
          if (requestId != _playRequestId || _isStopping) return;
          unawaited(player.play());
          connected = true;
          break;
        } catch (e) {
          if (requestId != _playRequestId || _isStopping || _isAbortedError(e)) {
            return;
          }
          lastError = e;
        }
      }

      if (!connected) {
        throw lastError ?? Exception('Stream unreachable');
      }
    } catch (e) {
      if (requestId != _playRequestId || _isStopping || _isAbortedError(e)) {
        return;
      }
      _status = AudioManagerStatus.error;
      _errorMessage = 'No se pudo conectar a la emisora. Revisá tu conexión.';
      debugPrint('Error playing radio: $e');
      notifyListeners();
    }
  }

  Future<void> pause() async {
    _playRequestId++;
    try {
      await _audioPlayer?.pause();
    } catch (_) {}
  }

  Future<void> resume() async {
    final radio = _currentRadio;
    if (radio == null) return;

    final candidates = radio.streamUrl
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toList();
    if (candidates.isEmpty) return;

    final requestId = ++_playRequestId;
    _isStopping = false;

    try {
      _status = AudioManagerStatus.loading;
      _errorMessage = null;
      notifyListeners();

      await initialize();
      if (requestId != _playRequestId || _isStopping) return;
      final player = _audioPlayer!;

      Object? lastError;
      var connected = false;

      for (final url in candidates) {
        if (requestId != _playRequestId || _isStopping) return;
        try {
          await player.setUrl(
            url,
            headers: kIsWeb ? null : _streamHeaders,
          );
          if (requestId != _playRequestId || _isStopping) return;
          unawaited(player.play());
          connected = true;
          break;
        } catch (e) {
          if (requestId != _playRequestId || _isStopping || _isAbortedError(e)) {
            return;
          }
          lastError = e;
        }
      }

      if (!connected) {
        throw lastError ?? Exception('Stream unreachable');
      }
    } catch (e) {
      if (requestId != _playRequestId || _isStopping || _isAbortedError(e)) {
        return;
      }
      _status = AudioManagerStatus.error;
      _errorMessage = 'No se pudo reconectar a la emisora.';
      debugPrint('Error resuming radio: $e');
      notifyListeners();
    }
  }

  Future<void> stop() async {
    if (_isStopping) return;
    _isStopping = true;
    _playRequestId++;

    final hadState =
        _currentRadio != null || _status != AudioManagerStatus.initial;
    _currentRadio = null;
    _errorMessage = null;
    _status = AudioManagerStatus.initial;
    if (hadState) {
      notifyListeners();
    }

    try {
      await _audioPlayer?.stop();
    } catch (_) {}

    if (!kIsWeb) {
      try {
        await AudioServiceHelper.handler?.clearSession();
      } catch (_) {}
      try {
        final session = await AudioSession.instance;
        await session.setActive(false);
      } catch (_) {}
    }

    _isStopping = false;
  }

  @override
  void dispose() {
    unawaited(_playerStateSub?.cancel());
    unawaited(_playbackEventSub?.cancel());
    _audioPlayer?.dispose();
    super.dispose();
  }
}
