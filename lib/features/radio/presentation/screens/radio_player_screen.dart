import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';

class RadioPlayerScreen extends StatefulWidget {
  final radio_model.Radio radio;

  const RadioPlayerScreen({
    super.key,
    required this.radio,
  });

  @override
  State<RadioPlayerScreen> createState() => _RadioPlayerScreenState();
}

class _RadioPlayerScreenState extends State<RadioPlayerScreen> {
  AudioManager? _audioManager;
  int _slideDirection = 1;
  double _dragOffsetX = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();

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
    unawaited(_audioManager?.stop() ?? Future.value());
    super.dispose();
  }

  void _goToAdjacentRadio(
    RadioProvider provider,
    AudioManager audioManager,
    bool next,
  ) {
    final radios = provider.radios;
    if (radios.length <= 1) return;

    final currentId = audioManager.currentRadio?.id ?? widget.radio.id;
    final currentIndex = radios.indexWhere((radio) => radio.id == currentId);
    if (currentIndex == -1) return;

    var nextIndex = next ? currentIndex + 1 : currentIndex - 1;
    if (nextIndex >= radios.length) nextIndex = 0;
    if (nextIndex < 0) nextIndex = radios.length - 1;

    setState(() {
      _slideDirection = next ? 1 : -1;
      _dragOffsetX = 0;
      _isDragging = false;
    });
    unawaited(HapticFeedback.selectionClick());
    unawaited(audioManager.playRadio(radios[nextIndex]));
  }

  void _handleDragUpdate(DragUpdateDetails details, bool canSkip) {
    if (!canSkip) return;
    setState(() {
      _isDragging = true;
      _dragOffsetX = (_dragOffsetX + details.delta.dx * 0.45).clamp(-44.0, 44.0);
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
    final reduceAnimations = context.select<ThemeProvider, bool>(
      (provider) => provider.reduceAnimations,
    );

    final isPlaying = audioState.status == AudioManagerStatus.playing;
    final isLoading = audioState.status == AudioManagerStatus.loading;
    final canSkip = radios.length > 1;
    final topInset = MediaQuery.paddingOf(context).top;
    final heroHeight = topInset + 136;
    final sheetTop = heroHeight - 50;
    final screenSize = MediaQuery.sizeOf(context);
    final isLandscape = screenSize.width > screenSize.height &&
        screenSize.width >= 600;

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
              onFavorite: () {
                unawaited(HapticFeedback.selectionClick());
                radioProvider.toggleFavorite(activeRadio);
              },
            ),
          ),
          Positioned.fill(
            top: sheetTop,
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.surface1(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(46),
                ),
              ),
              child: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxContentWidth = isLandscape ? 820.0 : 520.0;
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: maxContentWidth,
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 14, 24, 26),
                            child: isLandscape
                                ? _buildLandscapeContent(
                                    context: context,
                                    radio: activeRadio,
                                    isPlaying: isPlaying,
                                    isLoading: isLoading,
                                    canSkip: canSkip,
                                    reduceAnimations: reduceAnimations,
                                    slideDirection: _slideDirection,
                                    audioManager: audioManager,
                                    radioProvider: radioProvider,
                                    errorMessage: audioState.errorMessage,
                                  )
                                : _buildPortraitContent(
                                    context: context,
                                    radio: activeRadio,
                                    isPlaying: isPlaying,
                                    isLoading: isLoading,
                                    canSkip: canSkip,
                                    reduceAnimations: reduceAnimations,
                                    slideDirection: _slideDirection,
                                    audioManager: audioManager,
                                    radioProvider: radioProvider,
                                    errorMessage: audioState.errorMessage,
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitContent({
    required BuildContext context,
    required radio_model.Radio radio,
    required bool isPlaying,
    required bool isLoading,
    required bool canSkip,
    required bool reduceAnimations,
    required int slideDirection,
    required AudioManager audioManager,
    required RadioProvider radioProvider,
    required String? errorMessage,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final artworkSize = math.min(236.0, (screenWidth - 48) * 0.66).toDouble();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: artworkSize + 22,
          child: _ArtworkGestureStage(
            radio: radio,
            size: artworkSize,
            isActive: isPlaying || isLoading,
            slideDirection: slideDirection,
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
          ),
        ),
        const SizedBox(height: 18),
        _StationMetadata(
          radio: radio,
          reduceAnimations: reduceAnimations,
          centered: true,
        ),
        const SizedBox(height: 10),
        _PlayerStatus(
          status: audioManager.status,
          errorMessage: errorMessage,
          reduceAnimations: reduceAnimations,
        ),
        const SizedBox(height: 25),
        _PlayerTransportBar(
          isPlaying: isPlaying,
          isLoading: isLoading,
          canSkip: canSkip,
          reduceAnimations: reduceAnimations,
          onPrevious: () =>
              _goToAdjacentRadio(radioProvider, audioManager, false),
          onNext: () =>
              _goToAdjacentRadio(radioProvider, audioManager, true),
          onToggle: () => _togglePlayback(audioManager, radio),
        ),
        const SizedBox(height: 24),
        const _SleepTimerPanel(),
        const SizedBox(height: 8),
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
    required int slideDirection,
    required AudioManager audioManager,
    required RadioProvider radioProvider,
    required String? errorMessage,
  }) {
    final availableHeight = MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).vertical;
    final artworkSize = math.min(224.0, availableHeight * 0.57).toDouble();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: SizedBox(
            height: artworkSize + 24,
            child: _ArtworkGestureStage(
              radio: radio,
              size: artworkSize,
              isActive: isPlaying || isLoading,
              slideDirection: slideDirection,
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
            ),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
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
                status: audioManager.status,
                errorMessage: errorMessage,
                reduceAnimations: reduceAnimations,
              ),
              const SizedBox(height: 20),
              _PlayerTransportBar(
                isPlaying: isPlaying,
                isLoading: isLoading,
                canSkip: canSkip,
                reduceAnimations: reduceAnimations,
                onPrevious: () =>
                    _goToAdjacentRadio(radioProvider, audioManager, false),
                onNext: () =>
                    _goToAdjacentRadio(radioProvider, audioManager, true),
                onToggle: () => _togglePlayback(audioManager, radio),
              ),
              const SizedBox(height: 20),
              const _SleepTimerPanel(),
            ],
          ),
        ),
      ],
    );
  }

  void _togglePlayback(
    AudioManager audioManager,
    radio_model.Radio radio,
  ) {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(audioManager.playRadio(radio));
  }
}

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
      child: Container(
        color: AppTheme.surface4(context),
        child: Stack(
          children: [
            Positioned(
              left: -78,
              top: topInset + 68,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  color: AppTheme.surface3(context),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              right: -70,
              top: topInset + 82,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  color: AppTheme.border(context).withValues(alpha: 0.42),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              left: 20,
              top: topInset + 21,
              child: _HeaderActionButton(
                icon: Icons.arrow_back_ios_new_rounded,
                tooltip: 'Volver a emisoras',
                onTap: onBack,
              ),
            ),
            Positioned(
              right: 20,
              top: topInset + 21,
              child: _HeaderActionButton(
                icon: isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                tooltip: isFavorite
                    ? 'Quitar de favoritas'
                    : 'Agregar a favoritas',
                iconColor: isFavorite
                    ? AppTheme.textPrimary(context)
                    : AppTheme.textPrimary(context),
                onTap: onFavorite,
              ),
            ),
            Positioned(
              left: 76,
              right: 76,
              top: topInset + 39,
              child: Text(
                'Reproduciendo',
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppFont.primary(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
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
  final String tooltip;
  final Color? iconColor;
  final VoidCallback onTap;

  const _HeaderActionButton({
    required this.icon,
    required this.tooltip,
    this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppTheme.surface1(context),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(
              icon,
              size: 21,
              color: iconColor ?? AppTheme.textPrimary(context),
            ),
          ),
        ),
      ),
    );
  }
}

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
          duration: isDragging
              ? Duration.zero
              : (reduceAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 260)),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(dragOffsetX, 0, 0),
          child: AnimatedScale(
            scale: reduceAnimations ? 1 : (isActive ? 1 : 0.93),
            duration: reduceAnimations
                ? Duration.zero
                : const Duration(milliseconds: 360),
            curve: Curves.easeOutBack,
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
                  child.key == ValueKey<String>('radio_art_' + radio.id);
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
                    scale: Tween<double>(begin: 0.94, end: 1).animate(
                      animation,
                    ),
                    child: child,
                  ),
                ),
              );
            },
              child: _PlayerRadioArtwork(
                key: ValueKey<String>('radio_art_' + radio.id),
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
    final length = math.min(2, words.first.length).toInt();
    return words.first.substring(0, length).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = radio.logoUrl.trim().startsWith('http');
    final radius = (size * 0.18).clamp(34.0, 42.0).toDouble();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: AppTheme.isDark(context) ? 0.26 : 0.10,
            ),
            blurRadius: 25,
            spreadRadius: -5,
            offset: const Offset(0, 13),
          ),
        ],
      ),
      child: Hero(
        tag: 'radio_tile_logo_' + radio.id,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: size,
            height: size,
            child: hasLogo
                ? Container(
                    color: Colors.white,
                    padding: EdgeInsets.all(size * 0.10),
                    child: CachedNetworkImage(
                      key: ValueKey<String>(radio.logoUrl),
                      cacheManager: ImageCacheHelper.logoCacheManager,
                      imageUrl: radio.logoUrl,
                      fit: BoxFit.contain,
                      memCacheWidth: 640,
                      memCacheHeight: 640,
                      fadeInDuration: const Duration(milliseconds: 180),
                      placeholder: (_, __) => Center(
                        child: Icon(
                          Icons.radio_rounded,
                          size: size * 0.34,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                      errorWidget: (_, __, ___) => _PlayerRadioMonogram(
                        initials: _initials,
                      ),
                    ),
                  )
                : _PlayerRadioMonogram(initials: _initials),
          ),
        ),
      ),
    );
  }
}

class _PlayerRadioMonogram extends StatelessWidget {
  final String initials;

  const _PlayerRadioMonogram({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.surface4(context),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: AppFont.primary(
          fontSize: 78,
          fontWeight: FontWeight.w800,
          letterSpacing: -3,
          color: AppTheme.textPrimary(context),
        ),
      ),
    );
  }
}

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
          key: ValueKey<String>('radio_meta_' + radio.id),
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Text(
              radio.name,
              textAlign: centered ? TextAlign.center : TextAlign.left,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.55,
                height: 1.12,
                color: AppTheme.textPrimary(context),
              ),
            ),
            if (hasFrequency || hasCategory) ...[
              const SizedBox(height: 5),
              Row(
                mainAxisAlignment:
                    centered ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  if (hasCategory)
                    Flexible(
                      child: Text(
                        radio.category!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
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
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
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

  const _PlayerStatus({
    required this.status,
    required this.errorMessage,
    required this.reduceAnimations,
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == AudioManagerStatus.loading)
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: AppTheme.textPrimary(context),
              ),
            )
          else
            _RadioEqualizer(
              active: active,
              reduceAnimations: reduceAnimations,
              color: AppTheme.textPrimary(context),
            ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              _label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary(context),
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
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _RadioEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.active && !widget.reduceAnimations) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else if (_controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.45;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 13,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final value = widget.active && !widget.reduceAnimations
              ? _controller.value
              : 0.45;

          Widget bar(double phase) {
            final height = widget.active
                ? 3.5 + 8.5 * (0.5 + 0.5 * math.sin((value + phase) * math.pi * 2))
                : 4.0;
            return Container(
              width: 2.5,
              height: height,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              bar(0),
              const SizedBox(width: 2),
              bar(0.25),
              const SizedBox(width: 2),
              bar(0.5),
              const SizedBox(width: 2),
              bar(0.75),
            ],
          );
        },
      ),
    );
  }
}

class _PlayerTransportBar extends StatelessWidget {
  final bool isPlaying;
  final bool isLoading;
  final bool canSkip;
  final bool reduceAnimations;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToggle;

  const _PlayerTransportBar({
    required this.isPlaying,
    required this.isLoading,
    required this.canSkip,
    required this.reduceAnimations,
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
        Material(
          color: primary,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: isLoading ? null : onToggle,
            child: AnimatedContainer(
              duration:
                  reduceAnimations ? Duration.zero : AppMotion.normal,
              curve: AppMotion.springBouncy,
              width: 88,
              height: 88,
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: reduceAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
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
      child: Material(
        color: AppTheme.surface3(context),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 60,
            height: 60,
            child: Icon(
              icon,
              size: 25,
              color: AppTheme.textPrimary(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepTimerPanel extends StatelessWidget {
  const _SleepTimerPanel();

  @override
  Widget build(BuildContext context) {
    final options = <String>['No', '15 min', '30 min', '60 min'];

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(31),
      ),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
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
                  child: Icon(
                    Icons.timer_outlined,
                    size: 20,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Temporizador',
                        style: AppFont.primary(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Desactivado',
                        style: AppFont.primary(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          IgnorePointer(
            child: Row(
              children: [
                for (var index = 0; index < options.length; index++) ...[
                  if (index > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: index == 0
                            ? AppTheme.textPrimary(context)
                            : AppTheme.surface1(context),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        options[index],
                        style: AppFont.primary(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: index == 0
                              ? AppTheme.surface1(context)
                              : AppTheme.textSecondary(context),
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
