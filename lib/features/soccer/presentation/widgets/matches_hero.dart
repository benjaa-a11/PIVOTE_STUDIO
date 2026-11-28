import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/widgets/match_card.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/dialog_styles.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class MatchesHero extends StatefulWidget {
  final VoidCallback? onSeeAll;

  const MatchesHero({super.key, this.onSeeAll});

  @override
  State<MatchesHero> createState() => _MatchesHeroState();
}

class _MatchesHeroState extends State<MatchesHero> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final channelProvider = context.watch<ChannelProvider>();
    final soccerPrefs = context.watch<SoccerPreferencesProvider>().prefs;
    return Consumer<SoccerProvider>(
      builder: (context, soccerProvider, child) {
        if (!soccerProvider.hasMatchesForToday) {
          return const SizedBox.shrink();
        }

        final rawMatches = soccerProvider.playableHeroMatches(channelProvider);
        if (rawMatches.isEmpty) {
          return const SizedBox.shrink();
        }

        // Priorizar partidos del equipo favorito, equipos seguidos, país y ligas favoritas
        final matches = List<SoccerMatch>.from(rawMatches);
        if (!soccerPrefs.isEmpty) {
          int priorityOf(SoccerMatch m) {
            final rel = soccerPrefs.relationFor(m);
            if (rel != null) {
              if (rel.isMain) return 3;
              return 2;
            }
            if (soccerPrefs.followsLeague(m.leagueData.id)) return 1;
            return 0;
          }

          matches.sort((a, b) => priorityOf(b).compareTo(priorityOf(a)));
        }

        final liveCount = matches.where((m) => m.isLive).length;
        final horizontalPad = AppResponsive.screenHorizontalPadding(context);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),

            // Header de sección armonizado a Pivote v5.0 (MatchCard intacto)
            Padding(
              padding: horizontalPad,
              child: PivoteSectionHeader(
                title: liveCount > 0 ? 'Partidos en vivo' : 'Partidos de hoy',
                badgeText: '${matches.length}',
                isLive: liveCount > 0,
                actionLabel: widget.onSeeAll != null ? 'Agenda' : null,
                onActionTap: widget.onSeeAll,
              ),
            ),

            const SizedBox(height: 12),

            // Lista horizontal de partidos
            SizedBox(
              height: 232,
              child: ListView.builder(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                padding: horizontalPad,
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final match = matches[index];
                  return MatchCard(
                    match: match,
                    soccerData: soccerProvider.soccerData,
                    onWatchMatch: () => _watchMatch(context, match),
                  );
                },
              ),
            ),

            const SizedBox(height: 10),
          ],
        );
      },
    );
  }

  void _watchMatch(BuildContext context, SoccerMatch match) {
    final channelProvider = Provider.of<ChannelProvider>(
      context,
      listen: false,
    );

    if (match.tvChannels.isEmpty) {
      AppNotifications.showSnackBar(
        context: context,
        message: 'No hay canal disponible para este partido',
        type: AppDialogType.warning,
      );
      return;
    }

    for (var soccerChannel in match.tvChannels) {
      if (soccerChannel.id != null) {
        final channel = channelProvider.getChannelById(soccerChannel.id!);

        if (channel != null) {
          Navigator.push(
            context,
            AppAnimations.createRoute(PlayerScreen(channel: channel)),
          );
          return;
        }
      }
    }

    AppNotifications.showSnackBar(
      context: context,
      message: 'Canal no encontrado en la lista',
      type: AppDialogType.error,
    );
  }
}
