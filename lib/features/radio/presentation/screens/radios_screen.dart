import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/radio/presentation/screens/radio_player_screen.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';

class RadiosScreen extends StatefulWidget {
  const RadiosScreen({super.key});

  @override
  State<RadiosScreen> createState() => _RadiosScreenState();
}

class _RadiosScreenState extends State<RadiosScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'Todas';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RadioProvider>();
    final currentRadioId = context.select<AudioManager, String?>(
      (manager) => manager.currentRadio?.id,
    );
    final audioStatus = context.select<AudioManager, AudioManagerStatus>(
      (manager) => manager.status,
    );

    final query = _normalize(_searchController.text);
    final allRadios = provider.radios;
    final categories = <String>[
      'Todas',
      'Favoritas',
      ...provider.categories.where((category) => category != 'Todas'),
    ];
    final favoriteCount = provider.favoriteRadios.length;

    final filteredRadios = allRadios.where((radio) {
      final matchesCategory = _selectedCategory == 'Todas' ||
          (_selectedCategory == 'Favoritas'
              ? radio.isFavorite
              : (radio.category ?? 'Otras') == _selectedCategory);
      final searchable =
          _normalize(radio.name + ' ' + radio.frequency + ' ' + (radio.category ?? ''));
      return matchesCategory && (query.isEmpty || searchable.contains(query));
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final heroHeight = topInset + 166;
    final sheetTop = heroHeight - 54;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: _RadioHeroHeader(topInset: topInset),
          ),
          Positioned.fill(
            top: sheetTop,
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.surface1(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(46),
                ),
              ),
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _RadioSearchField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            onClear: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                          const SizedBox(height: 14),
                          _RadioCategoryList(
                            categories: categories,
                            selectedCategory: _selectedCategory,
                            favoriteCount: favoriteCount,
                            radios: allRadios,
                            onSelected: (category) {
                              if (_selectedCategory == category) return;
                              unawaited(HapticFeedback.selectionClick());
                              setState(() => _selectedCategory = category);
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 20, 6, 14),
                            child: Text(
                              filteredRadios.length == 1
                                  ? '1 emisora'
                                  : filteredRadios.length.toString() + ' emisoras',
                              style: AppFont.primary(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if ((provider.isLoading || !provider.isInitialized) &&
                      allRadios.isEmpty)
                    const SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverToBoxAdapter(
                        child: PivoteRadioListSkeleton(itemCount: 7),
                      ),
                    )
                  else if (filteredRadios.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverToBoxAdapter(
                        child: _RadioEmptyState(
                          isFavorites: _selectedCategory == 'Favoritas' &&
                              query.isEmpty,
                          onReset: () {
                            _searchController.clear();
                            setState(() => _selectedCategory = 'Todas');
                          },
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      sliver: SliverList.separated(
                        itemCount: filteredRadios.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final radio = filteredRadios[index];
                          final isCurrent = currentRadioId == radio.id;
                          return _RadioStationTile(
                            key: ValueKey<String>(radio.id),
                            radio: radio,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent &&
                                audioStatus == AudioManagerStatus.playing,
                            isFirst: index == 0,
                            isLast: index == filteredRadios.length - 1,
                            onOpen: () {
                              unawaited(HapticFeedback.selectionClick());
                              Navigator.push(
                                context,
                                AppAnimations.slideUpTransition(
                                  RadioPlayerScreen(radio: radio),
                                ),
                              );
                            },
                            onFavorite: () {
                              unawaited(HapticFeedback.selectionClick());
                              context
                                  .read<RadioProvider>()
                                  .toggleFavorite(radio);
                            },
                          );
                        },
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: math.max(116.0, bottomInset + 100.0),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioHeroHeader extends StatelessWidget {
  final double topInset;

  const _RadioHeroHeader({required this.topInset});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Container(
        color: AppTheme.surface4(context),
        child: Stack(
          children: [
            Positioned(
              left: -82,
              top: topInset + 62,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  color: AppTheme.surface3(context),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              right: -72,
              top: topInset + 88,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  color: AppTheme.border(context).withValues(alpha: 0.42),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              left: 28,
              right: 28,
              top: topInset + 44,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Radio',
                    style: AppFont.primary(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      height: 1.08,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _PulsingLiveDot(),
                      const SizedBox(width: 9),
                      Text(
                        'Emisoras en vivo',
                        style: AppFont.primary(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary(context),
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
}

class _PulsingLiveDot extends StatefulWidget {
  const _PulsingLiveDot();

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
      lowerBound: 0.35,
      upperBound: 1,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: AppTheme.textPrimary(context),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _RadioSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _RadioSearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasQuery = controller.text.isNotEmpty;

    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        children: [
          const SizedBox(width: 21),
          Icon(
            Icons.search_rounded,
            size: 21,
            color: AppTheme.textTertiary(context),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              style: AppFont.primary(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary(context),
              ),
              decoration: InputDecoration(
                hintText: 'Buscar emisora o género',
                hintStyle: AppFont.primary(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textTertiary(context),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (hasQuery)
            Padding(
              padding: const EdgeInsets.only(right: 11),
              child: Material(
                color: AppTheme.surface1(context),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onClear,
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 18),
        ],
      ),
    );
  }
}

class _RadioCategoryList extends StatelessWidget {
  final List<String> categories;
  final String selectedCategory;
  final int favoriteCount;
  final List<radio_model.Radio> radios;
  final ValueChanged<String> onSelected;

  const _RadioCategoryList({
    required this.categories,
    required this.selectedCategory,
    required this.favoriteCount,
    required this.radios,
    required this.onSelected,
  });

  int _countFor(String category) {
    if (category == 'Todas') return radios.length;
    if (category == 'Favoritas') return favoriteCount;
    return radios.where((radio) => radio.category == category).length;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category == selectedCategory;
          return _RadioCategoryChip(
            label: category,
            count: _countFor(category),
            selected: selected,
            onTap: () => onSelected(category),
          );
        },
      ),
    );
  }
}

class _RadioCategoryChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _RadioCategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final selectedColor = AppTheme.textPrimary(context);
    final selectedTextColor = AppTheme.surface1(context);

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.easeOut,
      decoration: BoxDecoration(
        color: selected ? selectedColor : AppTheme.surface3(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppFont.primary(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? selectedTextColor
                        : AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  constraints: const BoxConstraints(minWidth: 19),
                  height: 19,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? selectedTextColor.withValues(alpha: 0.16)
                        : AppTheme.surface1(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    count.toString(),
                    style: AppFont.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? selectedTextColor
                          : AppTheme.textSecondary(context),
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
}

class _RadioStationTile extends StatelessWidget {
  final radio_model.Radio radio;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onOpen;
  final VoidCallback onFavorite;

  const _RadioStationTile({
    super.key,
    required this.radio,
    required this.isCurrent,
    required this.isPlaying,
    required this.isFirst,
    required this.isLast,
    required this.onOpen,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(isFirst ? 30 : 9),
      topRight: Radius.circular(isFirst ? 30 : 9),
      bottomLeft: Radius.circular(isLast ? 30 : 9),
      bottomRight: Radius.circular(isLast ? 30 : 9),
    );

    final subtitleParts = <String>[
      if ((radio.category ?? '').trim().isNotEmpty) radio.category!.trim(),
      if (radio.frequency.trim().isNotEmpty) radio.frequency.trim(),
    ];

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.easeOut,
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: borderRadius,
        border: isCurrent
            ? Border.all(
                color: AppTheme.textPrimary(context),
                width: 1.5,
              )
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 13, 10),
            child: Row(
              children: [
                _RadioArtwork(
                  radio: radio,
                  size: 58,
                  radius: 19,
                  isHero: true,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        radio.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: isPlaying
                                  ? AppTheme.textPrimary(context)
                                  : AppTheme.textTertiary(context),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              subtitleParts.isEmpty
                                  ? 'Radio en vivo'
                                  : subtitleParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textTertiary(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                Material(
                  color: AppTheme.surface1(context),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onFavorite,
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        radio.isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 19,
                        color: radio.isFavorite
                            ? AppTheme.textPrimary(context)
                            : AppTheme.textPrimary(context),
                      ),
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
}

class _RadioArtwork extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final double radius;
  final bool isHero;

  const _RadioArtwork({
    required this.radio,
    required this.size,
    required this.radius,
    this.isHero = false,
  });

  String get _initials {
    final words = radio.name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return 'FM';
    if (words.length > 1 && words[1].isNotEmpty) {
      return (words.first.substring(0, 1) + words[1].substring(0, 1))
          .toUpperCase();
    }
    final length = math.min(2, words.first.length).toInt();
    return words.first.substring(0, length).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = radio.logoUrl.trim().startsWith('http');
    final child = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: hasLogo
            ? Container(
                color: Colors.white,
                padding: EdgeInsets.all(size * 0.10),
                child: CachedNetworkImage(
                  key: ValueKey<String>(radio.logoUrl),
                  cacheManager: ImageCacheHelper.logoCacheManager,
                  imageUrl: radio.logoUrl,
                  fit: BoxFit.contain,
                  memCacheWidth: size >= 180 ? 640 : 160,
                  memCacheHeight: size >= 180 ? 640 : 160,
                  fadeInDuration: const Duration(milliseconds: 170),
                  placeholder: (_, __) => Center(
                    child: Icon(
                      Icons.radio_rounded,
                      size: size * 0.34,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                  errorWidget: (_, __, ___) => _RadioMonogram(
                    initials: _initials,
                    size: size,
                  ),
                ),
              )
            : _RadioMonogram(initials: _initials, size: size),
      ),
    );

    return isHero
        ? Hero(
            tag: 'radio_tile_logo_' + radio.id,
            child: child,
          )
        : child;
  }
}

class _RadioMonogram extends StatelessWidget {
  final String initials;
  final double size;

  const _RadioMonogram({
    required this.initials,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.surface4(context),
      alignment: Alignment.center,
      child: Text(
        initials,
        maxLines: 1,
        style: AppFont.primary(
          fontSize: (size * 0.34).clamp(19.0, 42.0).toDouble(),
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: AppTheme.textPrimary(context),
        ),
      ),
    );
  }
}

class _RadioEmptyState extends StatelessWidget {
  final bool isFavorites;
  final VoidCallback onReset;

  const _RadioEmptyState({
    required this.isFavorites,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 10),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: AppTheme.surface3(context),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              isFavorites
                  ? Icons.favorite_border_rounded
                  : Icons.search_off_rounded,
              size: 31,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isFavorites ? 'Aún no tienes favoritas' : 'Sin resultados',
            textAlign: TextAlign.center,
            style: AppFont.primary(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            isFavorites
                ? 'Tocá el corazón de una emisora para guardarla acá.'
                : 'Probá con otro nombre o seleccioná otra categoría.',
            textAlign: TextAlign.center,
            style: AppFont.primary(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onReset,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.textPrimary(context),
              foregroundColor: AppTheme.surface1(context),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
              shape: const StadiumBorder(),
            ),
            child: const Text('Ver todas las emisoras'),
          ),
        ],
      ),
    );
  }
}
