import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';
import 'package:pivote/core/animations/app_animations.dart';

class MatchCard extends StatelessWidget {
  final SoccerMatch match;
  final SoccerData? soccerData;
  final VoidCallback onWatchMatch;

  const MatchCard({
    super.key,
    required this.match,
    this.soccerData,
    required this.onWatchMatch,
  });

  bool get isLive => match.isLive;
  bool get canWatch => match.isWatchable;

  Color _effectiveTeamColor(SoccerTeam team, bool isHome) {
    final c = team.primaryColor;
    if (c == null) {
      return isHome ? AppTheme.darkAccent : AppColors.info;
    }
    if (c.computeLuminance() < 0.05) {
      return isHome ? AppColors.positive : AppColors.info;
    }
    if (c.computeLuminance() > 0.95) {
      return isHome ? AppColors.slate200 : AppColors.slate400;
    }
    return c;
  }

  @override
  Widget build(BuildContext context) {
    if (soccerData == null) return const SizedBox.shrink();

    final cardWidth = AppResponsive.heroCardWidth(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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

    final homeColor = _effectiveTeamColor(teamA, true);
    final awayColor = _effectiveTeamColor(teamB, false);
    final tournamentLogoUrl = league.logoUrl ?? '';

    final hasMultipleChannels =
        match.tvChannels.where((c) => c.id != null).length > 1;

    return Container(
      width: cardWidth,
      height: 232,
      margin: const EdgeInsets.only(right: 14),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.hero),
        child: InkWell(
          onTap: canWatch
              ? () {
                  if (hasMultipleChannels) {
                    _showChannelOptions(context);
                  } else {
                    onWatchMatch();
                  }
                }
              : null,
          borderRadius: BorderRadius.circular(AppRadius.hero),
          child: Stack(
            children: [
              // ─── 1. Fondo base ───
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.ink1 : theme.cardColor,
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    border: Border.all(
                      color: isLive
                          ? AppColors.live
                              .withValues(alpha: isDark ? 0.45 : 0.30)
                          : (isDark ? AppColors.darkBorder2 : AppTheme.lightBorder),
                      width: isLive ? 1.4 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isLive
                            ? AppColors.live
                                .withValues(alpha: isDark ? 0.22 : 0.12)
                            : Colors.black
                                .withValues(alpha: isDark ? 0.35 : 0.08),
                        blurRadius: isLive ? 22 : 14,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                ),
              ),

              // ─── 2. Glow radial escudo local (izquierda) ───
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -0.05),
                      radius: 1.0,
                      colors: [
                        homeColor.withValues(alpha: isDark ? 0.32 : 0.20),
                        homeColor.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.75],
                    ),
                  ),
                ),
              ),

              // ─── 3. Glow radial escudo visitante (derecha) ───
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    gradient: RadialGradient(
                      center: const Alignment(0.85, -0.05),
                      radius: 1.0,
                      colors: [
                        awayColor.withValues(alpha: isDark ? 0.32 : 0.20),
                        awayColor.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.75],
                    ),
                  ),
                ),
              ),

              // ─── 4. Contenido interactivo del Hero ───
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      _buildHeader(league, tournamentLogoUrl, theme, isDark),
                      const SizedBox(height: 8),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: isDark
                            ? AppColors.darkBorder
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                      const Spacer(),
                      _buildTeamsMatchCenter(
                        context,
                        teamA,
                        teamB,
                        homeColor,
                        awayColor,
                        theme,
                        isDark,
                      ),
                      const Spacer(),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: isDark
                            ? AppColors.darkBorder
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                      const SizedBox(height: 8),
                      _buildFooter(
                        context,
                        hasMultipleChannels,
                        theme,
                        isDark,
                      ),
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
    ThemeData theme,
    bool isDark,
  ) {
    final showStatusPill = isLive || match.isFinished;

    return Row(
      children: [
        if (tournamentLogoUrl.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xxs),
            child: CachedNetworkImage(
              cacheManager: ImageCacheHelper.logoCacheManager,
              imageUrl: tournamentLogoUrl,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
              errorWidget: (_, __, ___) => const Icon(
                Icons.emoji_events_outlined,
                size: 18,
                color: AppColors.warning,
              ),
            ),
          )
        else
          const Icon(
            Icons.emoji_events_outlined,
            size: 18,
            color: AppColors.warning,
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${league.name}${match.stage.isNotEmpty ? ' · ${match.stage}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: isDark ? AppColors.slate200 : AppTheme.lightText2,
            ),
          ),
        ),
        if (showStatusPill) ...[
          const SizedBox(width: 8),
          _buildStatusPill(theme, isDark),
        ],
      ],
    );
  }

  Widget _buildStatusPill(ThemeData theme, bool isDark) {
    if (isLive) {
      return _PulsingLivePill(
        timeStatus: match.timeStatus.isNotEmpty ? match.timeStatus : 'EN VIVO',
      );
    }

    if (match.isFinished) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.ink2
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: isDark
                ? AppColors.ink3
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Text(
          'Final',
          style: AppFont.primary(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: isDark ? AppColors.slate : theme.hintColor,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildTeamsMatchCenter(
    BuildContext context,
    SoccerTeam teamA,
    SoccerTeam teamB,
    Color homeColor,
    Color awayColor,
    ThemeData theme,
    bool isDark,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: _buildTeamColumn(
            teamA,
            homeColor,
            theme,
            isDark,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: _buildCenterDisplay(theme, isDark),
        ),
        Expanded(
          child: _buildTeamColumn(
            teamB,
            awayColor,
            theme,
            isDark,
          ),
        ),
      ],
    );
  }

  Widget _buildTeamColumn(
    SoccerTeam team,
    Color teamColor,
    ThemeData theme,
    bool isDark,
  ) {
    final logoUrl = team.logoUrl ?? '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 54,
          height: 54,
          child: Center(
            child: logoUrl.isNotEmpty
                ? CachedNetworkImage(
                    cacheManager: ImageCacheHelper.logoCacheManager,
                    imageUrl: logoUrl,
                    fit: BoxFit.contain,
                    memCacheWidth: 160,
                    memCacheHeight: 160,
                    placeholder: (_, __) => const Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: PivoteLoader(strokeWidth: 2, size: 16),
                      ),
                    ),
                    errorWidget: (_, __, ___) => Center(
                      child: FaIcon(
                        FontAwesomeIcons.shieldHalved,
                        size: 28,
                        color: teamColor,
                      ),
                    ),
                  )
                : Center(
                    child: FaIcon(
                      FontAwesomeIcons.shieldHalved,
                      size: 28,
                      color: teamColor,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          team.shortName.isNotEmpty ? team.shortName : team.name,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppFont.primary(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildCenterDisplay(ThemeData theme, bool isDark) {
    final isFinished = match.isFinished;

    if ((isLive || isFinished) && match.score.isNotEmpty) {
      final homeScore =
          match.score.isNotEmpty ? match.score[0].toString() : '0';
      final awayScore =
          match.score.length > 1 ? match.score[1].toString() : '0';

      return SizedBox(
        height: 54,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  homeScore,
                  textAlign: TextAlign.center,
                  style: AppFont.score(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    color: isLive
                        ? AppTheme.darkAccent
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  width: 10,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black)
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                child: Text(
                  awayScore,
                  textAlign: TextAlign.center,
                  style: AppFont.score(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    color: isLive
                        ? AppTheme.darkAccent
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              match.formattedTime,
              style: AppFont.score(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                height: 1.0,
                color: isDark ? AppTheme.darkAccent : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              match.dayLabel.toUpperCase(),
              style: AppFont.primary(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: isDark ? AppColors.slate : theme.hintColor,
                letterSpacing: 0.8,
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
    ThemeData theme,
    bool isDark,
  ) {
    return Row(
      children: [
        Expanded(
          child: isLive
              ? _buildLiveButton(context, theme, isDark)
              : (match.isFinished
                  ? _buildFinishedButton(context, theme, isDark)
                  : (canWatch
                      ? _buildWatchButton(context, theme, isDark)
                      : _buildUpcomingButton(context, theme, isDark))),
        ),
        if (hasMultipleChannels) ...[
          const SizedBox(width: 8),
          _buildOptionsButton(context, theme, isDark, isEnabled: canWatch),
        ],
      ],
    );
  }

  Widget _buildLiveButton(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return SizedBox(
      height: 38,
      child: ElevatedButton.icon(
        onPressed: onWatchMatch,
        icon: const Icon(Icons.play_arrow_rounded, size: 20),
        label: Text(
          'En vivo',
          style: AppFont.primary(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.live,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          elevation: 0,
          shadowColor: AppColors.live.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  Widget _buildWatchButton(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return SizedBox(
      height: 38,
      child: ElevatedButton.icon(
        onPressed: onWatchMatch,
        icon: const Icon(Icons.play_arrow_rounded, size: 20),
        label: Text(
          'Ver partido',
          style: AppFont.primary(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor:
              isDark ? AppTheme.darkAccent : theme.colorScheme.primary,
          foregroundColor:
              isDark ? AppColors.onDarkAccent : AppColors.onLightAccent,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          elevation: 0,
        ),
      ),
    );
  }

  Widget _buildUpcomingButton(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return SizedBox(
      height: 38,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.ink2
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: isDark
                ? AppColors.ink3
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.schedule_rounded,
              size: 15,
              color: isDark ? AppColors.slate : theme.hintColor,
            ),
            const SizedBox(width: 6),
            Text(
              'Próximamente',
              style: AppFont.primary(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.slate : theme.hintColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinishedButton(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return SizedBox(
      height: 38,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.ink2
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: isDark
                ? AppColors.ink3
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 15,
              color: isDark ? AppColors.slate : theme.hintColor,
            ),
            const SizedBox(width: 6),
            Text(
              'Finalizado',
              style: AppFont.primary(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.slate : theme.hintColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionsButton(
    BuildContext context,
    ThemeData theme,
    bool isDark, {
    required bool isEnabled,
  }) {
    return SizedBox(
      width: 42,
      height: 38,
      child: Material(
        color: isDark ? AppColors.ink2 : AppTheme.lightBg2,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          onTap: isEnabled ? () => _showChannelOptions(context) : null,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: isDark ? AppColors.ink3 : AppTheme.lightBorder,
              ),
            ),
            child: Icon(
              Icons.more_horiz_rounded,
              color: isEnabled
                  ? (isDark ? AppColors.slate400 : theme.hintColor)
                  : (isDark ? AppTheme.darkText3 : AppTheme.lightBorder2),
              size: 20,
            ),
          ),
        ),
      ),
    );
  }

  void _showChannelOptions(BuildContext context) {
    final channelProvider = Provider.of<ChannelProvider>(
      context,
      listen: false,
    );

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
      barrierColor: Colors.black.withValues(alpha: 0.76),
      showDragHandle: false,
      useSafeArea: true,
      builder: (sheetCtx) {
        final accentColor =
            isLive ? const Color(0xFFEF4444) : const Color(0xFFA855F7);
        return Theme(
          data: AppTheme.darkTheme,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0B10),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.13),
                  width: 1,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.72),
                  blurRadius: 36,
                  offset: const Offset(0, -10),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  top: -90,
                  left: 0,
                  right: 0,
                  height: 210,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.35),
                          radius: 0.95,
                          colors: [
                            accentColor.withValues(alpha: 0.22),
                            accentColor.withValues(alpha: 0.06),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: accentColor.withValues(alpha: 0.34),
                                  ),
                                ),
                                child: Icon(
                                  Icons.live_tv_rounded,
                                  size: 20,
                                  color: isLive
                                      ? const Color(0xFFF87171)
                                      : const Color(0xFFD8B4FE),
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Señales disponibles',
                                      style: AppFont.primary(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.35,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${match.homeTeam} vs ${match.awayTeam}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.primary(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFFA1A1AA),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF15151E),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.10),
                                  ),
                                ),
                                child: Text(
                                  channelList.length == 1
                                      ? '1 SEÑAL'
                                      : '${channelList.length} SEÑALES',
                                  style: AppFont.mono(
                                    fontSize: 10.2,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                    color: const Color(0xFFD4D4D8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        const SizedBox(height: 12),
                        if (channelList.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 28,
                            ),
                            child: Center(
                              child: Text(
                                'No hay señales activas en este momento.',
                                style: AppFont.primary(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF8E8E98),
                                ),
                              ),
                            ),
                          )
                        else
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  MediaQuery.of(sheetCtx).size.height * 0.54,
                            ),
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const ClampingScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 4,
                              ),
                              itemCount: channelList.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (itemCtx, index) {
                                final channel = channelList[index];
                                final String logo =
                                    channel.getLogoUrl(true).isNotEmpty
                                        ? channel.getLogoUrl(true)
                                        : (channel.logoUrl.isNotEmpty
                                            ? channel.logoUrl.first
                                            : '');
                                final String quality =
                                    (channel.quality as String? ?? '').trim();
                                final String category =
                                    (channel.category as String? ?? '').trim();

                                return Material(
                                  color: const Color(0xFF12121A),
                                  borderRadius: BorderRadius.circular(16),
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      Navigator.pop(sheetCtx);
                                      Navigator.push(
                                        context,
                                        AppAnimations.createRoute(
                                          PlayerScreen(channel: channel),
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(16),
                                    highlightColor:
                                        Colors.white.withValues(alpha: 0.04),
                                    splashColor:
                                        accentColor.withValues(alpha: 0.12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.10),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          // Escenario horizontal amplio para que los logos de TV nunca se achiquen
                                          Container(
                                            width: 84,
                                            height: 50,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  Color(0xFF1D1D29),
                                                  Color(0xFF14141D),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.12),
                                              ),
                                            ),
                                            child: logo.isNotEmpty
                                                ? CachedNetworkImage(
                                                    cacheManager:
                                                        ImageCacheHelper
                                                            .logoCacheManager,
                                                    imageUrl: logo,
                                                    fit: BoxFit.contain,
                                                    memCacheWidth: 280,
                                                    filterQuality:
                                                        FilterQuality.medium,
                                                    errorWidget: (_, __, ___) =>
                                                        const Icon(
                                                      Icons.live_tv_rounded,
                                                      size: 22,
                                                      color: Color(0xFFC084FC),
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.live_tv_rounded,
                                                    size: 22,
                                                    color: Color(0xFFC084FC),
                                                  ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  channel.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppFont.primary(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15,
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    if (isLive)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 6.5,
                                                          vertical: 2,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: const Color(
                                                                  0xFFEF4444)
                                                              .withValues(
                                                                  alpha: 0.16),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                          border: Border.all(
                                                            color: const Color(
                                                                    0xFFEF4444)
                                                                .withValues(
                                                                    alpha:
                                                                        0.35),
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Container(
                                                              width: 5,
                                                              height: 5,
                                                              decoration:
                                                                  const BoxDecoration(
                                                                color: Color(
                                                                    0xFFF87171),
                                                                shape: BoxShape
                                                                    .circle,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                width: 4.5),
                                                            Text(
                                                              'EN VIVO',
                                                              style:
                                                                  AppFont.mono(
                                                                color: const Color(
                                                                    0xFFFCA5A5),
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 9.5,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    if (quality.isNotEmpty)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 6,
                                                          vertical: 2,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors.white
                                                              .withValues(
                                                                  alpha: 0.07),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(5),
                                                        ),
                                                        child: Text(
                                                          quality.toUpperCase(),
                                                          style: AppFont.mono(
                                                            color: const Color(
                                                                0xFFD8B4FE),
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 9.5,
                                                          ),
                                                        ),
                                                      ),
                                                    Text(
                                                      category.isNotEmpty
                                                          ? category
                                                          : 'Señal deportiva',
                                                      style: AppFont.primary(
                                                        color: const Color(
                                                            0xFF8E8E98),
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        fontSize: 11.5,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 13,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isLive
                                                  ? const Color(0xFFEF4444)
                                                  : Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.play_arrow_rounded,
                                                  color: isLive
                                                      ? Colors.white
                                                      : const Color(0xFF050507),
                                                  size: 17,
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  'Ver',
                                                  style: AppFont.primary(
                                                    color: isLive
                                                        ? Colors.white
                                                        : const Color(
                                                            0xFF050507),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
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
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PulsingLivePill extends StatefulWidget {
  final String timeStatus;

  const _PulsingLivePill({required this.timeStatus});

  @override
  State<_PulsingLivePill> createState() => _PulsingLivePillState();
}

class _PulsingLivePillState extends State<_PulsingLivePill>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1100),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.live.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: AppColors.live.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: AppColors.live.withValues(alpha: _pulseAnimation.value),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.live
                          .withValues(alpha: _pulseAnimation.value * 0.6),
                      blurRadius: 5,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                widget.timeStatus,
                style: AppFont.primary(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.live,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
