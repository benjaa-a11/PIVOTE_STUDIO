import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_typography.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/home/data/services/search_service.dart';
import 'package:pivote/features/home/presentation/widgets/search_filter_chips.dart';
import 'package:pivote/features/home/presentation/widgets/search_match_tile.dart';
import 'package:pivote/features/home/presentation/widgets/search_radio_tile.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/features/video/presentation/widgets/channel_card.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late final AnimationController _entranceController;
  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;
  Timer? _debounceTimer;
  bool _reduceMotion = false;

  SearchFilterTab _selectedTab = SearchFilterTab.all;
  List<String> _searchHistory = [];

  // Memoización de resultados para evitar re-evaluar strings en cada frame de animación o foco
  String? _memoQuery;
  List<Channel>? _memoChannelSrc;
  List<Channel> _memoFilteredChannels = const [];
  List<radio_model.Radio>? _memoRadioSrc;
  List<radio_model.Radio> _memoFilteredRadios = const [];
  SoccerData? _memoSoccerSrc;
  List<SoccerMatch> _memoFilteredMatches = const [];

  static const List<({String label, String query, SearchFilterTab? tab})>
      _trendingSuggestions = [
    (label: 'En vivo', query: 'En vivo', tab: SearchFilterTab.soccer),
    (label: 'TyC Sports', query: 'TyC', tab: SearchFilterTab.channels),
    (label: 'ESPN', query: 'ESPN', tab: SearchFilterTab.channels),
    (label: 'Fútbol hoy', query: 'Fútbol', tab: SearchFilterTab.soccer),
    (label: 'Noticias', query: 'Noticias', tab: SearchFilterTab.channels),
    (label: 'Radios', query: 'Radios', tab: SearchFilterTab.radios),
  ];

  static const List<({String name, String subtitle, IconData icon, String type})>
      _quickCategories = [
    (
      name: 'Deportes',
      subtitle: 'Señales deportivas 24/7',
      icon: Icons.sports_soccer_rounded,
      type: 'category',
    ),
    (
      name: 'Noticias',
      subtitle: 'Actualidad en directo',
      icon: Icons.newspaper_rounded,
      type: 'category',
    ),
    (
      name: 'Entretenimiento',
      subtitle: 'Series, cine y variedades',
      icon: Icons.live_tv_rounded,
      type: 'category',
    ),
    (
      name: 'Música',
      subtitle: 'Recitales y videoclips',
      icon: Icons.music_note_rounded,
      type: 'category',
    ),
    (
      name: 'Radios',
      subtitle: 'Emisoras FM y AM',
      icon: Icons.radio_rounded,
      type: 'tab_radios',
    ),
    (
      name: 'Fútbol Hoy',
      subtitle: 'Agenda y marcadores',
      icon: Icons.stadium_rounded,
      type: 'tab_soccer',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _headerFade = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.04),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: V5Motion.springOut,
      ),
    );
    _entranceController.forward();
    _loadHistory();
    _searchFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion != _reduceMotion) {
      _reduceMotion = reduceMotion;
      if (reduceMotion) {
        _entranceController.value = 1;
      } else {
        _entranceController
          ..value = 0
          ..forward();
      }
    }
  }

  Future<void> _loadHistory() async {
    final history = await SearchService.getSearchHistory();
    if (mounted) {
      setState(() => _searchHistory = history);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _entranceController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 85), () {
      if (mounted) setState(() {});
    });
  }

  void _executeSearch(String query, {SearchFilterTab? forceTab}) {
    unawaited(HapticFeedback.selectionClick());
    _searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    if (forceTab != null) {
      _selectedTab = forceTab;
    }
    if (mounted) setState(() {});
    if (query.trim().isNotEmpty) {
      unawaited(
        SearchService.saveSearchQuery(query.trim()).then((_) => _loadHistory()),
      );
    }
    _searchFocusNode.unfocus();
  }

  void _clearSearch() {
    unawaited(HapticFeedback.selectionClick());
    _searchController.clear();
    setState(() => _selectedTab = SearchFilterTab.all);
    context.read<ChannelProvider>().clearFilters();
  }

  Future<void> _removeHistoryItem(String item) async {
    unawaited(HapticFeedback.selectionClick());
    await SearchService.removeSearchQuery(item);
    await _loadHistory();
  }

  Future<void> _confirmClearAllHistory() async {
    final confirmed = await AppDialogs.showConfirm(
      context: context,
      title: '¿Borrar búsquedas recientes?',
      message:
          'Se eliminará todo tu historial de búsqueda guardado en este dispositivo.',
      confirmLabel: 'Borrar todo',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      type: AppDialogType.warning,
    );

    if (confirmed == true && mounted) {
      await SearchService.clearSearchHistory();
      await _loadHistory();
      if (mounted) {
        AppNotifications.showInfo(context, 'Historial de búsqueda borrado');
      }
    }
  }

  /// Normaliza tildes y mayúsculas para que "futbol", "musica", "atletico", etc.
  /// encuentren coincidencias exactas sin exigir acentos.
  static String _normalize(String input) {
    if (input.isEmpty) return '';
    return input
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ì', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ò', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        .trim();
  }

  static int _scoreMatch({
    required String primary,
    required String secondary,
    required String normalizedQuery,
    required List<String> tokens,
    int bonus = 0,
  }) {
    final normPrimary = _normalize(primary);
    final normSecondary = _normalize(secondary);
    final combined = '$normPrimary $normSecondary';

    for (final token in tokens) {
      if (!combined.contains(token)) return 0;
    }

    var score = 10 + bonus;
    if (normPrimary == normalizedQuery) {
      score += 100;
    } else if (normPrimary.startsWith(normalizedQuery)) {
      score += 65;
    } else if (normPrimary.contains(normalizedQuery)) {
      score += 40;
    } else if (normSecondary.contains(normalizedQuery)) {
      score += 20;
    }
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final channelProvider = context.watch<ChannelProvider>();
    final radioProvider = context.watch<RadioProvider>();
    final soccerProvider = context.watch<SoccerProvider>();

    final query = _searchController.text.trim();
    final isSearching = query.isNotEmpty;

    final allChannels = channelProvider.allChannels;
    final allRadios = radioProvider.radios;
    final soccerData = soccerProvider.soccerData;

    if (_memoQuery != query || !identical(_memoChannelSrc, allChannels)) {
      _memoChannelSrc = allChannels;
      _memoFilteredChannels = _getFilteredChannels(allChannels, query);
    }
    if (_memoQuery != query || !identical(_memoRadioSrc, allRadios)) {
      _memoRadioSrc = allRadios;
      _memoFilteredRadios = _getFilteredRadios(allRadios, query);
    }
    if (_memoQuery != query || !identical(_memoSoccerSrc, soccerData)) {
      _memoSoccerSrc = soccerData;
      _memoFilteredMatches = _getFilteredMatches(soccerData, query);
    }
    _memoQuery = query;

    final filteredChannels = _memoFilteredChannels;
    final filteredRadios = _memoFilteredRadios;
    final filteredMatches = _memoFilteredMatches;

    final totalCount =
        filteredChannels.length + filteredRadios.length + filteredMatches.length;

    final isAnySyncing = (!channelProvider.isInitialized ||
            channelProvider.isLoading) ||
        (!radioProvider.isInitialized || radioProvider.isLoading) ||
        (soccerProvider.isLoading && soccerProvider.soccerData == null);

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          context.read<ChannelProvider>().searchChannels('');
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        body: PivoteAmbientBackdrop(
          child: SafeArea(
            bottom: false,
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: Column(
                    children: [
                      FadeTransition(
                        opacity: _headerFade,
                        child: SlideTransition(
                          position: _headerSlide,
                          child: _buildSearchHeader(
                            context: context,
                            isSearching: isSearching,
                            liveMatchesCount: soccerProvider.liveMatchesCount,
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: V5Motion.springOut,
                        alignment: Alignment.topCenter,
                        child: isSearching
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 4),
                                  SearchFilterChips(
                                    selectedTab: _selectedTab,
                                    totalCount: totalCount,
                                    channelsCount: filteredChannels.length,
                                    radiosCount: filteredRadios.length,
                                    soccerCount: filteredMatches.length,
                                    onTabSelected: (tab) {
                                      unawaited(HapticFeedback.selectionClick());
                                      setState(() => _selectedTab = tab);
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          switchInCurve: AppAnimations.appleSpringEase,
                          switchOutCurve: Curves.easeInCubic,
                          child: isSearching
                              ? _buildSearchResults(
                                  context: context,
                                  query: query,
                                  channels: filteredChannels,
                                  radios: filteredRadios,
                                  matches: filteredMatches,
                                  soccerData: soccerProvider.soccerData,
                                  isSyncing: isAnySyncing,
                                )
                              : _buildDiscoveryView(
                                  context: context,
                                  channelProvider: channelProvider,
                                  radioProvider: radioProvider,
                                  soccerProvider: soccerProvider,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Channel> _getFilteredChannels(List<Channel> channels, String query) {
    final normQ = _normalize(query);
    if (normQ.isEmpty) return channels;
    if (normQ == 'tv' || normQ == 'canales') return channels;

    final tokens =
        normQ.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final scored = <({Channel item, int score})>[];

    for (final c in channels) {
      final s = _scoreMatch(
        primary: c.name,
        secondary: '${c.category} ${c.description}',
        normalizedQuery: normQ,
        tokens: tokens,
      );
      if (s > 0) {
        scored.add((item: c, score: s));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.item).toList();
  }

  List<radio_model.Radio> _getFilteredRadios(
    List<radio_model.Radio> radios,
    String query,
  ) {
    final normQ = _normalize(query);
    if (normQ.isEmpty) return radios;
    if (normQ == 'radio' ||
        normQ == 'radios' ||
        normQ == 'fm' ||
        normQ == 'am') {
      return radios;
    }

    final tokens =
        normQ.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final scored = <({radio_model.Radio item, int score})>[];

    for (final r in radios) {
      final s = _scoreMatch(
        primary: r.name,
        secondary: '${r.frequency} ${r.category ?? ''}',
        normalizedQuery: normQ,
        tokens: tokens,
        bonus: r.isFavorite ? 5 : 0,
      );
      if (s > 0) {
        scored.add((item: r, score: s));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.item).toList();
  }

  List<SoccerMatch> _getFilteredMatches(SoccerData? soccerData, String query) {
    if (soccerData == null) return const [];
    final normQ = _normalize(query);
    if (normQ.isEmpty) return const [];

    if (normQ == 'futbol' ||
        normQ == 'partidos' ||
        normQ == 'hoy' ||
        normQ == 'en vivo' ||
        normQ == 'vivo') {
      final all = List<SoccerMatch>.from(soccerData.matches);
      if (normQ == 'en vivo' || normQ == 'vivo') {
        final liveOnly = all.where((m) => m.isLive).toList();
        if (liveOnly.isNotEmpty) return liveOnly;
      }
      all.sort((a, b) {
        if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
        if (a.isScheduled != b.isScheduled) return a.isScheduled ? -1 : 1;
        return 0;
      });
      return all;
    }

    final tokens =
        normQ.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final scored = <({SoccerMatch item, int score})>[];

    for (final m in soccerData.matches) {
      final leagueName = m.leagueData.name.isNotEmpty
          ? m.leagueData.name
          : soccerData.leagues
              .firstWhere(
                (l) => l.id == m.leagueId,
                orElse: () => SoccerLeague(
                  id: '',
                  name: '',
                  country: '',
                  shortName: '',
                ),
              )
              .name;
      final channelNames = m.tvChannels.map((c) => c.name).join(' ');

      final s = _scoreMatch(
        primary: '${m.homeTeam} ${m.awayTeam}',
        secondary:
            '$leagueName ${m.leagueData.country} ${m.stageRound} $channelNames',
        normalizedQuery: normQ,
        tokens: tokens,
        bonus: m.isLive ? 25 : (m.isScheduled ? 10 : 0),
      );
      if (s > 0) {
        scored.add((item: m, score: s));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.item).toList();
  }

  Widget _buildSearchHeader({
    required BuildContext context,
    required bool isSearching,
    required int liveMatchesCount,
  }) {
    final hasFocus = _searchFocusNode.hasFocus;
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);

    return Padding(
      padding: hPad.add(const EdgeInsets.only(top: 10, bottom: 8)),
      child: Row(
        children: [
          PivoteIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: 17,
            tooltip: 'Volver',
            onTap: () {
              context.read<ChannelProvider>().searchChannels('');
              Navigator.pop(context);
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedContainer(
              duration: AppMotion.fast,
              curve: V5Motion.springOut,
              height: 48,
              decoration: BoxDecoration(
                color: hasFocus
                    ? (isDark
                        ? V5Colors.obsidian.withValues(alpha: 0.92)
                        : AppTheme.surface1(context))
                    : (isDark
                        ? V5Colors.canvas.withValues(alpha: 0.92)
                        : AppTheme.surface1(context).withValues(alpha: 0.90)),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: hasFocus
                    ? AppShadows.glow(accent, alpha: 0.22)
                    : AppShadows.card(context),
              ),
              child: CustomPaint(
                foregroundPainter: LiquidGlassRimPainter(
                  borderRadius: AppRadius.pill,
                  isDark: isDark,
                  tintColor: hasFocus ? accent : null,
                  intensity: hasFocus ? 1.25 : 0.95,
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Hero(
                      tag: 'search_icon',
                      child: Material(
                        type: MaterialType.transparency,
                        child: AnimatedScale(
                          scale: hasFocus ? 1.08 : 1.0,
                          duration: AppMotion.fast,
                          child: V5VectorIcon(
                            kind: V5IconKind.search,
                            size: 18.5,
                            strokeWidth: 1.9,
                            color: hasFocus
                                ? accent
                                : AppTheme.textTertiary(context),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        onChanged: _onQueryChanged,
                        onSubmitted: _executeSearch,
                        textInputAction: TextInputAction.search,
                        contextMenuBuilder:
                            PivoteContextMenu.editableTextBuilder,
                        cursorColor: accent,
                        style: AppFont.primary(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          hintText: 'Canal, partido, club o emisora...',
                          hintStyle: AppFont.primary(
                            fontSize: 14.2,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textTertiary(context),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(scale: anim, child: child),
                      ),
                      child: isSearching
                          ? Padding(
                              key: const ValueKey('clear_btn'),
                              padding: const EdgeInsets.only(right: 8),
                              child: ApplePressable(
                                scaleDownFactor: 0.88,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                onTap: _clearSearch,
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: AppTheme.surface3(context),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: AppTheme.textSecondary(context),
                                  ),
                                ),
                              ),
                            )
                        : (liveMatchesCount > 0
                            ? Padding(
                                key: const ValueKey('live_pill'),
                                padding: const EdgeInsets.only(right: 8),
                                child: ApplePressable(
                                  scaleDownFactor: 0.94,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  onTap: () => _executeSearch(
                                    'En vivo',
                                    forceTab: SearchFilterTab.soccer,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.dangerDim(context),
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.pill),
                                      border: Border.all(
                                        color: danger.withValues(alpha: 0.36),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _PulsingLiveDot(color: danger),
                                        const SizedBox(width: 5.5),
                                        Text(
                                          '$liveMatchesCount VIVO',
                                          style: AppFont.mono(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: danger,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox(
                                key: ValueKey('empty_trailing'),
                                width: 12,
                              )),
                  ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscoveryView({
    required BuildContext context,
    required ChannelProvider channelProvider,
    required RadioProvider radioProvider,
    required SoccerProvider soccerProvider,
  }) {
    final soccerData = soccerProvider.soccerData;
    final soccerSyncing = soccerData == null &&
        soccerProvider.error == null &&
        (soccerProvider.isLoading || soccerProvider.lastFetchedAt == null);

    final liveOrScheduledMatches = soccerData != null
        ? (soccerData.matches
                .where((m) =>
                    (m.isLive || m.isScheduled) &&
                    !m.shouldRemoveFromHero &&
                    !m.isAutoFinished)
                .toList()
              ..sort((a, b) {
                if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
                return 0;
              }))
            .take(3)
            .toList()
        : <SoccerMatch>[];

    final channelsLoading =
        (channelProvider.isLoading || !channelProvider.isInitialized) &&
            channelProvider.allChannels.isEmpty;
    final radiosLoading =
        (radioProvider.isLoading || !radioProvider.isInitialized) &&
            radioProvider.radios.isEmpty;

    final topChannels = channelProvider.allChannels.take(6).toList();
    final topRadios = radioProvider.radios.take(4).toList();
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= 720;

    return CustomScrollView(
      key: const ValueKey('discovery'),
      physics: const ClampingScrollPhysics(),
      slivers: [
        // Sugerencias rápidas
        SliverPadding(
          padding: hPad.add(const EdgeInsets.only(top: 8, bottom: 4)),
          sliver: SliverToBoxAdapter(
            child: AppAnimations.staggeredSlideIn(
              index: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tendencias',
                    style: AppFont.primary(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: Row(
                      children: [
                        for (var i = 0;
                            i < _trendingSuggestions.length;
                            i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          ApplePressable(
                            scaleDownFactor: 0.94,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            onTap: () => _executeSearch(
                              _trendingSuggestions[i].query,
                              forceTab: _trendingSuggestions[i].tab,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.surface1(context),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                border: Border.all(
                                  color: AppTheme.border(context),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.trending_up_rounded,
                                    size: 13.5,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _trendingSuggestions[i].label,
                                    style: AppFont.primary(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
        ),

        if (_searchHistory.isNotEmpty)
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 4)),
            sliver: SliverToBoxAdapter(
              child: AppAnimations.staggeredSlideIn(
                index: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PivoteSectionHeader(
                      title: 'Búsquedas recientes',
                      trailing: ApplePressable(
                        scaleDownFactor: 0.94,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        onTap: _confirmClearAllHistory,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerDim(context),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: danger.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Text(
                            'Limpiar',
                            style: AppFont.primary(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: danger,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _searchHistory.map((item) {
                        return ApplePressable(
                          scaleDownFactor: 0.96,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          onTap: () => _executeSearch(item),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.surface1(context),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border:
                                  Border.all(color: AppTheme.border(context)),
                            ),
                            padding: const EdgeInsets.fromLTRB(11, 7, 7, 7),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.history_rounded,
                                  size: 14,
                                  color: AppTheme.textTertiary(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  item,
                                  style: AppFont.primary(
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary(context),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () => _removeHistoryItem(item),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: AppTheme.surface2(context),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 12,
                                      color: AppTheme.textTertiary(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          ),

        // Explorar por categoría
        SliverPadding(
          padding: hPad.add(
            const EdgeInsets.only(top: 4, bottom: 12),
          ),
          sliver: const SliverToBoxAdapter(
            child: PivoteSectionHeader(title: 'Explorar en Pivote'),
          ),
        ),
        SliverPadding(
          padding: hPad,
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: screenW >= 780 ? 3 : 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: screenW >= 780 ? 2.6 : 2.25,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final cat = _quickCategories[index];
                final isHighlight = cat.type == 'tab_soccer';
                final glow = isHighlight ? danger : accent;

                return AppAnimations.staggeredSlideIn(
                  index: index,
                  delay: const Duration(milliseconds: 35),
                  child: PivoteDiffusedCard(
                    borderRadius: AppRadius.card,
                    glowColor: glow,
                    glowAlignment: const Alignment(-0.85, -0.65),
                    glowOpacity: 0.95,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    onTap: () {
                      if (cat.type == 'tab_radios') {
                        _executeSearch(
                          'Radios',
                          forceTab: SearchFilterTab.radios,
                        );
                      } else if (cat.type == 'tab_soccer') {
                        _executeSearch(
                          'Fútbol',
                          forceTab: SearchFilterTab.soccer,
                        );
                      } else {
                        _executeSearch(
                          cat.name,
                          forceTab: SearchFilterTab.channels,
                        );
                      }
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isHighlight
                                ? AppTheme.dangerDim(context)
                                : AppTheme.accentDim(context),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: glow.withValues(alpha: 0.28),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(cat.icon, size: 19, color: glow),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFont.primary(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                cat.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFont.primary(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textTertiary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
              childCount: _quickCategories.length,
            ),
          ),
        ),

        // Partidos destacados (con skeleton limpio mientras carga)
        if (soccerSyncing) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: const SliverToBoxAdapter(
              child: PivoteSectionHeader(title: 'Partidos de hoy'),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: SliverList.separated(
              itemCount: 2,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, __) => const LoadingShimmer(
                width: double.infinity,
                height: 108,
                borderRadius: AppRadius.card,
              ),
            ),
          ),
        ] else if (liveOrScheduledMatches.isNotEmpty && soccerData != null) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: SliverToBoxAdapter(
              child: PivoteSectionHeader(
                title: 'Partidos de hoy',
                badgeText: '${liveOrScheduledMatches.length}',
                isLive: liveOrScheduledMatches.any((m) => m.isLive),
                actionLabel: 'Ver todos',
                onActionTap: () => _executeSearch(
                  'Fútbol',
                  forceTab: SearchFilterTab.soccer,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: SliverList.separated(
              itemCount: liveOrScheduledMatches.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) => AppAnimations.staggeredSlideIn(
                index: index,
                delay: const Duration(milliseconds: 40),
                child: SearchMatchTile(
                  match: liveOrScheduledMatches[index],
                  soccerData: soccerData,
                ),
              ),
            ),
          ),
        ],

        // Canales recomendados (ya ordenados por uso del usuario)
        if (channelsLoading) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: const SliverToBoxAdapter(
              child: PivoteSectionHeader(title: 'Canales recomendados'),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: const PivoteChannelGridSkeleton(itemCount: 4),
          ),
        ] else if (topChannels.isNotEmpty) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: SliverToBoxAdapter(
              child: PivoteSectionHeader(
                title: 'Canales para vos',
                badgeText: '${channelProvider.allChannels.length}',
                actionLabel: 'Ver todos',
                onActionTap: () => _executeSearch(
                  'Canales',
                  forceTab: SearchFilterTab.channels,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: SliverGrid(
              gridDelegate: AppResponsive.channelGridDelegate(
                context,
                aspectRatio: 1.12,
                spacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => AppAnimations.staggeredSlideIn(
                  index: index,
                  delay: const Duration(milliseconds: 30),
                  child: ChannelCard(channel: topChannels[index]),
                ),
                childCount: topChannels.length,
              ),
            ),
          ),
        ],

        // Radios destacadas
        if (radiosLoading) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: const SliverToBoxAdapter(
              child: PivoteSectionHeader(title: 'Radios destacadas'),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: const PivoteRadioListSkeleton(itemCount: 3),
          ),
        ] else if (topRadios.isNotEmpty) ...[
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 22, bottom: 12)),
            sliver: SliverToBoxAdapter(
              child: PivoteSectionHeader(
                title: 'Radios destacadas',
                badgeText: '${radioProvider.radios.length}',
                actionLabel: 'Ver todas',
                onActionTap: () => _executeSearch(
                  'Radios',
                  forceTab: SearchFilterTab.radios,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: hPad,
            sliver: isWide
                ? SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 76,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => AppAnimations.staggeredSlideIn(
                        index: index,
                        delay: const Duration(milliseconds: 35),
                        child: SearchRadioTile(radio: topRadios[index]),
                      ),
                      childCount: topRadios.length,
                    ),
                  )
                : SliverList.separated(
                    itemCount: topRadios.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        AppAnimations.staggeredSlideIn(
                      index: index,
                      delay: const Duration(milliseconds: 35),
                      child: SearchRadioTile(radio: topRadios[index]),
                    ),
                  ),
          ),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 44)),
      ],
    );
  }

  Widget _buildSearchResults({
    required BuildContext context,
    required String query,
    required List<Channel> channels,
    required List<radio_model.Radio> radios,
    required List<SoccerMatch> matches,
    required SoccerData? soccerData,
    required bool isSyncing,
  }) {
    final totalResults = channels.length + radios.length + matches.length;
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    if (totalResults == 0 && isSyncing) {
      return CustomScrollView(
        key: const ValueKey('results_syncing'),
        physics: const ClampingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: hPad.add(const EdgeInsets.only(top: 12)),
            sliver: const PivoteChannelGridSkeleton(itemCount: 6),
          ),
        ],
      );
    }

    if (totalResults == 0) {
      return AppStateView.empty(
        key: const ValueKey('no_results'),
        icon: Icons.search_off_rounded,
        title: 'Sin resultados para "$query"',
        subtitle:
            'Probá con otra palabra clave, equipo o explorá las categorías.',
        actionLabel: 'Limpiar búsqueda',
        actionIcon: Icons.refresh_rounded,
        onAction: _clearSearch,
      );
    }

    Widget buildRadioSliver(List<radio_model.Radio> items) {
      if (isWide) {
        return SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 12,
            mainAxisExtent: 76,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => AppAnimations.staggeredSlideIn(
              index: index.clamp(0, 8),
              delay: const Duration(milliseconds: 28),
              child: SearchRadioTile(radio: items[index]),
            ),
            childCount: items.length,
          ),
        );
      }
      return SliverList.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => AppAnimations.staggeredSlideIn(
          index: index.clamp(0, 8),
          delay: const Duration(milliseconds: 28),
          child: SearchRadioTile(radio: items[index]),
        ),
      );
    }

    return CustomScrollView(
      key: ValueKey('results_${_selectedTab.name}_$totalResults'),
      physics: const ClampingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: hPad.add(const EdgeInsets.only(top: 4, bottom: 12)),
            child: Row(
              children: [
                Text(
                  '$totalResults ${totalResults == 1 ? 'resultado' : 'resultados'} para ',
                  style: AppFont.primary(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
                Flexible(
                  child: Text(
                    '"$query"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_selectedTab == SearchFilterTab.all) ...[
          if (matches.isNotEmpty && soccerData != null) ...[
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(bottom: 10)),
              sliver: SliverToBoxAdapter(
                child: PivoteSectionHeader(
                  title: 'Fútbol y partidos',
                  badgeText: '${matches.length}',
                  isLive: matches.any((m) => m.isLive),
                  actionLabel: matches.length > 3 ? 'Ver todos' : null,
                  onActionTap: matches.length > 3
                      ? () =>
                          setState(() => _selectedTab = SearchFilterTab.soccer)
                      : null,
                ),
              ),
            ),
            SliverPadding(
              padding: hPad,
              sliver: SliverList.separated(
                itemCount: matches.length > 3 ? 3 : matches.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => AppAnimations.staggeredSlideIn(
                  index: index,
                  delay: const Duration(milliseconds: 30),
                  child: SearchMatchTile(
                    match: matches[index],
                    soccerData: soccerData,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
          ],
          if (channels.isNotEmpty) ...[
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(bottom: 10)),
              sliver: SliverToBoxAdapter(
                child: PivoteSectionHeader(
                  title: 'Canales de TV',
                  badgeText: '${channels.length}',
                  actionLabel: channels.length > 6 ? 'Ver todos' : null,
                  onActionTap: channels.length > 6
                      ? () => setState(
                            () => _selectedTab = SearchFilterTab.channels,
                          )
                      : null,
                ),
              ),
            ),
            SliverPadding(
              padding: hPad,
              sliver: SliverGrid(
                gridDelegate: AppResponsive.channelGridDelegate(
                  context,
                  aspectRatio: 1.12,
                  spacing: 12,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => AppAnimations.staggeredSlideIn(
                    index: index,
                    delay: const Duration(milliseconds: 25),
                    child: ChannelCard(channel: channels[index]),
                  ),
                  childCount: channels.length > 6 ? 6 : channels.length,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
          ],
          if (radios.isNotEmpty) ...[
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(bottom: 10)),
              sliver: SliverToBoxAdapter(
                child: PivoteSectionHeader(
                  title: 'Radios emisoras',
                  badgeText: '${radios.length}',
                  actionLabel: radios.length > 4 ? 'Ver todas' : null,
                  onActionTap: radios.length > 4
                      ? () =>
                          setState(() => _selectedTab = SearchFilterTab.radios)
                      : null,
                ),
              ),
            ),
            SliverPadding(
              padding: hPad,
              sliver: buildRadioSliver(
                radios.length > 4 ? radios.take(4).toList() : radios,
              ),
            ),
          ],
        ] else if (_selectedTab == SearchFilterTab.channels) ...[
          if (channels.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppStateView.empty(
                icon: Icons.tv_off_rounded,
                title: 'Sin canales encontrados',
                subtitle: 'No hay canales de TV que coincidan con "$query".',
                compact: true,
              ),
            )
          else
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(top: 4, bottom: 24)),
              sliver: SliverGrid(
                gridDelegate: AppResponsive.channelGridDelegate(
                  context,
                  aspectRatio: 1.12,
                  spacing: 12,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => AppAnimations.staggeredSlideIn(
                    index: index.clamp(0, 10),
                    delay: const Duration(milliseconds: 22),
                    child: ChannelCard(channel: channels[index]),
                  ),
                  childCount: channels.length,
                ),
              ),
            ),
        ] else if (_selectedTab == SearchFilterTab.radios) ...[
          if (radios.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppStateView.empty(
                icon: Icons.radio_rounded,
                title: 'Sin radios encontradas',
                subtitle: 'No hay emisoras que coincidan con "$query".',
                compact: true,
              ),
            )
          else
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(top: 4, bottom: 24)),
              sliver: buildRadioSliver(radios),
            ),
        ] else if (_selectedTab == SearchFilterTab.soccer) ...[
          if (matches.isEmpty || soccerData == null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppStateView.empty(
                icon: Icons.sports_soccer_rounded,
                title: 'Sin partidos encontrados',
                subtitle:
                    'No hay partidos ni equipos que coincidan con "$query".',
                compact: true,
              ),
            )
          else
            SliverPadding(
              padding: hPad.add(const EdgeInsets.only(top: 4, bottom: 24)),
              sliver: SliverList.separated(
                itemCount: matches.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => AppAnimations.staggeredSlideIn(
                  index: index.clamp(0, 8),
                  delay: const Duration(milliseconds: 28),
                  child: SearchMatchTile(
                    match: matches[index],
                    soccerData: soccerData,
                  ),
                ),
              ),
            ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ],
    );
  }
}

class _PulsingLiveDot extends StatefulWidget {
  final Color color;

  const _PulsingLiveDot({required this.color});

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final scale = 0.85 + 0.30 * _ctrl.value;
        final alpha = 0.55 + 0.45 * _ctrl.value;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: alpha),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.45 * _ctrl.value),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
