import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';

class ChannelCard extends StatelessWidget {
  final Channel channel;
  final VoidCallback? onTap;

  const ChannelCard({
    super.key,
    required this.channel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return Consumer<FavoritesProvider>(
      builder: (context, favoritesProvider, child) {
        final isEvent = channel.type == 'evento' || channel.evento != null;
        final isFav = favoritesProvider.isFavorite(channel.id);

        return PvPress(
          scale: 0.97,
          onTap: () {
            Provider.of<ChannelProvider>(context, listen: false)
                .recordView(channel);

            if (onTap != null) {
              onTap!();
            } else {
              Navigator.push(
                context,
                pvRoute(PlayerScreen(channel: channel), context: context),
              );
            }
          },
          child: Container(
            decoration: BoxDecoration(
              color: p.bg3,
              borderRadius: BorderRadius.circular(26),
              border: isEvent
                  ? Border.all(
                      color: p.acc.withValues(alpha: 0.45),
                      width: 1.5,
                    )
                  : Border.all(color: p.line, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                // Zona superior: escenario del logo
                Expanded(
                  child: Container(
                    width: double.infinity,
                    color: p.bg1.withValues(alpha: p.isDark ? 0.55 : 0.72),
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Center(
                            child: Hero(
                              tag: 'channel_logo_${channel.id}',
                              child: _buildChannelLogo(context, p),
                            ),
                          ),
                        ),
                        if (isEvent)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.acc,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'EVENTO',
                                style: pvFont(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: p.on,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Divisor 1px
                Divider(height: 1, thickness: 1, color: p.line),

                // Zona inferior: nombre, categoría y favorito
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
                  color: p.bg3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        channel.name,
                        style: pvFont(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          letterSpacing: -0.2,
                          height: 1.15,
                          color: p.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              channel.category,
                              style: pvFont(
                                color: p.ink3,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                height: 1.15,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isFav)
                            const Icon(
                              Icons.favorite_rounded,
                              size: 13.5,
                              color: kPvLiveRed,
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
      },
    );
  }

  Widget _buildChannelLogo(BuildContext context, PvPalette p) {
    final logoUrl = channel.getLogoUrl(p.isDark);

    if (logoUrl.isEmpty || !logoUrl.startsWith('http')) {
      return _buildPlaceholder(p);
    }

    return CachedNetworkImage(
      key: ValueKey<String>(logoUrl),
      cacheManager: ImageCacheHelper.logoCacheManager,
      imageUrl: logoUrl,
      fit: BoxFit.contain,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
      placeholder: (context, url) => _PivoteLogoPulse(color: p.ink3),
      errorWidget: (context, url, error) => _buildPlaceholder(p),
      fadeInDuration: const Duration(milliseconds: 200),
      fadeOutDuration: const Duration(milliseconds: 100),
      memCacheWidth: 200,
      memCacheHeight: 200,
      maxWidthDiskCache: 200,
      maxHeightDiskCache: 200,
    );
  }

  Widget _buildPlaceholder(PvPalette p) {
    final words = channel.name
        .replaceAll(RegExp(r'[^A-Za-z0-9ÁÉÍÓÚÑ+ ]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final ini = words.map((w) => w[0]).join().toUpperCase();
    final label = ini.length > 3 ? ini.substring(0, 3) : ini;

    if (label.isEmpty) {
      return Center(child: Icon(Icons.tv_rounded, size: 32, color: p.ink3));
    }
    return Center(
      child: Text(
        label,
        style: pvFont(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: p.ink2,
        ),
      ),
    );
  }
}

class _PivoteLogoPulse extends StatefulWidget {
  const _PivoteLogoPulse({required this.color});
  final Color color;

  @override
  State<_PivoteLogoPulse> createState() => _PivoteLogoPulseState();
}

class _PivoteLogoPulseState extends State<_PivoteLogoPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (pvReduceMotion(context)) {
      if (_ctrl.isAnimating) _ctrl.stop();
      return SvgPicture.asset(
        'assets/logo-sin-fondo.svg',
        width: 30,
        height: 30,
        colorFilter: ColorFilter.mode(
          widget.color.withValues(alpha: 0.45),
          BlendMode.srcIn,
        ),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        return Opacity(
          opacity: 0.3 + 0.45 * t,
          child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
        );
      },
      child: SvgPicture.asset(
        'assets/logo-sin-fondo.svg',
        width: 30,
        height: 30,
        colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
      ),
    );
  }
}
