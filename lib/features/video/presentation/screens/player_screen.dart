import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/profile/presentation/screens/diagnostics_screen.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/epg_service.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/widgets/channel_card.dart';
import 'package:pivote/features/video/presentation/widgets/video_player_widget.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Pantalla de Reproducción en Vivo — **Pivote v5.0**.
///
/// Renueva colores, tipografía `Inter` + `JetBrains Mono`, atmósfera violeta
/// superior, tarjetas obsidiana-cristal y hoja de reporte moderna, preservando
/// intacta la posición fija del `VideoPlayerWidget` (`_videoPlayerKey`) para
/// rotaciones instantáneas sin desmontar la superficie nativa de ExoPlayer.
class PlayerScreen extends StatefulWidget {
  final Channel channel;

  const PlayerScreen({
    super.key,
    required this.channel,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final GlobalKey _videoPlayerKey = GlobalKey();
  final ScrollController _detailsScrollController = ScrollController();

  late Channel _currentChannel;
  int _selectedCameraId = -1;

  // Programación (EPG)
  bool _isLoadingGuide = false;
  String? _guideError;
  List<ChannelProgramSlot> _guideSlots = const [];
  Timer? _postOpenTimer;
  ChannelProvider? _channelProviderRef;
  String? _cachedRelatedForId;
  List<Channel> _cachedRelatedChannels = const [];
  bool _didChangeSystemOrientation = false;

  @override
  void initState() {
    super.initState();
    _currentChannel = widget.channel;

    // Diferir I/O, métricas y EPG hasta que termine la transición de ruta (~220ms)
    // para que la pantalla del reproductor abra a 120 fps sin tirones.
    _postOpenTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      try {
        final cp = _channelProviderRef ?? context.read<ChannelProvider>();
        unawaited(cp.recordView(_currentChannel, notify: false));
        context.read<AppActivityService>().trackChannelWatch();
      } catch (e) {
        debugPrint('Error tracking channel watch: $e');
      }
      if ((_currentChannel.guid ?? '').trim().isNotEmpty) {
        unawaited(_loadGuide());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _channelProviderRef ??= Provider.of<ChannelProvider>(context, listen: false);
  }

  @override
  void dispose() {
    _postOpenTimer?.cancel();
    _detailsScrollController.dispose();

    final cp = _channelProviderRef;
    if (cp != null) {
      scheduleMicrotask(cp.notifyPendingResort);
    }

    final restoreUiMode = _didChangeSystemOrientation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      if (restoreUiMode) {
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      }
    });
    super.dispose();
  }

  void _switchChannel(Channel channel) {
    if (_currentChannel.id == channel.id) return;
    HapticFeedback.mediumImpact();
    try {
      unawaited(
        Provider.of<ChannelProvider>(context, listen: false)
            .recordView(channel, notify: false),
      );
      unawaited(
        Provider.of<AppActivityService>(context, listen: false)
            .trackChannelWatch(),
      );
    } catch (e) {
      debugPrint('Error tracking channel switch: $e');
    }
    setState(() {
      _currentChannel = channel;
      _selectedCameraId = -1;
      _guideSlots = const [];
      _guideError = null;
      _cachedRelatedForId = null;
    });
    if (_detailsScrollController.hasClients) {
      unawaited(
        _detailsScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: V5Motion.springOut,
        ),
      );
    }
    if ((_currentChannel.guid ?? '').trim().isNotEmpty) {
      _loadGuide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PopScope(
      canPop: !isLandscape,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && isLandscape) {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
          ]);
          SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: SystemUiOverlay.values,
          );
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              isDark || isLandscape ? Brightness.light : Brightness.dark,
          statusBarBrightness:
              isDark || isLandscape ? Brightness.dark : Brightness.light,
          systemNavigationBarColor:
              isLandscape ? Colors.black : AppTheme.bg(context),
          systemNavigationBarIconBrightness:
              isDark || isLandscape ? Brightness.light : Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: isLandscape ? Colors.black : AppTheme.bg(context),
          // Estructura constante del árbol para que _videoPlayerKey jamás se reparente al rotar
          body: PivoteAmbientBackdrop(
            child: Column(
              children: [
                // Barra superior (solo en vertical)
                if (!isLandscape)
                  SafeArea(
                    bottom: false,
                    child: _buildHeader(context, isDark),
                  ),

                // Video Player Viewport — posición FIJA en el árbol para que NUNCA se desmonte al rotar
                if (isLandscape)
                  Expanded(
                    child: Container(
                      color: Colors.black,
                      child: VideoPlayerWidget(
                        key: _videoPlayerKey,
                        channel: _currentChannel,
                      ),
                    ),
                  )
                else
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black,
                        border: Border(
                          top: BorderSide(
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.08)
                                : AppTheme.border(context),
                          ),
                          bottom: BorderSide(
                            color: isDark
                                ? V5Colors.violet400.withValues(alpha: 0.22)
                                : AppTheme.border(context),
                          ),
                        ),
                      ),
                      child: VideoPlayerWidget(
                        key: _videoPlayerKey,
                        channel: _currentChannel,
                      ),
                    ),
                  ),

                // Contenido desplazable inferior (solo en vertical)
                if (!isLandscape)
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _detailsScrollController,
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 36),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildChannelIdentityCard(context, isDark),
                          _buildChannelActions(context, isDark),
                          _buildChannelInfo(context, isDark),
                          _buildRelatedChannelsGrid(context, isDark),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _enterFullScreen() {
    _didChangeSystemOrientation = true;
    HapticFeedback.mediumImpact();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    final horizontalPad = AppResponsive.horizontalPadding(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 10),
      child: Row(
        children: [
          LiquidGlassIconButton(
            size: 42,
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: 17,
            tooltip: 'Volver',
            onTap: () => Navigator.pop(context),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.055)
                  : AppTheme.surface1(context).withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.10)
                    : AppTheme.border(context),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: BoxDecoration(
                    color: AppColors.live,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.live.withValues(alpha: 0.72),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6.5),
                Text(
                  'SEÑAL EN DIRECTO',
                  style: AppFont.mono(
                    fontSize: 9.8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.55,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          LiquidGlassIconButton(
            size: 42,
            icon: Icons.speed_rounded,
            iconSize: 19,
            tooltip: 'Diagnóstico de señal',
            onTap: () {
              unawaited(HapticFeedback.lightImpact());
              Navigator.push(
                context,
                AppAnimations.createRoute(const DiagnosticsScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildChannelIdentityCard(BuildContext context, bool isDark) {
    final primaryColor = AppTheme.accent(context);
    final logoUrl = _currentChannel.getLogoUrl(isDark);
    final horizontalPad = AppResponsive.horizontalPadding(context);
    final isEvent =
        _currentChannel.type == 'evento' || _currentChannel.evento != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 12),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0E0E14) : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.10)
                : AppTheme.border(context),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.05),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF15151E) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.11)
                      : AppTheme.border(context),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Hero(
                    tag: 'channel_logo_${_currentChannel.id}',
                    child: logoUrl.isNotEmpty
                        ? CachedNetworkImage(
                            key: ValueKey<String>(logoUrl),
                            cacheManager: ImageCacheHelper.logoCacheManager,
                            imageUrl: logoUrl,
                            fit: BoxFit.contain,
                            memCacheWidth: 160,
                            errorWidget: (context, error, stackTrace) => Icon(
                              Icons.tv_rounded,
                              size: 28,
                              color: primaryColor,
                            ),
                          )
                        : Icon(
                            Icons.tv_rounded,
                            size: 28,
                            color: primaryColor,
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _currentChannel.name,
                    style: AppFont.primary(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.45,
                      height: 1.2,
                      color: isEvent
                          ? (isDark ? V5Colors.violet300 : primaryColor)
                          : AppTheme.textPrimary(context),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? V5Colors.violet500.withValues(alpha: 0.16)
                              : primaryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? V5Colors.violet400.withValues(alpha: 0.28)
                                : primaryColor.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Text(
                          _currentChannel.category.toUpperCase(),
                          style: AppFont.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isDark ? V5Colors.violet200 : primaryColor,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      if (_currentChannel.quality != null &&
                          _currentChannel.quality!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.5,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF171721)
                                : AppTheme.surface2(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? V5Colors.white.withValues(alpha: 0.10)
                                  : AppTheme.border(context),
                            ),
                          ),
                          child: Text(
                            _currentChannel.quality!,
                            style: AppFont.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelActions(BuildContext context, bool isDark) {
    final horizontalPad = AppResponsive.horizontalPadding(context);
    final accent = isDark ? V5Colors.violet300 : AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    const favTint = Color(0xFFF43F5E);

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 10),
      child: Row(
        children: [
          Expanded(
            child: Consumer<FavoritesProvider>(
              builder: (context, favoritesProvider, _) {
                final isFavorite =
                    favoritesProvider.isFavorite(_currentChannel.id);
                return _actionButton(
                  context: context,
                  isDark: isDark,
                  icon: isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: isFavorite ? 'Guardado' : 'Favorito',
                  accent: isFavorite ? const Color(0xFFFB7185) : accent,
                  tintColor: isFavorite ? favTint : null,
                  highlighted: isFavorite,
                  onTap: () {
                    unawaited(HapticFeedback.lightImpact());
                    unawaited(
                      favoritesProvider.toggleFavorite(_currentChannel),
                    );
                    V5Toast.show(
                      context,
                      isFavorite
                          ? 'Quitado de tus canales favoritos.'
                          : 'Guardado en tus canales favoritos.',
                      type:
                          isFavorite ? V5ToastType.info : V5ToastType.success,
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _actionButton(
              context: context,
              isDark: isDark,
              icon: Icons.open_in_full_rounded,
              label: 'Expandir',
              accent: accent,
              highlighted: true,
              onTap: _enterFullScreen,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _actionButton(
              context: context,
              isDark: isDark,
              icon: Icons.flag_outlined,
              label: 'Reportar',
              accent: danger,
              onTap: () {
                unawaited(HapticFeedback.lightImpact());
                _showReportModal(context);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required String label,
    required Color accent,
    Color? tintColor,
    bool highlighted = false,
    required VoidCallback onTap,
  }) {
    return LiquidGlassPillButton(
      height: 44,
      active: highlighted,
      tintColor: tintColor ?? (highlighted ? accent : null),
      enableHaptics: false,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: accent, size: 16.5),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 12.4,
                fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: -0.15,
                color: highlighted
                    ? (isDark ? V5Colors.white : accent)
                    : AppTheme.textPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showReportModal(BuildContext context) {
    showV5BottomSheet<void>(
      context: context,
      builder: (_) => _ReportModalSheet(
        channelName: _currentChannel.name,
        onSubmit: (reason) {
          if (!mounted) return;
          V5Toast.show(
            context,
            'Reporte enviado ($reason). Revisaremos la señal de inmediato.',
            type: V5ToastType.success,
          );
        },
      ),
    );
  }

  Widget _buildChannelInfo(BuildContext context, bool isDark) {
    if (_currentChannel.type == 'evento' || _currentChannel.evento != null) {
      return _buildEventCameras(context, isDark);
    }

    final horizontalPad = AppResponsive.horizontalPadding(context);
    final hasDesc = _currentChannel.description.trim().isNotEmpty;
    final hasGuid = (_currentChannel.guid ?? '').trim().isNotEmpty;

    if (!hasDesc && !hasGuid) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasDesc) ...[
            Text(
              _currentChannel.description,
              style: AppFont.primary(
                height: 1.52,
                fontSize: 13.5,
                color: AppTheme.textSecondary(context),
              ),
            ),
            if (hasGuid) const SizedBox(height: 14),
          ],
          if (hasGuid) _buildProgramGuideSection(context, isDark),
        ],
      ),
    );
  }

  Widget _buildProgramGuideSection(BuildContext context, bool isDark) {
    final primaryColor = AppTheme.accent(context);

    if (_isLoadingGuide) {
      return const PivoteProgramGuideSkeleton();
    }

    if (_guideError != null) {
      return Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.error.withValues(alpha: 0.28),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 19,
              color: AppColors.error,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No se pudo actualizar la guía de programación.',
                style: AppFont.primary(
                  fontSize: 12.8,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ),
            IconButton(
              onPressed: _loadGuide,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              color: isDark ? V5Colors.violet300 : primaryColor,
            ),
          ],
        ),
      );
    }

    if (_guideSlots.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E0E14) : AppTheme.cardSurface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.09)
              : AppTheme.border(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark
                      ? V5Colors.violet500.withValues(alpha: 0.16)
                      : primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: isDark ? V5Colors.violet300 : primaryColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Programación en vivo',
                  style: AppFont.primary(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _loadGuide,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...List.generate(_guideSlots.take(5).length, (index) {
            final slot = _guideSlots[index];
            final isNow = index == 0;
            return Padding(
              padding: EdgeInsets.only(bottom: index < 4 ? 10 : 0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8.5,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isNow
                          ? V5Colors.violet600
                          : (isDark
                              ? const Color(0xFF161621)
                              : primaryColor.withValues(alpha: 0.10)),
                      borderRadius: BorderRadius.circular(7),
                      border: isNow
                          ? Border.all(
                              color: V5Colors.violet400.withValues(alpha: 0.5),
                            )
                          : null,
                    ),
                    child: Text(
                      isNow ? 'AHORA · ${slot.time}' : slot.time,
                      style: AppFont.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isNow
                            ? V5Colors.white
                            : (isDark ? V5Colors.violet200 : primaryColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      slot.title,
                      style: AppFont.primary(
                        fontSize: 13.2,
                        fontWeight: isNow ? FontWeight.w600 : FontWeight.w400,
                        color: isNow
                            ? AppTheme.textPrimary(context)
                            : AppTheme.textSecondary(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _loadGuide() async {
    final guid = (_currentChannel.guid ?? '').trim();
    if (guid.isEmpty) return;

    setState(() {
      _isLoadingGuide = true;
      _guideError = null;
    });

    try {
      final slots = await EpgService.fetchGuide(
        guid: guid,
        start: DateTime.now(),
      );
      if (!mounted) return;
      setState(() {
        _guideSlots = slots;
        _isLoadingGuide = false;
        _guideError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingGuide = false;
        _guideError = e.toString();
      });
    }
  }

  Widget _buildEventCameras(BuildContext context, bool isDark) {
    final camaras = widget.channel.camaras ?? [];
    final horizontalPad = AppResponsive.horizontalPadding(context);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: V5Colors.violet500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: V5Colors.violet400.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_rounded,
                  color: V5Colors.violet300,
                  size: 16,
                ),
                const SizedBox(width: 7),
                Text(
                  'TRANSMISIÓN MULTICÁMARA',
                  style: AppFont.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: V5Colors.violet200,
                    letterSpacing: 0.7,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 240,
              childAspectRatio: 2.5,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: camaras.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildCameraSelector(
                  id: -1,
                  nombre: 'Transmisión Principal',
                  url: widget.channel.streamUrl.first.url,
                  tipo: 'principal',
                  isDark: isDark,
                );
              }
              final camara = camaras[index - 1];
              return _buildCameraSelector(
                id: camara.id,
                nombre: camara.nombre,
                url: camara.url,
                tipo: camara.tipo,
                isDark: isDark,
              );
            },
          ),
          if (_currentChannel.description.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              _currentChannel.description,
              style: AppFont.primary(
                height: 1.5,
                fontSize: 13.5,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCameraSelector({
    required int id,
    required String nombre,
    required String url,
    required String tipo,
    required bool isDark,
  }) {
    final isSelected = _selectedCameraId == id;
    final dominantColor = tipo.toLowerCase().contains('confesionario')
        ? AppColors.live
        : V5Colors.violet400;

    return GestureDetector(
      onTap: () {
        if (isSelected) return;
        HapticFeedback.mediumImpact();

        setState(() {
          _selectedCameraId = id;
          _currentChannel = widget.channel.copyWith(
            name: '${widget.channel.name} - $nombre',
            streamUrl: id == -1
                ? widget.channel.streamUrl
                : [StreamSource(url: url)],
          );
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? dominantColor.withValues(alpha: 0.15)
              : (isDark
                  ? const Color(0xFF0E0E14)
                  : AppTheme.cardSurface(context)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? dominantColor
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.09)
                    : AppTheme.border(context)),
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.live
                        : AppTheme.textTertiary(context),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    nombre,
                    style: AppFont.primary(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: AppTheme.textPrimary(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (tipo.isNotEmpty) ...[
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Text(
                  tipo.toUpperCase(),
                  style: AppFont.mono(
                    fontSize: 9,
                    color: dominantColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Channel> _resolveRelatedChannels(List<Channel> allChannels) {
    if (_cachedRelatedForId == _currentChannel.id &&
        _cachedRelatedChannels.isNotEmpty) {
      return _cachedRelatedChannels;
    }

    final targetCat = _currentChannel.category.trim().toLowerCase();
    final List<Channel> fourChannels = [];

    for (final ch in allChannels) {
      if (ch.id != _currentChannel.id &&
          ch.category.trim().toLowerCase() == targetCat) {
        fourChannels.add(ch);
        if (fourChannels.length == 4) break;
      }
    }

    if (fourChannels.length < 4) {
      for (final ch in allChannels) {
        if (ch.id != _currentChannel.id &&
            !fourChannels.any((existing) => existing.id == ch.id)) {
          fourChannels.add(ch);
          if (fourChannels.length == 4) break;
        }
      }
    }

    _cachedRelatedForId = _currentChannel.id;
    _cachedRelatedChannels = fourChannels;
    return fourChannels;
  }

  Widget _buildRelatedChannelsGrid(BuildContext context, bool isDark) {
    final allChannels = context.select<ChannelProvider, List<Channel>>(
      (cp) => cp.channels,
    );
    final fourChannels = _resolveRelatedChannels(allChannels);

    if (fourChannels.isEmpty) return const SizedBox.shrink();

    final horizontalPad = AppResponsive.horizontalPadding(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PivoteSectionHeader(
            title: 'Cambio rápido de canal',
            badgeText: _currentChannel.category,
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
            gridDelegate: AppResponsive.channelGridDelegate(
              context,
              aspectRatio: 1.12,
              spacing: 12,
            ),
            itemCount: fourChannels.length,
            itemBuilder: (context, index) {
              final ch = fourChannels[index];
              return ChannelCard(
                channel: ch,
                onTap: () => _switchChannel(ch),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Bottom Sheet Moderno de Reporte de Señal (Pivote v5.0) ───────────────────

class _ReportModalSheet extends StatefulWidget {
  final String channelName;
  final ValueChanged<String> onSubmit;

  const _ReportModalSheet({
    required this.channelName,
    required this.onSubmit,
  });

  @override
  State<_ReportModalSheet> createState() => _ReportModalSheetState();
}

class _ReportModalSheetState extends State<_ReportModalSheet> {
  int _selectedReasonIndex = 0;
  bool _isSubmitting = false;

  static const List<({String title, String desc, IconData icon, bool isCritical})>
      _reasons = [
    (
      title: 'Canal caído / Sin señal',
      desc: 'Pantalla negra o error de conexión continuo',
      icon: Icons.signal_cellular_connected_no_internet_0_bar_rounded,
      isCritical: true,
    ),
    (
      title: 'Audio desfasado o sin sonido',
      desc: 'El canal no emite sonido o no coincide con la imagen',
      icon: Icons.volume_off_rounded,
      isCritical: true,
    ),
    (
      title: 'Cortes frecuentes / Buffering',
      desc: 'La transmisión se detiene o demora en cargar',
      icon: Icons.motion_photos_paused_rounded,
      isCritical: false,
    ),
    (
      title: 'Baja definición / Imagen pixelada',
      desc: 'Resolución inferior a la habitual o artefactos visuales',
      icon: Icons.hd_rounded,
      isCritical: false,
    ),
    (
      title: 'Señal equivocada',
      desc: 'El contenido emitido no corresponde a este canal',
      icon: Icons.alt_route_rounded,
      isCritical: false,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.paddingOf(context).bottom;

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Container(
          decoration: BoxDecoration(
            color: V5Colors.modalBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: V5Colors.modalBorder),
          ),
          padding: EdgeInsets.fromLTRB(20, 10, 20, 22 + bottomSafe),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: V5Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                PivoteSheetHeader(
                  title: 'Reportar señal',
                  subtitle: widget.channelName,
                  icon: Icons.report_problem_outlined,
                  isDanger: true,
                ),
                const SizedBox(height: 16),
                ...List.generate(_reasons.length, (index) {
                  final reason = _reasons[index];
                  final isSelected = _selectedReasonIndex == index;
                  final itemAccent = reason.isCritical
                      ? AppColors.live
                      : V5Colors.violet400;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedReasonIndex = index);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? itemAccent.withValues(alpha: 0.13)
                              : V5Colors.sheetSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? itemAccent.withValues(alpha: 0.55)
                                : V5Colors.white.withValues(alpha: 0.08),
                            width: isSelected ? 1.2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              reason.icon,
                              color: isSelected
                                  ? itemAccent
                                  : V5Colors.textMuted,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reason.title,
                                    style: V5Typography.sans(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: V5Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    reason.desc,
                                    style: V5Typography.sans(
                                      fontSize: 11.5,
                                      color: V5Colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                color: itemAccent,
                                size: 19,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                V5PrimaryButton(
                  label: 'Enviar reporte',
                  loadingLabel: 'Enviando...',
                  isLoading: _isSubmitting,
                  height: 49,
                  onTap: () async {
                    setState(() => _isSubmitting = true);
                    final nav = Navigator.of(context);
                    await Future.delayed(const Duration(milliseconds: 320));
                    if (mounted) {
                      nav.pop();
                      widget.onSubmit(_reasons[_selectedReasonIndex].title);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
