import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

/// Tarjeta limpia de partido para listas generales (Pivote v5.0).
///
/// Sin canales de transmisión, sin botón de ver y sin estrella de seguido:
/// toda la acción de transmisión e incidencias vive en `MatchDetailScreen`.
class SoccerMatchCard extends StatelessWidget {
  final SoccerMatch match;
  final SoccerLeague league;
  final bool showLeagueHeader;

  const SoccerMatchCard({
    super.key,
    required this.match,
    required this.league,
    this.showLeagueHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isLive = match.isLive;
    final isFinished = match.isFinished;
    final hasScore = !match.isScheduled;
    final accent = AppTheme.accent(context);

    final statusLabel = isFinished
        ? (match.matchStatus.shortLabel.isNotEmpty
            ? match.matchStatus.shortLabel.toUpperCase()
            : 'FINAL')
        : isLive
            ? (match.time.isNotEmpty
                ? match.time
                : (match.matchStatus.shortLabel.isNotEmpty
                    ? match.matchStatus.shortLabel
                    : 'VIVO'))
            : (match.timeLocalAr.isNotEmpty
                ? match.timeLocalAr
                : match.formattedTime);

    final statusColor = isLive
        ? const Color(0xFFF87171)
        : isFinished
            ? AppTheme.textTertiary(context)
            : accent;

    return ApplePressable(
      scaleDownFactor: 0.985,
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        Navigator.of(context).push(
          AppAnimations.createRoute(MatchDetailScreen(match: match)),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0C0C12) : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isLive
                ? const Color(0xFFEF4444).withValues(alpha: 0.36)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context)),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (showLeagueHeader)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 9),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? V5Colors.white.withValues(alpha: 0.07)
                          : AppTheme.border(context),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    if ((league.logoUrl ?? '').isNotEmpty) ...[
                      CachedNetworkImage(
                        imageUrl: league.logoUrl!,
                        cacheManager: ImageCacheHelper.logoCacheManager,
                        width: 18,
                        height: 18,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) => const SizedBox.shrink(),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        league.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
              child: Row(
                children: [
                  SizedBox(
                    width: 60,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isLive
                            ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                            : (isDark
                                ? const Color(0xFF151520)
                                : AppTheme.surface2(context)),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        statusLabel,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.mono(
                          color: statusColor,
                          fontSize: 10.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: [
                        _CleanTeamRow(
                          name: match.homeTeamData.name.isNotEmpty
                              ? match.homeTeamData.name
                              : match.homeTeam,
                          logoUrl: match.homeTeamData.logoUrl ?? '',
                          score: hasScore
                              ? '${match.homeTeamData.score}'
                              : null,
                          highlight: isLive ||
                              (isFinished &&
                                  hasScore &&
                                  match.homeTeamData.score >
                                      match.awayTeamData.score),
                        ),
                        const SizedBox(height: 8),
                        _CleanTeamRow(
                          name: match.awayTeamData.name.isNotEmpty
                              ? match.awayTeamData.name
                              : match.awayTeam,
                          logoUrl: match.awayTeamData.logoUrl ?? '',
                          score: hasScore
                              ? '${match.awayTeamData.score}'
                              : null,
                          highlight: isLive ||
                              (isFinished &&
                                  hasScore &&
                                  match.awayTeamData.score >
                                      match.homeTeamData.score),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  V5VectorIcon(
                    kind: V5IconKind.chevronRight,
                    size: 15,
                    color: AppTheme.textTertiary(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CleanTeamRow extends StatelessWidget {
  final String name;
  final String logoUrl;
  final String? score;
  final bool highlight;

  const _CleanTeamRow({
    required this.name,
    required this.logoUrl,
    this.score,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 22,
          height: 22,
          child: logoUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: logoUrl,
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => V5VectorIcon(
                    kind: V5IconKind.shield,
                    size: 15,
                    color: AppTheme.textTertiary(context),
                  ),
                )
              : V5VectorIcon(
                  kind: V5IconKind.shield,
                  size: 15,
                  color: AppTheme.textTertiary(context),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFont.primary(
              color: highlight
                  ? AppTheme.textPrimary(context)
                  : AppTheme.textSecondary(context),
              fontSize: 13.8,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        if (score != null) ...[
          const SizedBox(width: 8),
          Text(
            score!,
            style: AppFont.mono(
              color: highlight
                  ? AppTheme.textPrimary(context)
                  : AppTheme.textSecondary(context),
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}
