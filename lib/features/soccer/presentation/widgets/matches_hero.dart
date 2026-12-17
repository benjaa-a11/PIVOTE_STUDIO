import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/dialog_styles.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/soccer/presentation/widgets/match_card.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/screens/player_screen.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

class MatchesHero extends StatefulWidget {
  final VoidCallback? onSeeAll;

  const MatchesHero({super.key, this.onSeeAll});

  @override
  State<MatchesHero> createState() => _MatchesHeroState();
}

class _MatchesHeroState extends State<MatchesHero> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<int> _activeIndex = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _activeIndex.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = _cardWidthFor(width);
    final step = cardWidth + 12.0;
    if (step <= 0) return;
    final idx = (_scrollController.offset / step).round();
    if (idx != _activeIndex.value) {
      _activeIndex.value = idx;
    }
  }

  double _cardWidthFor(double screenWidth) {
    if (screenWidth >= 900) return 380.0;
    if (screenWidth >= 600) return 360.0;
    return math.min(380.0, screenWidth - 48.0 - 20.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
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

        final matches = List<SoccerMatch>.from(rawMatches);
        if (!soccerPrefs.isEmpty) {
          int priorityOf(SoccerMatch m) {
            final rel = soccerPrefs.relationFor(m);
            if (rel != null) return rel.isMain ? 3 : 2;
            if (soccerPrefs.followsLeague(m.leagueData.id)) return 1;
            return 0;
          }

          matches.sort((a, b) => priorityOf(b).compareTo(priorityOf(a)));
        }

        final liveCount = matches.where((m) => m.isLive).length;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final cardWidth = _cardWidthFor(screenWidth);
        final calm = pvReduceMotion(context);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // .sh del HTML: título + punto rojo en vivo + "Ver todos"
            Padding(
              padding: const EdgeInsets.fromLTRB(30, 18, 30, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (liveCount > 0) ...[
                          const PvPulseDot(size: 8, color: kPvLiveRed),
                          const SizedBox(width: 7),
                        ],
                        Flexible(
                          child: Text(
                            'Partidos de hoy',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pvFont(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.17,
                              color: p.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onSeeAll != null)
                    PvPress(
                      scale: 0.95,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSeeAll!();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 2, vertical: 6),
                        child: Text(
                          'Ver todos',
                          style: pvFont(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: p.ink2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // .car del HTML
            SizedBox(
              height: 232,
              child: ListView.builder(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final match = matches[index];
                  return MatchCard(
                    match: match,
                    soccerData: soccerProvider.soccerData,
                    width: cardWidth,
                    margin: EdgeInsets.only(
                      right: index == matches.length - 1 ? 0 : 12,
                    ),
                    onWatchMatch: () => _watchMatch(context, match),
                  );
                },
              ),
            ),

            // .dots del HTML
            if (matches.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: ValueListenableBuilder<int>(
                  valueListenable: _activeIndex,
                  builder: (context, active, _) {
                    final clamped = active.clamp(0, matches.length - 1);
                    final dotCount = math.min(matches.length, 10);
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < dotCount; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          AnimatedContainer(
                            duration: calm
                                ? Duration.zero
                                : const Duration(milliseconds: 250),
                            width: (clamped % dotCount) == i ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: (clamped % dotCount) == i ? p.acc : p.bg4,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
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
            pvRoute(PlayerScreen(channel: channel), context: context),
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
