import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';

/// cubic-bezier(.2,.8,.2,1) del prototipo HTML.
const Curve _kRiseCurve = Cubic(0.2, 0.8, 0.2, 1);

class RadioPlayerScreen extends StatefulWidget {
  final radio_model.Radio radio;

  /// Lista en el orden en que el usuario la ve (filtrada y ordenada). Se usa
  /// para anterior/siguiente. Si es null se usa el orden del provider.
  final List<radio_model.Radio>? queue;

  const RadioPlayerScreen({
    super.key,
    required this.radio,
    this.queue,
  });

  @override
  State<RadioPlayerScreen> createState() => _RadioPlayerScreenState();
}

class _RadioPlayerScreenState extends State<RadioPlayerScreen> {
  AudioManager? _audioManager;
  late final List<String> _queueIds;
  int _slideDirection = 1;
  double _dragOffsetX = 0;
  bool _isDragging = false;

  // Tiempo en vivo y temporizador de apagado (se actualizan cada segundo sin
  // reconstruir toda la pantalla).
  final ValueNotifier<int> _elapsed = ValueNotifier<int>(0);
  final ValueNotifier<int> _sleepRemaining = ValueNotifier<int>(0);
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);
  Timer? _ticker;
  String? _trackedRadioId;
  int _sleepMinutes = 0;
  DateTime? _sleepEnd;

  @override
  void initState() {
    super.initState();

    _queueIds = (widget.queue ?? const <radio_model.Radio>[])
        .map((radio) => radio.id)
        .toList(growable: false);
    _trackedRadioId = widget.radio.id;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final audioManager = context.read<AudioManager>();
      if (audioManager.currentRadio?.id != widget.radio.id ||
          (!audioManager.isPlaying && !audioManager.isLoading)) {
        unawaited(audioManager.playRadio(widget.radio));
      }
      try {
        unawaited(context.read<AppActivityService>().trackRadioListen());
      } catch (error) {
        debugPrint('Error tracking radio listen: $error');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _audioManager ??= context.read<AudioManager>();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _elapsed.dispose();
    _sleepRemaining.dispose();
    _scrollY.dispose();
    unawaited(_audioManager?.stop() ?? Future.value());
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;

    final manager = _audioManager;
    if (manager != null) {
      final id = manager.currentRadio?.id;
      if (id != null && id != _trackedRadioId) {
        _trackedRadioId = id;
        _elapsed.value = 0;
      } else if (manager.status == AudioManagerStatus.playing) {
        _elapsed.value += 1;
      }
    }

    final end = _sleepEnd;
    if (end != null) {
      final remaining = end.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _finishSleepTimer();
      } else {
        _sleepRemaining.value = remaining;
      }
    }
  }

  void _toast(String message) {
    _showToast(
      context,
      message,
      bottom: MediaQuery.paddingOf(context).bottom + 24,
    );
  }

  void _selectSleep(int minutes) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _sleepMinutes = minutes;
      _sleepEnd =
          minutes == 0 ? null : DateTime.now().add(Duration(minutes: minutes));
    });
    _sleepRemaining.value = minutes * 60;
    _toast(
      minutes == 0
          ? 'Temporizador desactivado'
          : 'Se detendrá en $minutes minutos',
    );
  }

  void _finishSleepTimer() {
    _sleepEnd = null;
    _sleepRemaining.value = 0;
    if (mounted) setState(() => _sleepMinutes = 0);
    unawaited(_audioManager?.stop() ?? Future.value());
    _toast('Temporizador finalizado');
  }

  void _goToAdjacentRadio(
    RadioProvider provider,
    AudioManager audioManager,
    bool next,
  ) {
    final queue = _queueIds.isNotEmpty
        ? _queueIds
        : provider.radios.map((radio) => radio.id).toList(growable: false);
    if (queue.length <= 1) return;

    final currentId = audioManager.currentRadio?.id ?? widget.radio.id;
    final currentIndex = queue.indexOf(currentId);
    if (currentIndex == -1) return;

    var nextIndex = next ? currentIndex + 1 : currentIndex - 1;
    if (nextIndex >= queue.length) nextIndex = 0;
    if (nextIndex < 0) nextIndex = queue.length - 1;

    final target = provider.radios
        .where((radio) => radio.id == queue[nextIndex])
        .firstOrNull;
    if (target == null) return;

    setState(() {
      _slideDirection = next ? 1 : -1;
      _dragOffsetX = 0;
      _isDragging = false;
    });
    _trackedRadioId = target.id;
    _elapsed.value = 0;
    unawaited(HapticFeedback.selectionClick());
    unawaited(audioManager.playRadio(target));
  }

  void _handleDragUpdate(DragUpdateDetails details, bool canSkip) {
    if (!canSkip) return;
    setState(() {
      _isDragging = true;
      _dragOffsetX =
          (_dragOffsetX + details.delta.dx * 0.45).clamp(-44.0, 44.0);
    });
  }

  void _handleDragEnd(
    DragEndDetails details,
    RadioProvider provider,
    AudioManager audioManager,
    bool canSkip,
  ) {
    if (!canSkip) {
      if (_dragOffsetX != 0 || _isDragging) {
        setState(() {
          _dragOffsetX = 0;
          _isDragging = false;
        });
      }
      return;
    }

    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() >= 240) {
      _goToAdjacentRadio(provider, audioManager, velocity < 0);
      return;
    }
    if (_dragOffsetX.abs() >= 28) {
      _goToAdjacentRadio(provider, audioManager, _dragOffsetX < 0);
      return;
    }

    setState(() {
      _dragOffsetX = 0;
      _isDragging = false;
    });
  }

  void _handleDragCancel() {
    if (!_isDragging && _dragOffsetX == 0) return;
    setState(() {
      _dragOffsetX = 0;
      _isDragging = false;
    });
  }

  void _togglePlayback(
    AudioManager audioManager,
    radio_model.Radio radio,
  ) {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(audioManager.playRadio(radio));
  }

  void _toggleFavorite(RadioProvider provider, radio_model.Radio radio) {
    final willBeFavorite = !radio.isFavorite;
    unawaited(HapticFeedback.selectionClick());
    provider.toggleFavorite(radio);
    _toast(willBeFavorite ? 'Agregada a favoritas' : 'Quitada de favoritas');
  }

  @override
  Widget build(BuildContext context) {
    final audioManager = context.read<AudioManager>();
    final radioProvider = context.read<RadioProvider>();

    final audioState = context.select<AudioManager,
        ({
          String? radioId,
          radio_model.Radio? current,
          AudioManagerStatus status,
          String? errorMessage,
        })>(
      (manager) => (
        radioId: manager.currentRadio?.id,
        current: manager.currentRadio,
        status: manager.status,
        errorMessage: manager.errorMessage,
      ),
    );

    final radios = context.select<RadioProvider, List<radio_model.Radio>>(
      (provider) => provider.radios,
    );
    final activeRadio = radios.firstWhere(
      (radio) => radio.id == (audioState.radioId ?? widget.radio.id),
      orElse: () => audioState.current ?? widget.radio,
    );
    final isFavorite = context.select<RadioProvider, bool>((provider) {
      for (final radio in provider.radios) {
        if (radio.id == activeRadio.id) return radio.isFavorite;
      }
      return activeRadio.isFavorite;
    });
    final reduceSetting = context.select<ThemeProvider, bool>(
      (provider) => provider.reduceAnimations,
    );
    final reduce = reduceSetting || MediaQuery.disableAnimationsOf(context);

    final isPlaying = audioState.status == AudioManagerStatus.playing;
    final isLoading = audioState.status == AudioManagerStatus.loading;
    final queueLength = _queueIds.isNotEmpty ? _queueIds.length : radios.length;
    final canSkip = queueLength > 1;

    final topInset = MediaQuery.paddingOf(context).top;
    final heroHeight = topInset + 150;
    final sheetTop = heroHeight - 56;
    final screenSize = MediaQuery.sizeOf(context);
    final isLandscape =
        screenSize.width > screenSize.height && screenSize.width >= 600;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: AppTheme.bg(context)),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: _PlayerHeroHeader(
              topInset: topInset,
              isFavorite: isFavorite,
              onBack: () => Navigator.maybePop(context),
              onFavorite: () => _toggleFavorite(radioProvider, activeRadio),
            ),
          ),
          Positioned.fill(
            top: sheetTop,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.surface1(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(54),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(54),
                ),
                child: SafeArea(
                  top: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final p = PvPalette.of(context);
                      final maxContentWidth = isLandscape ? 820.0 : 520.0;
                      return Stack(
                        children: [
                          NotificationListener<ScrollNotification>(
                            onNotification: (n) {
                              if (n.metrics.axis == Axis.vertical) {
                                final y = n.metrics.pixels.clamp(0.0, 48.0);
                                if ((y - _scrollY.value).abs() > 0.5) {
                                  _scrollY.value = y;
                                }
                              }
                              return false;
                            },
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: maxContentWidth,
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        24, 28, 24, 34),
                                    child: isLandscape
                                        ? _buildLandscapeContent(
                                            context: context,
                                            radio: activeRadio,
                                            isPlaying: isPlaying,
                                            isLoading: isLoading,
                                            canSkip: canSkip,
                                            reduceAnimations: reduce,
                                            status: audioState.status,
                                            errorMessage:
                                                audioState.errorMessage,
                                            audioManager: audioManager,
                                            radioProvider: radioProvider,
                                          )
                                        : _buildPortraitContent(
                                            context: context,
                                            maxHeight: constraints.maxHeight,
                                            radio: activeRadio,
                                            isPlaying: isPlaying,
                                            isLoading: isLoading,
                                            canSkip: canSkip,
                                            reduceAnimations: reduce,
                                            status: audioState.status,
                                            errorMessage:
                                                audioState.errorMessage,
                                            audioManager: audioManager,
                                            radioProvider: radioProvider,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: IgnorePointer(
                              child: ValueListenableBuilder<double>(
                                valueListenable: _scrollY,
                                builder: (context, y, _) {
                                  final t = (y / 24.0).clamp(0.0, 1.0);
                                  if (t <= 0.01) {
                                    return const SizedBox.shrink();
                                  }
                                  return ClipRect(
                                    child: BackdropFilter(
                                      filter: ui.ImageFilter.blur(
                                        sigmaX: 10.0 * t,
                                        sigmaY: 10.0 * t,
                                      ),
                                      child: Container(
                                        height: 20,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              p.bg1.withValues(alpha: 0.92 * t),
                                              p.bg1.withValues(alpha: 0.0),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStage({
    required radio_model.Radio radio,
    required double size,
    required bool isActive,
    required bool reduceAnimations,
    required bool canSkip,
    required AudioManager audioManager,
    required RadioProvider radioProvider,
  }) {
    return _ArtworkGestureStage(
      radio: radio,
      size: size,
      isActive: isActive,
      slideDirection: _slideDirection,
      reduceAnimations: reduceAnimations,
      isDragging: _isDragging,
      dragOffsetX: _dragOffsetX,
      onDragUpdate: (details) => _handleDragUpdate(details, canSkip),
      onDragEnd: (details) => _handleDragEnd(
        details,
        radioProvider,
        audioManager,
        canSkip,
      ),
      onDragCancel: _handleDragCancel,
    );
  }

  Widget _buildPortraitContent({
    required BuildContext context,
    required double maxHeight,
    required radio_model.Radio radio,
    required bool isPlaying,
    required bool isLoading,
    required bool canSkip,
    required bool reduceAnimations,
    required AudioManagerStatus status,
    required String? errorMessage,
    required AudioManager audioManager,
    required RadioProvider radioProvider,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final artworkSize = math.max(
      140.0,
      math.min(236.0, math.min(screenWidth * 0.64, maxHeight * 0.34)),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Rise(
          index: 0,
          enabled: !reduceAnimations,
          child: Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 26),
            child: SizedBox(
              height: artworkSize,
              child: _buildStage(
                radio: radio,
                size: artworkSize,
                isActive: isPlaying || isLoading,
                reduceAnimations: reduceAnimations,
                canSkip: canSkip,
                audioManager: audioManager,
                radioProvider: radioProvider,
              ),
            ),
          ),
        ),
        _Rise(
          index: 1,
          enabled: !reduceAnimations,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StationMetadata(
                radio: radio,
                reduceAnimations: reduceAnimations,
                centered: true,
              ),
              const SizedBox(height: 10),
              _PlayerStatus(
                status: status,
                errorMessage: errorMessage,
                reduceAnimations: reduceAnimations,
                elapsed: _elapsed,
              ),
            ],
          ),
        ),
        _Rise(
          index: 2,
          enabled: !reduceAnimations,
          child: Padding(
            padding: const EdgeInsets.only(top: 26, bottom: 22),
            child: _PlayerTransportBar(
              isPlaying: isPlaying,
              isLoading: isLoading,
              canSkip: canSkip,
              onPrevious: () =>
                  _goToAdjacentRadio(radioProvider, audioManager, false),
              onNext: () =>
                  _goToAdjacentRadio(radioProvider, audioManager, true),
              onToggle: () => _togglePlayback(audioManager, radio),
            ),
          ),
        ),
        _Rise(
          index: 3,
          enabled: !reduceAnimations,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: _SleepTimerPanel(
              selectedMinutes: _sleepMinutes,
              remaining: _sleepRemaining,
              onSelect: _selectSleep,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLandscapeContent({
    required BuildContext context,
    required radio_model.Radio radio,
    required bool isPlaying,
    required bool isLoading,
    required bool canSkip,
    required bool reduceAnimations,
    required AudioManagerStatus status,
    required String? errorMessage,
    required AudioManager audioManager,
    required RadioProvider radioProvider,
  }) {
    final availableHeight = MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).vertical;
    final artworkSize = math.min(224.0, availableHeight * 0.57);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: _Rise(
            index: 0,
            enabled: !reduceAnimations,
            child: SizedBox(
              height: artworkSize + 24,
              child: _buildStage(
                radio: radio,
                size: artworkSize,
                isActive: isPlaying || isLoading,
                reduceAnimations: reduceAnimations,
                canSkip: canSkip,
                audioManager: audioManager,
                radioProvider: radioProvider,
              ),
            ),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Rise(
                index: 1,
                enabled: !reduceAnimations,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StationMetadata(
                      radio: radio,
                      reduceAnimations: reduceAnimations,
                      centered: false,
                    ),
                    const SizedBox(height: 10),
                    _PlayerStatus(
                      status: status,
                      errorMessage: errorMessage,
                      reduceAnimations: reduceAnimations,
                      elapsed: _elapsed,
                    ),
                  ],
                ),
              ),
              _Rise(
                index: 2,
                enabled: !reduceAnimations,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: _PlayerTransportBar(
                    isPlaying: isPlaying,
                    isLoading: isLoading,
                    canSkip: canSkip,
                    onPrevious: () =>
                        _goToAdjacentRadio(radioProvider, audioManager, false),
                    onNext: () =>
                        _goToAdjacentRadio(radioProvider, audioManager, true),
                    onToggle: () => _togglePlayback(audioManager, radio),
                  ),
                ),
              ),
              _Rise(
                index: 3,
                enabled: !reduceAnimations,
                child: _SleepTimerPanel(
                  selectedMinutes: _sleepMinutes,
                  remaining: _sleepRemaining,
                  onSelect: _selectSleep,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Utilidades de animación / feedback
// ---------------------------------------------------------------------------

void _showToast(
  BuildContext context,
  String message, {
  required double bottom,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: AppFont.primary(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppTheme.surface1(context),
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.textPrimary(context),
        elevation: 0,
        margin: EdgeInsets.fromLTRB(48, 0, 48, bottom),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        shape: const StadiumBorder(),
        duration: const Duration(milliseconds: 2200),
      ),
    );
}

String _formatClock(int totalSeconds) {
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int n) => n < 10 ? '0$n' : '$n';
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${two(minutes)}:${two(seconds)}';
}

/// Entrada "rise": fade + subida de 14px con retardo escalonado.
class _Rise extends StatefulWidget {
  const _Rise({
    required this.child,
    this.index = 0,
    this.enabled = true,
  });

  static const int _stepMs = 45;
  static const int _durationMs = 500;

  final Widget child;
  final int index;
  final bool enabled;

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 10) * _Rise._stepMs;
    final total = delay + _Rise._durationMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1.0, curve: _kRiseCurve),
    );
    if (widget.enabled) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Botón sin ripple que se encoge al presionar (como :active del prototipo).
class _PressScale extends StatefulWidget {
  const _PressScale({
    required this.child,
    this.onTap,
    this.pressedScale = 0.92,
    this.duration = const Duration(milliseconds: 150),
    this.curve = Curves.easeOut,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final Duration duration;
  final Curve curve;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: widget.duration,
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

// ---------------------------------------------------------------------------
// Cabecera
// ---------------------------------------------------------------------------

class _PlayerHeroHeader extends StatelessWidget {
  final double topInset;
  final bool isFavorite;
  final VoidCallback onBack;
  final VoidCallback onFavorite;

  const _PlayerHeroHeader({
    required this.topInset,
    required this.isFavorite,
    required this.onBack,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ColoredBox(
        color: AppTheme.surface4(context),
        child: Stack(
          children: [
            Positioned(
              left: -84,
              top: 70,
              child: _Disc(size: 210, color: AppTheme.surface3(context)),
            ),
            Positioned(
              right: -70,
              top: 100,
              child: _Disc(
                size: 190,
                color: AppTheme.border(context).withValues(alpha: 0.42),
              ),
            ),
            Positioned(
              left: 20,
              top: topInset + 22,
              child: _HeaderActionButton(
                icon: Icons.chevron_left_rounded,
                iconSize: 28,
                tooltip: 'Volver a emisoras',
                onTap: onBack,
              ),
            ),
            Positioned(
              right: 20,
              top: topInset + 22,
              child: _HeaderActionButton(
                icon: isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                iconSize: 22,
                tooltip:
                    isFavorite ? 'Quitar de favoritas' : 'Agregar a favoritas',
                springy: true,
                onTap: onFavorite,
              ),
            ),
            Positioned(
              left: 72,
              right: 72,
              top: topInset + 33,
              child: Text(
                'Reproduciendo',
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final String tooltip;
  final bool springy;
  final VoidCallback onTap;

  const _HeaderActionButton({
    required this.icon,
    required this.iconSize,
    required this.tooltip,
    required this.onTap,
    this.springy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: _PressScale(
        onTap: onTap,
        pressedScale: springy ? 0.88 : 0.92,
        duration: Duration(milliseconds: springy ? 200 : 150),
        curve: springy ? const Cubic(0.3, 1.6, 0.5, 1) : Curves.easeOut,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppTheme.surface1(context),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Portada
// ---------------------------------------------------------------------------

class _ArtworkGestureStage extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final bool isActive;
  final int slideDirection;
  final bool reduceAnimations;
  final bool isDragging;
  final double dragOffsetX;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final VoidCallback onDragCancel;

  const _ArtworkGestureStage({
    required this.radio,
    required this.size,
    required this.isActive,
    required this.slideDirection,
    required this.reduceAnimations,
    required this.isDragging,
    required this.dragOffsetX,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: onDragUpdate,
      onHorizontalDragEnd: onDragEnd,
      onHorizontalDragCancel: onDragCancel,
      child: Center(
        child: AnimatedContainer(
          duration: isDragging || reduceAnimations
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(dragOffsetX, 0, 0),
          child: AnimatedScale(
            scale: reduceAnimations ? 1 : (isActive ? 1 : 0.92),
            duration: reduceAnimations
                ? Duration.zero
                : const Duration(milliseconds: 600),
            curve: const Cubic(0.2, 0.9, 0.3, 1.2),
            child: AnimatedSwitcher(
              duration: reduceAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              reverseDuration: reduceAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final isIncoming =
                    child.key == ValueKey<String>('radio_art_${radio.id}');
                final offset = isIncoming
                    ? Offset(0.08 * slideDirection, 0)
                    : Offset(-0.04 * slideDirection, 0);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: offset,
                      end: Offset.zero,
                    ).animate(animation),
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.94, end: 1)
                          .animate(animation),
                      child: child,
                    ),
                  ),
                );
              },
              child: _PlayerRadioArtwork(
                key: ValueKey<String>('radio_art_${radio.id}'),
                radio: radio,
                size: size,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _stationColor(String seed) {
  var hash = 0;
  for (final unit in seed.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.68, 0.46).toColor();
}

class _PlayerRadioArtwork extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;

  const _PlayerRadioArtwork({
    super.key,
    required this.radio,
    required this.size,
  });

  String get _initials {
    final words = radio.name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return 'FM';
    if (words.length > 1 && words[1].isNotEmpty) {
      return (words.first.substring(0, 1) + words[1].substring(0, 1))
          .toUpperCase();
    }
    final length = math.min(2, words.first.length);
    return words.first.substring(0, length).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = radio.logoUrl.trim();
    final hasLogo = url.startsWith('http');
    final radius = (size * 0.18).clamp(34.0, 42.0).toDouble();
    final monogram = _PlayerRadioMonogram(
      initials: _initials,
      seed: radio.name,
      size: size,
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: AppTheme.isDark(context) ? 0.35 : 0.16,
            ),
            blurRadius: 50,
            offset: const Offset(0, 22),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: hasLogo
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Colors.white),
                    // Fondo: la misma imagen en miniatura, estirada. Rellena
                    // los costados de logos no cuadrados sin bordes blancos.
                    Positioned.fill(
                      child: CachedNetworkImage(
                        key: ValueKey<String>('bd:$url'),
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        imageUrl: url,
                        fit: BoxFit.cover,
                        memCacheWidth: 24,
                        filterQuality: FilterQuality.medium,
                        fadeInDuration: Duration.zero,
                        fadeOutDuration: Duration.zero,
                        placeholder: (_, __) => const SizedBox.shrink(),
                        errorWidget: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    // Logo completo, sin padding y sin deformar.
                    Positioned.fill(
                      child: CachedNetworkImage(
                        key: ValueKey<String>(url),
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        imageUrl: url,
                        fit: BoxFit.contain,
                        memCacheWidth: 640,
                        fadeInDuration: const Duration(milliseconds: 180),
                        placeholder: (_, __) => Center(
                          child: Icon(
                            Icons.radio_rounded,
                            size: size * 0.34,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                        errorWidget: (_, __, ___) => monogram,
                      ),
                    ),
                  ],
                )
              : monogram,
        ),
      ),
    );
  }
}

class _PlayerRadioMonogram extends StatelessWidget {
  final String initials;
  final String seed;
  final double size;

  const _PlayerRadioMonogram({
    required this.initials,
    required this.seed,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final base = _stationColor(seed);
    final dark = Color.lerp(base, Colors.black, 0.38)!;
    final fontSize = size * 0.33;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, dark],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -size * 0.22,
            top: -size * 0.26,
            width: size * 0.7,
            height: size * 0.7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Center(
            child: Text(
              initials,
              maxLines: 1,
              style: AppFont.primary(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: -fontSize * 0.04,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Metadatos / estado
// ---------------------------------------------------------------------------

class _StationMetadata extends StatelessWidget {
  final radio_model.Radio radio;
  final bool reduceAnimations;
  final bool centered;

  const _StationMetadata({
    required this.radio,
    required this.reduceAnimations,
    required this.centered,
  });

  @override
  Widget build(BuildContext context) {
    final hasFrequency = radio.frequency.trim().isNotEmpty;
    final hasCategory = (radio.category ?? '').trim().isNotEmpty;

    return SizedBox(
      width: double.infinity,
      child: AnimatedSwitcher(
        duration: reduceAnimations
            ? Duration.zero
            : const Duration(milliseconds: 280),
        reverseDuration: reduceAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.06),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey<String>('radio_meta_${radio.id}'),
          crossAxisAlignment:
              centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Text(
              radio.name,
              textAlign: centered ? TextAlign.center : TextAlign.left,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 27,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.27,
                height: 1.15,
                color: AppTheme.textPrimary(context),
              ),
            ),
            if (hasFrequency || hasCategory) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: centered
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (hasCategory)
                    Flexible(
                      child: Text(
                        radio.category!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                  if (hasCategory && hasFrequency)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: Container(
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          color: AppTheme.textTertiary(context),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  if (hasFrequency)
                    Flexible(
                      child: Text(
                        radio.frequency.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlayerStatus extends StatelessWidget {
  final AudioManagerStatus status;
  final String? errorMessage;
  final bool reduceAnimations;
  final ValueListenable<int> elapsed;

  const _PlayerStatus({
    required this.status,
    required this.errorMessage,
    required this.reduceAnimations,
    required this.elapsed,
  });

  String get _label {
    switch (status) {
      case AudioManagerStatus.loading:
        return 'Conectando…';
      case AudioManagerStatus.playing:
        return 'En vivo';
      case AudioManagerStatus.paused:
        return 'En pausa';
      case AudioManagerStatus.error:
        return errorMessage?.trim().isNotEmpty == true
            ? 'Sin señal · revisá la conexión'
            : 'Sin señal · tocá para reintentar';
      case AudioManagerStatus.initial:
        return 'Preparando señal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = status == AudioManagerStatus.playing;
    final ink = AppTheme.textPrimary(context);
    final textStyle = AppFont.primary(
      fontSize: 13.5,
      fontWeight: FontWeight.w500,
      color: ink,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RadioEqualizer(
            active: active,
            reduceAnimations: reduceAnimations,
            color: ink,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: ValueListenableBuilder<int>(
              valueListenable: elapsed,
              builder: (context, seconds, _) => Text(
                active ? '$_label · ${_formatClock(seconds)}' : _label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioEqualizer extends StatefulWidget {
  final bool active;
  final bool reduceAnimations;
  final Color color;

  const _RadioEqualizer({
    required this.active,
    required this.reduceAnimations,
    required this.color,
  });

  @override
  State<_RadioEqualizer> createState() => _RadioEqualizerState();
}

class _RadioEqualizerState extends State<_RadioEqualizer>
    with SingleTickerProviderStateMixin {
  static const List<double> _delays = [0, 0.2, 0.4, 0.15];

  late final AnimationController _controller;

  bool get _animating => widget.active && !widget.reduceAnimations;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _RadioEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_animating) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _heightFactor(double delay) {
    if (!_animating) return 0.3;
    final phase = ((_controller.value - delay) % 1 + 1) % 1;
    final triangle = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
    return 0.3 + 0.7 * Curves.easeInOut.transform(triangle);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 12,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < _delays.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Container(
                  width: 3,
                  height: 12 * _heightFactor(_delays[i]),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Controles
// ---------------------------------------------------------------------------

class _PlayerTransportBar extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool canSkip;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToggle;

  const _PlayerTransportBar({
    required this.isPlaying,
    required this.isLoading,
    required this.canSkip,
    required this.onPrevious,
    required this.onNext,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppTheme.textPrimary(context);
    final onPrimary = AppTheme.surface1(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _TransportCircleButton(
          icon: Icons.skip_previous_rounded,
          enabled: canSkip,
          onTap: onPrevious,
        ),
        const SizedBox(width: 22),
        _PressScale(
          onTap: isLoading ? null : onToggle,
          child: Container(
            width: 88,
            height: 88,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: Tween<double>(begin: 0.78, end: 1).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: isLoading
                  ? SizedBox(
                      key: const ValueKey<String>('loading'),
                      width: 29,
                      height: 29,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: onPrimary,
                      ),
                    )
                  : Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      key: ValueKey<bool>(isPlaying),
                      size: 38,
                      color: onPrimary,
                    ),
            ),
          ),
        ),
        const SizedBox(width: 22),
        _TransportCircleButton(
          icon: Icons.skip_next_rounded,
          enabled: canSkip,
          onTap: onNext,
        ),
      ],
    );
  }
}

class _TransportCircleButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _TransportCircleButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.36,
      child: _PressScale(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: AppTheme.surface3(context),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 25,
            color: AppTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Temporizador
// ---------------------------------------------------------------------------

class _SleepTimerPanel extends StatelessWidget {
  final int selectedMinutes;
  final ValueListenable<int> remaining;
  final ValueChanged<int> onSelect;

  const _SleepTimerPanel({
    required this.selectedMinutes,
    required this.remaining,
    required this.onSelect,
  });

  static const List<int> _options = [0, 15, 30, 60];

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.textPrimary(context);
    final on = AppTheme.surface1(context);
    const duration = Duration(milliseconds: 200);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(31),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 20, 0),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.timer_outlined, size: 20, color: ink),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Temporizador',
                          style: AppFont.primary(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        ValueListenableBuilder<int>(
                          valueListenable: remaining,
                          builder: (context, seconds, _) => Text(
                            selectedMinutes == 0
                                ? 'Desactivado'
                                : 'Se detiene en ${_formatClock(seconds)}',
                            style: AppFont.primary(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: AppTheme.textTertiary(context),
                            ).copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Row(
              children: [
                for (var i = 0; i < _options.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _PressScale(
                      pressedScale: 0.97,
                      onTap: () => onSelect(_options[i]),
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Curves.ease,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _options[i] == selectedMinutes
                              ? ink
                              : AppTheme.surface1(context),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: AnimatedDefaultTextStyle(
                          duration: duration,
                          style: AppFont.primary(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: _options[i] == selectedMinutes ? on : ink,
                          ),
                          child: Text(
                            _options[i] == 0 ? 'No' : '${_options[i]} min',
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}