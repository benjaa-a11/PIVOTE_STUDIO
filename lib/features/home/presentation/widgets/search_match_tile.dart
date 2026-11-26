import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class SearchMatchTile extends StatelessWidget {
  final SoccerMatch match;
  final SoccerData soccerData;

  const SearchMatchTile({
    super.key,
    required this.match,
    required this.soccerData,
  });

  Color _effectiveTeamColor(BuildContext context, SoccerTeam team) {
    final c = team.primaryColor;
    if (c == null ||
        c.computeLuminance() < 0.05 ||
        c.computeLuminance() > 0.92) {
      return AppTheme.accent(context);
    }
    return c;
  }

  String _goalsSummary(SoccerMatch m) {
    if (m.goals.isEmpty) return '';
    return m.goals
        .take(3)
        .map((g) {
          final player = g.playerShortName.isNotEmpty
              ? g.playerShortName
              : g.playerName;
          final suffix = g.isPenalty
              ? ' (P)'
              : g.isOwnGoal
                  ? ' (EC)'
                  : '';
          return '$player ${g.timeToDisplay}$suffix';
        })
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final channelProvider = context.watch<ChannelProvider>();
    final soccerProvider = context.read<SoccerProvider>();

    final homeTeam = match.homeTeamData.name.isNotEmpty
        ? match.homeTeamData
        : soccerData.teams.firstWhere(
            (t) => t.id == match.homeTeamId,
            orElse: () => SoccerTeam(
              id: match.homeTeamId,
              name: match.homeTeam,
              shortName: match.homeTeam,
            ),
          );
    final awayTeam = match.awayTeamData.name.isNotEmpty
        ? match.awayTeamData
        : soccerData.teams.firstWhere(
            (t) => t.id == match.awayTeamId,
            orElse: () => SoccerTeam(
              id: match.awayTeamId,
              name: match.awayTeam,
              shortName: match.awayTeam,
            ),
          );
    final league = match.leagueData.name.isNotEmpty
        ? match.leagueData
        : soccerData.leagues.firstWhere(
            (l) => l.id == match.leagueId,
            orElse: () => SoccerLeague(
              id: match.leagueId,
              name: 'Fútbol',
              country: '',
              shortName: '',
            ),
          );

    final resolvedChannels = match.isWatchable
        ? soccerProvider.resolveChannelsForMatch(match, channelProvider)
        : const [];
    final canWatch = resolvedChannels.isNotEmpty;

    final isLive = match.isLive;
    final isScheduled = match.isScheduled;
    final hasScore = !isScheduled && match.score.isNotEmpty;
    final homeGlow = _effectiveTeamColor(context, homeTeam);
    final awayGlow = _effectiveTeamColor(context, awayTeam);
    final danger = AppTheme.danger(context);
    final accent = AppTheme.accent(context);
    final goalsLine = _goalsSummary(match);

    final scheduledTime = match.timeLocalAr.isNotEmpty
        ? match.timeLocalAr
        : match.formattedTime;

    return PivoteDiffusedCard(
      borderRadius: AppRadius.card,
      glowColor: homeGlow,
      secondaryGlowColor: awayGlow,
      glowAlignment: const Alignment(-0.9, 0.0),
      secondaryGlowAlignment: const Alignment(0.9, 0.0),
      glowOpacity: 1.05,
      highlighted: isLive,
      borderColor: isLive ? danger.withValues(alpha: 0.45) : null,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          AppAnimations.createRoute(MatchDetailScreen(match: match)),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera: Liga + Ronda + Estado / Horario
          Row(
            children: [
              if ((league.logoUrl ?? '').isNotEmpty)
                Container(
                  width: 20,
                  height: 20,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: AppTheme.surface2(context),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: CachedNetworkImage(
                    imageUrl: league.logoUrl!,
                    cacheManager: ImageCacheHelper.logoCacheManager,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => Icon(
                      Icons.emoji_events_outlined,
                      size: 13,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                )
              else
                Icon(
                  Icons.sports_soccer_rounded,
                  size: 14,
                  color: AppTheme.textTertiary(context),
                ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  [
                    league.name,
                    if (match.stageRound.isNotEmpty) match.stageRound,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFont.primary(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isLive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.dangerDim(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: danger.withValues(alpha: 0.36),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: danger,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        match.time.isNotEmpty ? match.time : 'EN VIVO',
                        style: AppFont.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: danger,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: isScheduled
                        ? AppTheme.accentDim(context)
                        : AppTheme.surface2(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: isScheduled
                          ? accent.withValues(alpha: 0.28)
                          : AppTheme.border(context),
                    ),
                  ),
                  child: Text(
                    isScheduled
                        ? (scheduledTime.isNotEmpty ? scheduledTime : 'HOY')
                        : (match.matchStatus.shortLabel.isNotEmpty
                            ? match.matchStatus.shortLabel.toUpperCase()
                            : 'FINAL'),
                    style: AppFont.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: isScheduled
                          ? accent
                          : AppTheme.textTertiary(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Equipos y resultado central
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    _buildTeamBadge(context, homeTeam),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              homeTeam.shortName.isNotEmpty
                                  ? homeTeam.shortName
                                  : homeTeam.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                          ),
                          if (homeTeam.redCards > 0)
                            Container(
                              width: 7,
                              height: 10,
                              margin: const EdgeInsets.only(left: 5),
                              decoration: BoxDecoration(
                                color: danger,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: hasScore
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surface2(context),
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          border: Border.all(
                            color: isLive
                                ? accent.withValues(alpha: 0.35)
                                : AppTheme.border(context),
                          ),
                        ),
                        child: Text(
                          '${match.score[0]} - ${match.score.length > 1 ? match.score[1] : 0}',
                          style: AppFont.score(
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            height: 1.05,
                            color: isLive
                                ? accent
                                : AppTheme.textPrimary(context),
                          ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surface2(context),
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          border: Border.all(color: AppTheme.border(context)),
                        ),
                        child: Text(
                          'VS',
                          style: AppFont.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (awayTeam.redCards > 0)
                            Container(
                              width: 7,
                              height: 10,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: danger,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          Flexible(
                            child: Text(
                              awayTeam.shortName.isNotEmpty
                                  ? awayTeam.shortName
                                  : awayTeam.name,
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 9),
                    _buildTeamBadge(context, awayTeam),
                  ],
                ),
              ),
            ],
          ),

          // Goles resumidos si los hay
          if (goalsLine.isNotEmpty) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Icon(Icons.sports_soccer_rounded, size: 12.5, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    goalsLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Pie de transmisión y acceso rápido a reproductor
          if (match.tvChannels.isNotEmpty || canWatch) ...[
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 1, color: AppTheme.border(context)),
            const SizedBox(height: 9),
            Row(
              children: [
                Icon(
                  Icons.live_tv_rounded,
                  size: 14,
                  color: canWatch ? accent : AppTheme.textTertiary(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    match.tvChannels.isNotEmpty
                        ? match.tvChannels.map((c) => c.name).join(' · ')
                        : resolvedChannels.map((c) => c.name).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
                if (canWatch) ...[
                  const SizedBox(width: 8),
                  ApplePressable(
                    scaleDownFactor: 0.94,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).push(
                        AppAnimations.createRoute(
                          PlayerScreen(channel: resolvedChannels.first),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isLive ? danger : accent,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 14,
                            color: isLive
                                ? Colors.white
                                : AppTheme.onAccent(context),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Ver',
                            style: AppFont.primary(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: isLive
                                  ? Colors.white
                                  : AppTheme.onAccent(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: AppTheme.textTertiary(context),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTeamBadge(BuildContext context, SoccerTeam team) {
    return Container(
      width: 34,
      height: 34,
      padding: const EdgeInsets.all(4.5),
      decoration: BoxDecoration(
        color: AppTheme.surface2(context),
        borderRadius: BorderRadius.circular(AppRadius.xs + 2),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: (team.logoUrl != null && team.logoUrl!.isNotEmpty)
          ? CachedNetworkImage(
              key: ValueKey<String>(team.logoUrl!),
              cacheManager: ImageCacheHelper.logoCacheManager,
              imageUrl: team.logoUrl!,
              fit: BoxFit.contain,
              placeholder: (_, __) => const PivoteShimmer(
                child: PivoteShimmerBone(height: 20, isCircle: true),
              ),
              errorWidget: (_, __, ___) => Icon(
                Icons.shield_outlined,
                size: 16,
                color: AppTheme.textTertiary(context),
              ),
            )
          : Icon(
              Icons.shield_outlined,
              size: 16,
              color: AppTheme.textTertiary(context),
            ),
    );
  }
}
