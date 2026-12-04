import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/video/presentation/widgets/exo_player_widget.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ════════════════════════════════════════
// CUSTOM VIDEO CONTROLS — Pivote v5.0 Liquid Glass Edition
// ════════════════════════════════════════

class CustomVideoControls extends StatefulWidget {
  final UnifiedVideoController controller;
  final String channelName;
  final VoidCallback? onFullScreenToggle;
  final bool isFullScreen;
  final bool isMuted;
  final VoidCallback? onMuteToggle;
  final VoidCallback? onGoLive;

  const CustomVideoControls({
    super.key,
    required this.controller,
    required this.channelName,
    this.onFullScreenToggle,
    this.isFullScreen = false,
    this.isMuted = false,
    this.onMuteToggle,
    this.onGoLive,
  });

  @override
  State<CustomVideoControls> createState() => _CustomVideoControlsState();
}

class _CustomVideoControlsState extends State<CustomVideoControls>
    with SingleTickerProviderStateMixin {
  bool _showControls = true;
  bool _wasVideoActive = false;
  bool _justSyncedLive = false;
  bool _lastIsPlaying = false;
  bool _lastShowRebuffering = false;
  bool _lastAtLive = false;
  bool _lastMuted = false;

  Timer? _hideTimer;
  Timer? _syncFeedbackTimer;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  static const Duration _inactivityTimeout = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 190),
      vsync: this,
      value: 1.0,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: V5Motion.springOut,
      reverseCurve: Curves.easeInCubic,
    );

    widget.controller.addListener(_videoListener);
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(covariant CustomVideoControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.channelName != widget.channelName) {
      _revealControlsAndScheduleHide();
    }
  }

  void _videoListener() {
    if (!mounted) return;

    final c = widget.controller;
    final isVideoActive = c.isPlaying || c.firstFrameRendered || c.isReady;

    if (isVideoActive && !_wasVideoActive) {
      _wasVideoActive = true;
      _scheduleAutoHide();
    } else if (!isVideoActive) {
      _wasVideoActive = false;
    }

    final showRebuffering =
        c.isBuffering && (c.isReady || c.firstFrameRendered);
    final atLive = _isAtLiveEdge;

    if (_lastIsPlaying != c.isPlaying ||
        _lastShowRebuffering != showRebuffering ||
        _lastAtLive != atLive ||
        _lastMuted != c.isMuted) {
      _lastIsPlaying = c.isPlaying;
      _lastShowRebuffering = showRebuffering;
      _lastAtLive = atLive;
      _lastMuted = c.isMuted;
      setState(() {});
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _syncFeedbackTimer?.cancel();
    _fadeController.dispose();
    widget.controller.removeListener(_videoListener);
    super.dispose();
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
      setState(() {
        _showControls = true;
      });
      _fadeController.forward();
    }
    _scheduleAutoHide();
  }

  void _hideControlsNow() {
    _hideTimer?.cancel();
    if (_showControls) {
      setState(() {
        _showControls = false;
      });
      _fadeController.reverse();
    }
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();

    _hideTimer = Timer(_inactivityTimeout, () {
      if (!mounted) return;
      final isVideoActive = widget.controller.isPlaying ||
          widget.controller.firstFrameRendered ||
          widget.controller.isReady;
      if (isVideoActive && _showControls) {
        setState(() {
          _showControls = false;
        });
        _fadeController.reverse();
      }
    });
  }

  void _onControlInteraction() {
    _revealControlsAndScheduleHide();
  }

  bool get _isAtLiveEdge {
    if (_justSyncedLive) return true;
    final c = widget.controller;
    if (!c.isPlaying && !c.firstFrameRendered) return false;
    final lag = c.buffered - c.position;
    if (lag.inSeconds > 14) return false;
    return c.isPlaying;
  }

  void _handleGoLiveTap() {
    _onControlInteraction();
    HapticFeedback.lightImpact();
    if (widget.onGoLive != null) {
      widget.onGoLive!();
    } else {
      unawaited(widget.controller.seekToLiveEdge());
      if (!widget.controller.isPlaying) {
        unawaited(widget.controller.play());
      }
    }
    _syncFeedbackTimer?.cancel();
    setState(() => _justSyncedLive = true);
    _syncFeedbackTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _justSyncedLive = false);
    });
  }

  void _handlePlayPauseTap() {
    _onControlInteraction();
    HapticFeedback.mediumImpact();
    unawaited(widget.controller.togglePlayPause());
  }

  @override
  Widget build(BuildContext context) {
    final bool showRebuffering = widget.controller.isBuffering &&
        (widget.controller.isReady || widget.controller.firstFrameRendered);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      child: ColoredBox(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showRebuffering)
              const Center(
                child: IgnorePointer(
                  child: PivoteLoader(
                    size: 38,
                    strokeWidth: 3.5,
                    color: V5Colors.violet400,
                  ),
                ),
              ),
            AnimatedBuilder(
              animation: _fadeAnimation,
              builder: (context, _) {
                final t = _fadeAnimation.value.clamp(0.0, 1.0);
                if (t <= 0.001 && !_showControls) {
                  return const SizedBox.shrink();
                }
                final reduce =
                    MediaQuery.maybeOf(context)?.disableAnimations ?? false;
                final edgeShift = reduce ? 0.0 : (1.0 - t) * 6.0;
                return Opacity(
                  opacity: t,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: _buildControls(edgeShift),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls(double edgeShift) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.76),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.84),
          ],
          stops: const [0.0, 0.28, 0.68, 1.0],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Transform.translate(
            offset: Offset(0, -edgeShift),
            child: _buildHeader(),
          ),
          Transform.translate(
            offset: Offset(0, edgeShift),
            child: _buildBottomControls(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: widget.isFullScreen ? 16 : 14,
          vertical: widget.isFullScreen ? 12 : 10,
        ),
        child: Row(
          children: [
            if (widget.isFullScreen && widget.onFullScreenToggle != null) ...[
              LiquidGlassIconButton(
                size: 38,
                forceDarkGlass: true,
                enableHaptics: false,
                tooltip: 'Salir de pantalla completa',
                onTap: () {
                  _onControlInteraction();
                  HapticFeedback.lightImpact();
                  widget.onFullScreenToggle!();
                },
                customIcon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                widget.channelName,
                style: V5Typography.sans(
                  fontSize: widget.isFullScreen ? 16.5 : 14.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ).copyWith(
                  shadows: const [
                    Shadow(
                      color: Color(0x99000000),
                      blurRadius: 8,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    final atLive = _isAtLiveEdge;
    final dotColor = atLive ? AppColors.live : V5Colors.amber400;
    final isPlaying = widget.controller.isPlaying;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.isFullScreen ? 16 : 14,
          8,
          widget.isFullScreen ? 16 : 14,
          widget.isFullScreen ? 14 : 12,
        ),
        child: Row(
          children: [
            // Play / Pause circular Liquid Glass
            LiquidGlassIconButton(
              size: 40,
              forceDarkGlass: true,
              enableHaptics: false,
              tooltip: isPlaying ? 'Pausar' : 'Reproducir',
              onTap: _handlePlayPauseTap,
              customIcon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                switchInCurve: AppAnimations.appleSpringEase,
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey<bool>(isPlaying),
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Audio / Mute circular Liquid Glass
            LiquidGlassIconButton(
              size: 40,
              forceDarkGlass: true,
              danger: widget.isMuted,
              enableHaptics: false,
              tooltip: widget.isMuted ? 'Activar audio' : 'Silenciar',
              onTap: () {
                _onControlInteraction();
                HapticFeedback.mediumImpact();
                widget.onMuteToggle?.call();
              },
              customIcon: SvgPicture.asset(
                widget.isMuted
                    ? 'assets/icons/volume_off_16.svg'
                    : 'assets/icons/volume_16.svg',
                colorFilter: ColorFilter.mode(
                  widget.isMuted ? const Color(0xFFFF8591) : Colors.white,
                  BlendMode.srcIn,
                ),
                width: 17.5,
                height: 17.5,
              ),
            ),

            const Spacer(),

            // Píldora interactiva EN VIVO (cápsula Liquid Glass) junto a Pantalla Completa
            LiquidGlassPillButton(
              height: 40,
              forceDarkGlass: true,
              enableHaptics: false,
              active: atLive,
              tintColor: atLive ? AppColors.live : null,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              tooltip: 'Sincronizar en vivo',
              onTap: _handleGoLiveTap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.80),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6.5),
                  Text(
                    'EN VIVO',
                    style: V5Typography.mono(
                      fontSize: 10.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.65,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),

            if (widget.onFullScreenToggle != null) ...[
              const SizedBox(width: 8),
              LiquidGlassIconButton(
                size: 40,
                forceDarkGlass: true,
                enableHaptics: false,
                tooltip: widget.isFullScreen
                    ? 'Salir de pantalla completa'
                    : 'Pantalla completa',
                onTap: () {
                  _onControlInteraction();
                  HapticFeedback.mediumImpact();
                  widget.onFullScreenToggle!();
                },
                customIcon: SvgPicture.asset(
                  widget.isFullScreen
                      ? 'assets/icons/player/salir-pantalla-completa.svg'
                      : 'assets/icons/player/pantalla-completa.svg',
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
                  ),
                  width: 17,
                  height: 17,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
