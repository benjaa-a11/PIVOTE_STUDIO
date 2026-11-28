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
// SERVER INFO MODEL
// ════════════════════════════════════════

enum ServerType { hls, dash, flv, youtube, web, unknown }

class ServerInfo {
  final int index;
  final String label;
  final ServerType type;

  const ServerInfo({
    required this.index,
    required this.label,
    required this.type,
  });

  String get typeLabel {
    switch (type) {
      case ServerType.hls:
        return 'HLS';
      case ServerType.dash:
        return 'DASH';
      case ServerType.flv:
        return 'FLV';
      case ServerType.youtube:
        return 'YT';
      case ServerType.web:
        return 'WEB';
      case ServerType.unknown:
        return 'AUTO';
    }
  }

  Color typeColor(BuildContext context) {
    switch (type) {
      case ServerType.hls:
        return V5Colors.emerald400;
      case ServerType.dash:
        return V5Colors.violet400;
      case ServerType.flv:
        return V5Colors.violet300;
      case ServerType.youtube:
        return AppColors.live;
      case ServerType.web:
        return V5Colors.amber400;
      case ServerType.unknown:
        return V5Colors.violet300;
    }
  }
}

// ════════════════════════════════════════
// CUSTOM VIDEO CONTROLS — Pivote v5.0 Pro Edition
// ════════════════════════════════════════

class CustomVideoControls extends StatefulWidget {
  final UnifiedVideoController controller;
  final String channelName;
  final VoidCallback? onFullScreenToggle;
  final bool isFullScreen;
  final String aspectRatioLabel;
  final VoidCallback? onAspectRatioChange;
  final bool isMuted;
  final VoidCallback? onMuteToggle;
  final int currentServer;
  final int totalServers;
  final List<ServerInfo>? serverList;
  final ValueChanged<int>? onServerSelect;

  const CustomVideoControls({
    super.key,
    required this.controller,
    required this.channelName,
    this.onFullScreenToggle,
    this.isFullScreen = false,
    this.aspectRatioLabel = 'Auto',
    this.onAspectRatioChange,
    this.isMuted = false,
    this.onMuteToggle,
    this.currentServer = 1,
    this.totalServers = 1,
    this.serverList,
    this.onServerSelect,
  });

  @override
  State<CustomVideoControls> createState() => _CustomVideoControlsState();
}

class _CustomVideoControlsState extends State<CustomVideoControls>
    with SingleTickerProviderStateMixin {
  bool _showControls = true;
  bool _wasVideoActive = false;

  Timer? _hideTimer;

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
    if (oldWidget.channelName != widget.channelName ||
        oldWidget.currentServer != widget.currentServer) {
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
    final isPlaying = widget.controller.isPlaying ||
        widget.controller.firstFrameRendered ||
        widget.controller.isReady;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: widget.isFullScreen ? 10 : 10,
        ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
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
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7.5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: BoxDecoration(
                                color: isPlaying
                                    ? V5Colors.emerald400
                                    : AppColors.live,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (isPlaying
                                            ? V5Colors.emerald400
                                            : AppColors.live)
                                        .withValues(alpha: 0.65),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 5.5),
                            Text(
                              'EN VIVO',
                              style: V5Typography.mono(
                                fontWeight: FontWeight.w600,
                                fontSize: 9.5,
                                color: Colors.white,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.totalServers > 1 && widget.onServerSelect != null)
              _buildGlassButton(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                onTap: () {
                  _onControlInteraction();
                  HapticFeedback.selectionClick();
                  final nextIdx = widget.currentServer % widget.totalServers;
                  widget.onServerSelect!(nextIdx);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.dns_outlined,
                      size: 13.5,
                      color: V5Colors.violet300,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Opción ${widget.currentServer}/${widget.totalServers}',
                      style: V5Typography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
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
            if (widget.isFullScreen && widget.onAspectRatioChange != null) ...[
              _buildGlassButton(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onTap: () {
                  _onControlInteraction();
                  HapticFeedback.selectionClick();
                  widget.onAspectRatioChange!();
                },
                child: Text(
                  widget.aspectRatioLabel,
                  style: V5Typography.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (widget.onFullScreenToggle != null)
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
        ),
      ),
    );
  }

  Widget _buildGlassButton({
    required VoidCallback onTap,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(9.5),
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
              color: Colors.white.withValues(alpha: 0.18),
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
