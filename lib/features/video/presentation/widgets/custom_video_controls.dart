import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/video/presentation/widgets/exo_player_widget.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

// ════════════════════════════════════════
// CUSTOM VIDEO CONTROLS — Pivote v5.0 Pro Edition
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

  Timer? _hideTimer;
  Timer? _syncFeedbackTimer;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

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
      curve: V5Motion.springOut,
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

    final isVideoActive = widget.controller.isPlaying ||
        widget.controller.firstFrameRendered ||
        widget.controller.isReady;

    if (isVideoActive && !_wasVideoActive) {
      _wasVideoActive = true;
      _scheduleAutoHide();
    } else if (!isVideoActive) {
      _wasVideoActive = false;
    }

    setState(() {});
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
            FadeTransition(
              opacity: _fadeAnimation,
              child: IgnorePointer(
                ignoring: !_showControls,
                child: _buildControls(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    return DecoratedBox(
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
          stops: const [0.0, 0.28, 0.70, 1.0],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildHeader(),
          _buildBottomControls(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            if (widget.isFullScreen && widget.onFullScreenToggle != null) ...[
              _buildGlassButton(
                onTap: () {
                  _onControlInteraction();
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
              child: Text(
                widget.channelName,
                style: V5Typography.sans(
                  fontSize: widget.isFullScreen ? 16.5 : 14.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.3,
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

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Row(
          children: [
            _buildGlassButton(
              onTap: () {
                _onControlInteraction();
                HapticFeedback.mediumImpact();
                widget.onMuteToggle?.call();
              },
              child: SvgPicture.asset(
                widget.isMuted
                    ? 'assets/icons/volume_off_16.svg'
                    : 'assets/icons/volume_16.svg',
                colorFilter: const ColorFilter.mode(
                  Colors.white,
                  BlendMode.srcIn,
                ),
                width: 17.5,
                height: 17.5,
              ),
            ),
            const Spacer(),
            // Botón interactivo EN VIVO: a la izquierda de pantalla completa (en vertical y horizontal)
            _buildGlassButton(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8.5),
              borderColor: atLive
                  ? AppColors.live.withValues(alpha: 0.42)
                  : Colors.white.withValues(alpha: 0.22),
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
                          color: dotColor.withValues(alpha: 0.72),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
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
              _buildGlassButton(
                onTap: () {
                  _onControlInteraction();
                  HapticFeedback.mediumImpact();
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
                  width: 17.5,
                  height: 17.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGlassButton({
    required VoidCallback onTap,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(9.5),
    Color? borderColor,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Material(
          color: const Color(0xA80B0B10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: borderColor ?? Colors.white.withValues(alpha: 0.18),
              width: 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: padding,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
