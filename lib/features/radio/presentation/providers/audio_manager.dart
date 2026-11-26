import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/data/services/background_audio_service.dart';

enum AudioManagerStatus { initial, loading, playing, paused, error }

class AudioManager extends ChangeNotifier {
  static final AudioManager _instance = AudioManager._internal();
  factory AudioManager() => _instance;
  AudioManager._internal();

  bool _isInitialized = false;
  Future<void>? _initFuture;
  AudioPlayer? _audioPlayer;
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

  /// Inicialización perezosa: evita instanciar ExoPlayer y MediaBrowserService
  /// durante el arranque en frío si el usuario aún no reprodujo una radio.
  Future<void> initialize() {
    if (_isInitialized && _audioPlayer != null) return Future.value();
    return _initFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    try {
      final player = _audioPlayer ??= AudioPlayer();
      await player.setVolume(_volume);

      // Listen to player state changes
      player.playerStateStream.listen((playerState) {
        final processingState = playerState.processingState;
        final playing = playerState.playing;

        if (processingState == ProcessingState.loading ||
            processingState == ProcessingState.buffering) {
          _status = AudioManagerStatus.loading;
        } else if (!playing) {
          _status = AudioManagerStatus.paused;
        } else if (processingState != ProcessingState.completed) {
          _status = AudioManagerStatus.playing;
        } else {
          player.seek(Duration.zero);
          player.pause();
        }

        notifyListeners();
      });

      if (!kIsWeb && AudioServiceHelper.handler == null) {
        unawaited(
          AudioServiceHelper.init().catchError((Object e) {
            debugPrint("AudioService error: $e");
            return null;
          }),
        );
      }

      // Listen to playback errors
      player.playbackEventStream.listen(
        (event) {},
        onError: (Object e, StackTrace stackTrace) {
          debugPrint('A stream error occurred: $e');
          _status = AudioManagerStatus.error;
          _errorMessage = e.toString();
          notifyListeners();
        },
      );

      _isInitialized = true;
    } finally {
      _initFuture = null;
    }
  }

  static const Map<String, String> _streamHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    'Accept': '*/*',
    'Connection': 'keep-alive',
    'Icy-MetaData': '1',
  };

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

    try {
      _currentRadio = radio;
      _status = AudioManagerStatus.loading;
      _errorMessage = null;
      notifyListeners();

      await initialize();
      if (requestId != _playRequestId) return;
      final player = _audioPlayer!;

      final mediaItem = MediaItem(
        id: radio.id,
        album: 'Radio en Vivo',
        title: radio.name,
        artist: radio.frequency,
        artUri: Uri.tryParse(radio.logoUrl),
      );

      if (player.playing) {
        await player.stop();
      }
      if (requestId != _playRequestId) return;

      if (!kIsWeb && AudioServiceHelper.handler != null) {
        AudioServiceHelper.handler!.mediaItem.add(mediaItem);
      }

      Object? lastError;
      var connected = false;

      for (final url in candidates) {
        if (requestId != _playRequestId) return;
        try {
          await player.setUrl(
            url,
            headers: kIsWeb ? null : _streamHeaders,
          );
          if (requestId != _playRequestId) return;
          unawaited(player.play());
          connected = true;
          break;
        } catch (e) {
          lastError = e;
        }
      }

      if (!connected) {
        throw lastError ?? Exception('Stream unreachable');
      }
    } catch (e) {
      if (requestId != _playRequestId) return;
      _status = AudioManagerStatus.error;
      _errorMessage = 'No se pudo conectar a la emisora. Revisá tu conexión.';
      debugPrint('Error playing radio: $e');
      notifyListeners();
    }
  }

  Future<void> pause() async {
    _playRequestId++;
    await _audioPlayer?.pause();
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

    try {
      _status = AudioManagerStatus.loading;
      _errorMessage = null;
      notifyListeners();

      await initialize();
      if (requestId != _playRequestId) return;
      final player = _audioPlayer!;

      Object? lastError;
      var connected = false;

      for (final url in candidates) {
        if (requestId != _playRequestId) return;
        try {
          await player.setUrl(
            url,
            headers: kIsWeb ? null : _streamHeaders,
          );
          if (requestId != _playRequestId) return;
          unawaited(player.play());
          connected = true;
          break;
        } catch (e) {
          lastError = e;
        }
      }

      if (!connected) {
        throw lastError ?? Exception('Stream unreachable');
      }
    } catch (e) {
      if (requestId != _playRequestId) return;
      _status = AudioManagerStatus.error;
      _errorMessage = 'No se pudo reconectar a la emisora.';
      debugPrint('Error resuming radio: $e');
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _playRequestId++;
    if (_currentRadio == null && _status == AudioManagerStatus.initial) return;
    await _audioPlayer?.stop();
    _currentRadio = null;
    _errorMessage = null;
    _status = AudioManagerStatus.initial;
    notifyListeners();
  }

  @override
  void dispose() {
    _audioPlayer?.dispose();
    super.dispose();
  }
}
