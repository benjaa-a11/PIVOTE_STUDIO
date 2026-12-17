import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';

class MatchCard extends StatelessWidget {
  final SoccerMatch match;
  final SoccerData? soccerData;
  final VoidCallback onWatchMatch;
  final double? width;
  final EdgeInsetsGeometry? margin;

  const MatchCard({
    super.key,
    required this.match,
    this.soccerData,
    required this.onWatchMatch,
    this.width,
    this.margin,
  });

  bool get isLive => match.isLive;
  bool get canWatch => match.isWatchable;

  Color _effectiveTeamColor(SoccerTeam team, PvPalette p, bool isHome) {
    final c = team.primaryColor;
    if (c == null || c.computeLuminance() < 0.05 || c.computeLuminance() > 0.94) {
      return isHome ? p.ink : p.ink2;
    }
    return c;
  }

  @override
  Widget build(BuildContext context) {
    if (soccerData == null) return const SizedBox.shrink();

    final p = PvPalette.of(context);
    final cardWidth = width ?? AppResponsive.heroCardWidth(context);

    final teamA = soccerData!.teams.firstWhere(
      (t) => t.id == match.homeTeamId,
      orElse: () => SoccerTeam(
        id: match.homeTeamId,
        name: match.homeTeam,
        shortName: match.homeTeam,
      ),
    );
    final teamB = soccerData!.teams.firstWhere(
      (t) => t.id == match.awayTeamId,
      orElse: () => SoccerTeam(
        id: match.awayTeamId,
        name: match.awayTeam,
        shortName: match.awayTeam,
      ),
    );
    final league = soccerData!.leagues.firstWhere(
      (t) => t.id == match.leagueId,
      orElse: () => SoccerLeague(
        id: match.leagueId,
        name: 'Liga',
        country: '',
        shortName: 'L',
      ),
    );

    final homeColor = _effectiveTeamColor(teamA, p, true);
    final awayColor = _effectiveTeamColor(teamB, p, false);
    final tournamentLogoUrl = league.logoUrl ?? '';
    final hasMultipleChannels =
        match.tvChannels.where((c) => c.id != null).length > 1;

    return Container(
      width: cardWidth,
      height: 232,
      margin: margin ?? const EdgeInsets.only(right: 12),
      child: PvPress(
        scale: canWatch ? 0.985 : 1.0,
        onTap: canWatch
            ? () {
                if (hasMultipleChannels) {
                  _showChannelOptions(context);
                } else {
                  onWatchMatch();
                }
              }
            : null,
        child: Container(
          decoration: BoxDecoration(
            color: p.bg3,
            borderRadius: BorderRadius.circular(kPvBig),
            border: isLive
                ? Border.all(
                    color: kPvLiveRed.withValues(alpha: p.isDark ? 0.48 : 0.35),
                    width: 1.4,
                  )
                : Border.all(color: p.line, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Glow radial equipo local
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -0.05),
                      radius: 1.0,
                      colors: [
                        homeColor.withValues(alpha: p.isDark ? 0.20 : 0.12),
                        homeColor.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.75],
                    ),
                  ),
                ),
              ),
              // Glow radial equipo visitante
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.85, -0.05),
                      radius: 1.0,
                      colors: [
                        awayColor.withValues(alpha: p.isDark ? 0.20 : 0.12),
                        awayColor.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.75],
                    ),
                  ),
                ),
              ),
              // Contenido estructural del MatchCard
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      _buildHeader(league, tournamentLogoUrl, p),
                      const SizedBox(height: 8),
                      Divider(height: 1, thickness: 1, color: p.line),
                      const Spacer(),
                      _buildTeamsMatchCenter(
                        teamA,
                        teamB,
                        homeColor,
                        awayColor,
                        p,
                      ),
                      const Spacer(),
                      Divider(height: 1, thickness: 1, color: p.line),
                      const SizedBox(height: 8),
                      _buildFooter(context, hasMultipleChannels, p),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    SoccerLeague league,
    String tournamentLogoUrl,
    PvPalette p,
  ) {
    final showStatusPill = isLive || match.isFinished;

    return Row(
      children: [
        if (tournamentLogoUrl.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CachedNetworkImage(
              cacheManager: ImageCacheHelper.logoCacheManager,
              imageUrl: tournamentLogoUrl,
              width: 19,
              height: 19,
              fit: BoxFit.contain,
              errorWidget: (_, __, ___) => Icon(
                Icons.emoji_events_outlined,
                size: 17,
                color: p.ink3,
              ),
            ),
          )
        else
          Icon(Icons.emoji_events_outlined, size: 17, color: p.ink3),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${league.name}${match.stage.isNotEmpty ? ' · ${match.stage}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: pvFont(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: p.ink2,
            ),
          ),
        ),
        if (showStatusPill) ...[
          const SizedBox(width: 8),
          _buildStatusPill(p),
        ],
      ],
    );
  }

  Widget _buildStatusPill(PvPalette p) {
    if (isLive) {
      return Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: kPvLiveBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PvPulseDot(size: 6, color: kPvLiveRed),
            const SizedBox(width: 6),
            Text(
              (match.timeStatus.isNotEmpty ? match.timeStatus : 'EN VIVO')
                  .toUpperCase(),
              style: pvFont(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: kPvLiveRed,
              ),
            ),
          ],
        ),
      );
    }

    if (match.isFinished) {
      return Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.bg1,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'FINAL',
          style: pvFont(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: p.ink3,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildTeamsMatchCenter(
    SoccerTeam teamA,
    SoccerTeam teamB,
    Color homeColor,
    Color awayColor,
    PvPalette p,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: _buildTeamColumn(teamA, homeColor, p)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: _buildCenterDisplay(p),
        ),
        Expanded(child: _buildTeamColumn(teamB, awayColor, p)),
      ],
    );
  }

  Widget _buildTeamColumn(
    SoccerTeam team,
    Color teamColor,
    PvPalette p,
  ) {
    final logoUrl = team.logoUrl ?? '';
    final label = team.shortName.isNotEmpty ? team.shortName : team.name;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 54,
          height: 54,
          padding: const EdgeInsets.all(7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.bg1,
            shape: BoxShape.circle,
          ),
          child: logoUrl.isNotEmpty
              ? CachedNetworkImage(
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  imageUrl: logoUrl,
                  fit: BoxFit.contain,
                  memCacheWidth: 160,
                  memCacheHeight: 160,
                  placeholder: (_, __) => Icon(
                    Icons.shield_outlined,
                    size: 22,
                    color: p.ink3,
                  ),
                  errorWidget: (_, __, ___) => FaIcon(
                    FontAwesomeIcons.shieldHalved,
                    size: 22,
                    color: teamColor,
                  ),
                )
              : FaIcon(
                  FontAwesomeIcons.shieldHalved,
                  size: 22,
                  color: teamColor,
                ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: pvFont(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
      ],
    );
  }

  Widget _buildCenterDisplay(PvPalette p) {
    final isFinished = match.isFinished;

    if ((isLive || isFinished) && match.score.isNotEmpty) {
      final homeScore =
          match.score.isNotEmpty ? match.score[0].toString() : '0';
      final awayScore =
          match.score.length > 1 ? match.score[1].toString() : '0';

      return SizedBox(
        height: 54,
        child: Center(
          child: Text(
            '$homeScore - $awayScore',
            style: pvFont(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              height: 1.0,
              color: isLive ? kPvLiveRed : p.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              match.formattedTime,
              style: pvFont(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                height: 1.0,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              match.dayLabel.toUpperCase(),
              style: pvFont(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: p.ink3,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    bool hasMultipleChannels,
    PvPalette p,
  ) {
    return Row(
      children: [
        Expanded(
          child: isLive
              ? _FooterActionBtn(
                  label: 'En vivo',
                  icon: Icons.play_arrow_rounded,
                  bg: kPvLiveRed,
                  fg: Colors.white,
                  onTap: onWatchMatch,
                )
              : (match.isFinished
                  ? _FooterStatusBox(
                      label: 'Finalizado',
                      icon: Icons.check_circle_outline_rounded,
                      p: p,
                    )
                  : (canWatch
                      ? _FooterActionBtn(
                          label: 'Ver partido',
                          icon: Icons.play_arrow_rounded,
                          bg: p.acc,
                          fg: p.on,
                          onTap: onWatchMatch,
                        )
                      : _FooterStatusBox(
                          label: 'Próximamente',
                          icon: Icons.schedule_rounded,
                          p: p,
                        ))),
        ),
        if (hasMultipleChannels) ...[
          const SizedBox(width: 8),
          PvPress(
            scale: 0.92,
            onTap: canWatch ? () => _showChannelOptions(context) : null,
            child: Opacity(
              opacity: canWatch ? 1 : 0.45,
              child: Container(
                width: 42,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.bg1,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Icon(Icons.more_horiz_rounded, color: p.ink2, size: 20),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showChannelOptions(BuildContext context) {
    final channelProvider = Provider.of<ChannelProvider>(
      context,
      listen: false,
    );
    final p = PvPalette.of(context);

    final availableChannels = <String, dynamic>{};
    for (var soccerChannel in match.tvChannels) {
      if (soccerChannel.id != null) {
        final ch = channelProvider.getChannelById(soccerChannel.id!);
        if (ch != null && !availableChannels.containsKey(ch.id)) {
          availableChannels[ch.id] = ch;
        }
      }
    }
    final channelList = availableChannels.values.toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      useSafeArea: true,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: p.bg1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          border: Border(top: BorderSide(color: p.line, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isLive ? kPvLiveBg : p.bg3,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.live_tv_rounded,
                        size: 20,
                        color: isLive ? kPvLiveRed : p.ink,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Señales disponibles',
                            style: pvFont(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            '${match.homeTeam} vs ${match.awayTeam}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pvFont(fontSize: 13, color: p.ink2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (channelList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'No hay señales activas en este momento',
                        style: pvFont(fontSize: 14, color: p.ink3),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const ClampingScrollPhysics(),
                      itemCount: channelList.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final channel = channelList[index];
                        final logo = channel.logoUrl.isNotEmpty
                            ? channel.logoUrl.first
                            : '';

                        return PvPress(
                          scale: 0.985,
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              pvRoute(PlayerScreen(channel: channel),
                                  context: context),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
                            decoration: BoxDecoration(
                              color: p.bg3,
                              borderRadius:
                                  pvRadiusFor(index, channelList.length),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: p.bg1,
                                    shape: BoxShape.circle,
                                  ),
                                  child: logo.isNotEmpty
                                      ? CachedNetworkImage(
                                          cacheManager:
                                              ImageCacheHelper.logoCacheManager,
                                          imageUrl: logo,
                                          fit: BoxFit.contain,
                                          memCacheWidth: 140,
                                          memCacheHeight: 140,
                                          errorWidget: (_, __, ___) => Icon(
                                            Icons.live_tv_rounded,
                                            size: 20,
                                            color: p.ink,
                                          ),
                                        )
                                      : Icon(
                                          Icons.live_tv_rounded,
                                          size: 20,
                                          color: p.ink,
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        channel.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: pvFont(
                                          color: p.ink,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        channel.category.isNotEmpty
                                            ? channel.category
                                            : 'Señal deportiva',
                                        style: pvFont(
                                          color: p.ink3,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isLive ? kPvLiveRed : p.acc,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: isLive ? Colors.white : p.on,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterActionBtn extends StatelessWidget {
  const _FooterActionBtn({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PvPress(
      scale: 0.97,
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: pvFont(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterStatusBox extends StatelessWidget {
  const _FooterStatusBox({
    required this.label,
    required this.icon,
    required this.p,
  });

  final String label;
  final IconData icon;
  final PvPalette p;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.bg1,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: p.ink3),
          const SizedBox(width: 6),
          Text(
            label,
            style: pvFont(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: p.ink2,
            ),
          ),
        ],
      ),
    );
  }
}
