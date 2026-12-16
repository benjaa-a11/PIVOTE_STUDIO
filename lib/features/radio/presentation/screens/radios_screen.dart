import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/radio/presentation/screens/radio_player_screen.dart';

/// cubic-bezier(.2,.8,.2,1) del prototipo HTML.
const Curve _kRiseCurve = Cubic(0.2, 0.8, 0.2, 1);

class RadiosScreen extends StatefulWidget {
  const RadiosScreen({super.key});

  @override
  State<RadiosScreen> createState() => _RadiosScreenState();
}

class _RadiosScreenState extends State<RadiosScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _listController = ScrollController();

  String _selectedCategory = 'Todas';

  // Controla la animación escalonada de la lista (se repite al cambiar de
  // categoría y al terminar la carga, no al escribir en el buscador).
  int _epoch = 0;
  bool _animateItems = false;
  bool _wasLoading = true;
  Timer? _animTimer;
  final ValueNotifier<double> _listScrollY = ValueNotifier<double>(0);

  @override
  void dispose() {
    _animTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _listController.dispose();
    _listScrollY.dispose();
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

  void _jumpToTop() {
    if (_listController.hasClients) _listController.jumpTo(0);
  }

  void _scheduleAnimationOff() {
    _animTimer?.cancel();
    _animTimer = Timer(
      const Duration(milliseconds: 900),
      () => _animateItems = false,
    );
  }

  void _restartListAnimation() {
    _epoch++;
    _animateItems = true;
    _scheduleAnimationOff();
  }

  void _onSearchChanged(String _) {
    setState(() => _animateItems = false);
    _jumpToTop();
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocus.requestFocus();
    setState(() => _animateItems = false);
    _jumpToTop();
  }

  void _selectCategory(String category) {
    if (_selectedCategory == category) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _selectedCategory = category;
      _restartListAnimation();
    });
    _jumpToTop();
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategory = 'Todas';
      _restartListAnimation();
    });
    _jumpToTop();
  }

  void _toggleFavorite(radio_model.Radio radio) {
    final willBeFavorite = !radio.isFavorite;
    unawaited(HapticFeedback.selectionClick());
    context.read<RadioProvider>().toggleFavorite(radio);
    _showToast(
      context,
      willBeFavorite ? 'Agregada a favoritas' : 'Quitada de favoritas',
      bottom: MediaQuery.paddingOf(context).bottom + 100,
    );
  }

  void _openPlayer(
    radio_model.Radio radio,
    List<radio_model.Radio> queue,
    bool reduce,
  ) {
    unawaited(HapticFeedback.selectionClick());
    FocusScope.of(context).unfocus();
    Navigator.push<void>(
      context,
      _playerRoute(RadioPlayerScreen(radio: radio, queue: queue), reduce),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RadioProvider>();
    final currentRadioId = context.select<AudioManager, String?>(
      (manager) => manager.currentRadio?.id,
    );
    final reduceSetting = context.select<ThemeProvider, bool>(
      (theme) => theme.reduceAnimations,
    );
    final reduce = reduceSetting || MediaQuery.disableAnimationsOf(context);

    final query = _normalize(_searchController.text);
    final allRadios = provider.radios;
    final categories = <String>[
      'Todas',
      'Favoritas',
      ...provider.categories
          .where((category) => category != 'Todas' && category != 'Favoritas'),
    ];
    final favoriteCount = provider.favoriteRadios.length;

    final filteredRadios = allRadios.where((radio) {
      final matchesCategory = _selectedCategory == 'Todas' ||
          (_selectedCategory == 'Favoritas'
              ? radio.isFavorite
              : (radio.category ?? 'Otras') == _selectedCategory);
      final searchable = _normalize(
        '${radio.name} ${radio.frequency} ${radio.category ?? ''}',
      );
      return matchesCategory && (query.isEmpty || searchable.contains(query));
    }).toList()
      ..sort((a, b) => _normalize(a.name).compareTo(_normalize(b.name)));

    final showSkeleton =
        (provider.isLoading || !provider.isInitialized) && allRadios.isEmpty;
    if (_wasLoading && !showSkeleton) _restartListAnimation();
    _wasLoading = showSkeleton;

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final heroHeight = topInset + 150;
    final sheetTop = heroHeight - 56;

    final count = filteredRadios.length;
    final countLabel = showSkeleton
        ? 'Cargando…'
        : (count == 1 ? '1 emisora' : '$count emisoras');

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: _RadioHeroHeader(topInset: topInset, animate: !reduce),
          ),
          Positioned.fill(
            top: sheetTop,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.surface1(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(54),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(54),
                ),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 28),
                  _Rise(
                    index: 0,
                    enabled: !reduce,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: _RadioSearchField(
                            controller: _searchController,
                            focusNode: _searchFocus,
                            onChanged: _onSearchChanged,
                            onClear: _clearSearch,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _RadioCategoryList(
                          categories: categories,
                          selectedCategory: _selectedCategory,
                          favoriteCount: favoriteCount,
                          radios: allRadios,
                          onSelected: _selectCategory,
                        ),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                  _Rise(
                    index: 1,
                    enabled: !reduce,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(30, 10, 30, 12),
                      child: Text(
                        countLabel,
                        style: AppFont.primary(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n.metrics.axis == Axis.vertical) {
                          final y = n.metrics.pixels.clamp(0.0, 48.0);
                          if ((y - _listScrollY.value).abs() > 0.5) {
                            _listScrollY.value = y;
                          }
                        }
                        return false;
                      },
                      child: _buildList(
                        context: context,
                        showSkeleton: showSkeleton,
                        radios: filteredRadios,
                        currentRadioId: currentRadioId,
                        isFavoritesEmpty:
                            _selectedCategory == 'Favoritas' && query.isEmpty,
                        reduce: reduce,
                        bottomPad: math.max(116.0, bottomInset + 100.0),
                      ),
                    ),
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

  Widget _buildList({
    required BuildContext context,
    required bool showSkeleton,
    required List<radio_model.Radio> radios,
    required String? currentRadioId,
    required bool isFavoritesEmpty,
    required bool reduce,
    required double bottomPad,
  }) {
    final padding = EdgeInsets.fromLTRB(24, 6, 24, bottomPad);
    const physics = AlwaysScrollableScrollPhysics(
      parent: ClampingScrollPhysics(),
    );

    final Widget list;
    if (showSkeleton) {
      list = ListView(
        controller: _listController,
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        children: [_RadioListSkeleton(count: 7, animate: !reduce)],
      );
    } else if (radios.isEmpty) {
      list = ListView(
        controller: _listController,
        physics: physics,
        padding: padding,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _RadioEmptyState(
            isFavorites: isFavoritesEmpty,
            onReset: _resetFilters,
          ),
        ],
      );
    } else {
      list = ListView.separated(
        controller: _listController,
        physics: physics,
        padding: padding,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: radios.length,
        separatorBuilder: (_, __) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final radio = radios[index];
          return _Rise(
            key: ValueKey<String>('$_epoch:${radio.id}'),
            index: index,
            stepMs: 28,
            durationMs: 450,
            enabled: _animateItems && !reduce && index < 12,
            child: _RadioStationTile(
              radio: radio,
              isCurrent: currentRadioId == radio.id,
              isFirst: index == 0,
              isLast: index == radios.length - 1,
              onOpen: () => _openPlayer(radio, radios, reduce),
              onFavorite: () => _toggleFavorite(radio),
            ),
          );
        },
      );
    }

    final p = PvPalette.of(context);
    final surface = p.bg1;
    final clear = surface.withValues(alpha: 0);

    return Stack(
      children: [
        Positioned.fill(child: list),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: _listScrollY,
              builder: (context, y, _) {
                final t = (y / 24.0).clamp(0.0, 1.0);
                if (t <= 0.01) {
                  return Container(
                    height: 12,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [surface, clear],
                      ),
                    ),
                  );
                }
                return ClipRect(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: 10.0 * t,
                      sigmaY: 10.0 * t,
                    ),
                    child: Container(
                      height: 18,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            surface.withValues(alpha: 0.92 * t),
                            clear,
                          ],
                        ),
                        border: Border(
                          top: BorderSide(
                            color: p.line.withValues(alpha: t),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 34,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [clear, surface],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Utilidades de animación / feedback
// ---------------------------------------------------------------------------

Route<void> _playerRoute(Widget page, bool reduce) {
  return PageRouteBuilder<void>(
    transitionDuration:
        reduce ? Duration.zero : const Duration(milliseconds: 380),
    reverseTransitionDuration:
        reduce ? Duration.zero : const Duration(milliseconds: 320),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = animation.drive(CurveTween(curve: _kRiseCurve));
      final width = MediaQuery.sizeOf(context).width;
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: curved.drive(
            Tween<Offset>(begin: Offset(34 / width, 0), end: Offset.zero),
          ),
          child: child,
        ),
      );
    },
  );
}

void _showToast(
  BuildContext context,
  String message, {
  required double bottom,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: AppFont.primary(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppTheme.surface1(context),
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.textPrimary(context),
        elevation: 0,
        margin: EdgeInsets.fromLTRB(48, 0, 48, bottom),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        shape: const StadiumBorder(),
        duration: const Duration(milliseconds: 2200),
      ),
    );
}

/// Entrada "rise": fade + subida de 14px con retardo escalonado.
class _Rise extends StatefulWidget {
  const _Rise({
    super.key,
    required this.child,
    this.index = 0,
    this.stepMs = 45,
    this.durationMs = 500,
    this.enabled = true,
  });

  final Widget child;
  final int index;
  final int stepMs;
  final int durationMs;
  final bool enabled;

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 10) * widget.stepMs;
    final total = delay + widget.durationMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1.0, curve: _kRiseCurve),
    );
    if (widget.enabled) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final t = _progress.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Botón sin ripple que se encoge al presionar (como :active del prototipo).
class _PressScale extends StatefulWidget {
  const _PressScale({
    required this.child,
    this.onTap,
    this.pressedScale = 0.92,
  });

  static const Duration _duration = Duration(milliseconds: 150);
  static const Curve _curve = Curves.easeOut;

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: _PressScale._duration,
        curve: _PressScale._curve,
        child: widget.child,
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

// ---------------------------------------------------------------------------
// Cabecera
// ---------------------------------------------------------------------------

class _RadioHeroHeader extends StatelessWidget {
  final double topInset;
  final bool animate;

  const _RadioHeroHeader({required this.topInset, required this.animate});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ColoredBox(
        color: AppTheme.surface4(context),
        child: Stack(
          children: [
            Positioned(
              left: -84,
              top: 70,
              child: _Disc(size: 210, color: AppTheme.surface3(context)),
            ),
            Positioned(
              right: -70,
              top: 100,
              child: _Disc(
                size: 190,
                color: AppTheme.border(context).withValues(alpha: 0.42),
              ),
            ),
            Positioned(
              left: 28,
              right: 28,
              top: topInset + 20,
              child: Text(
                'Radio',
                style: AppFont.primary(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.32,
                  height: 1.1,
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ),
            Positioned(
              left: 28,
              right: 28,
              top: topInset + 66,
              child: Row(
                children: [
                  _PulsingLiveDot(animate: animate),
                  const SizedBox(width: 8),
                  Text(
                    'Emisoras en vivo',
                    style: AppFont.primary(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: AppTheme.textSecondary(context),
                    ),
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
  const _PulsingLiveDot({required this.animate});

  final bool animate;

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _opacity = _controller.drive(
      Tween<double>(begin: 1, end: 0.3).chain(
        CurveTween(curve: Curves.easeInOut),
      ),
    );
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulsingLiveDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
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

// ---------------------------------------------------------------------------
// Buscador
// ---------------------------------------------------------------------------

class _RadioSearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _RadioSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasQuery = controller.text.isNotEmpty;
    const noBorder = InputBorder.none;

    return SizedBox(
      height: 62,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.surface3(context),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 22,
              top: 0,
              bottom: 0,
              child: Center(
                child: Icon(
                  Icons.search_rounded,
                  size: 21,
                  color: AppTheme.textTertiary(context),
                ),
              ),
            ),
            Positioned(
              left: 56,
              right: 60,
              top: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  cursorColor: AppTheme.textPrimary(context),
                  style: AppFont.primary(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: AppTheme.textPrimary(context),
                  ),
                  // Todos los estados del borde en "none" y sin relleno, para
                  // que el tema global no dibuje ninguna línea.
                  decoration: InputDecoration(
                    hintText: 'Buscar emisora o género',
                    hintStyle: AppFont.primary(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: AppTheme.textTertiary(context),
                    ),
                    isCollapsed: true,
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: noBorder,
                    enabledBorder: noBorder,
                    focusedBorder: noBorder,
                    disabledBorder: noBorder,
                    errorBorder: noBorder,
                    focusedErrorBorder: noBorder,
                    counterText: '',
                    hoverColor: Colors.transparent,
                  ),
                ),
              ),
            ),
            if (hasQuery)
              Positioned(
                right: 12,
                top: 12,
                child: _PressScale(
                  onTap: onClear,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppTheme.surface1(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Categorías
// ---------------------------------------------------------------------------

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
    return radios
        .where((radio) => (radio.category ?? 'Otras') == category)
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppTheme.surface1(context);
    final clear = surface.withValues(alpha: 0);

    return SizedBox(
      height: 40,
      child: Stack(
        children: [
          ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final category = categories[index];
              return _RadioCategoryChip(
                label: category,
                count: _countFor(category),
                selected: category == selectedCategory,
                onTap: () => onSelected(category),
              );
            },
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 22,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [surface, clear]),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 22,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [clear, surface]),
                ),
              ),
            ),
          ),
        ],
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
    final ink = AppTheme.textPrimary(context);
    final on = AppTheme.surface1(context);
    const duration = Duration(milliseconds: 200);

    return _PressScale(
      pressedScale: 0.96,
      onTap: () {
        onTap();
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      },
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.ease,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? ink : AppTheme.surface3(context),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedDefaultTextStyle(
              duration: duration,
              style: AppFont.primary(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: selected ? on : ink,
              ),
              child: Text(label),
            ),
            const SizedBox(width: 7),
            AnimatedContainer(
              duration: duration,
              curve: Curves.ease,
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.black.withValues(alpha: 0.14)
                    : AppTheme.surface1(context),
                borderRadius: BorderRadius.circular(9),
              ),
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: AppFont.primary(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: selected ? on : AppTheme.textSecondary(context),
                ),
                child: Text(count.toString()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tile de emisora
// ---------------------------------------------------------------------------

class _RadioStationTile extends StatelessWidget {
  final radio_model.Radio radio;
  final bool isCurrent;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onOpen;
  final VoidCallback onFavorite;

  const _RadioStationTile({
    required this.radio,
    required this.isCurrent,
    required this.isFirst,
    required this.isLast,
    required this.onOpen,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(isFirst ? 31 : 8),
      topRight: Radius.circular(isFirst ? 31 : 8),
      bottomLeft: Radius.circular(isLast ? 31 : 8),
      bottomRight: Radius.circular(isLast ? 31 : 8),
    );

    final subtitle = <String>[
      if ((radio.category ?? '').trim().isNotEmpty) radio.category!.trim(),
      if (radio.frequency.trim().isNotEmpty) radio.frequency.trim(),
    ].join(' · ');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: borderRadius,
      ),
      // El aro de la emisora actual se pinta encima y no cambia el layout.
      foregroundDecoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: isCurrent ? AppTheme.textPrimary(context) : Colors.transparent,
          width: 2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onOpen,
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: AppTheme.surface4(context),
          hoverColor: AppTheme.surface4(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            child: Row(
              children: [
                _RadioArtwork(radio: radio, size: 58, radius: 19),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        radio.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFont.primary(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: AppTheme.textPrimary(context),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              subtitle.isEmpty ? 'Radio en vivo' : subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                color: AppTheme.textTertiary(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onFavorite,
                  child: AnimatedScale(
                    scale: radio.isFavorite ? 1.08 : 1,
                    duration: const Duration(milliseconds: 200),
                    curve: const Cubic(0.3, 1.6, 0.5, 1),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppTheme.surface1(context),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        radio.isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 19,
                        color: AppTheme.textPrimary(context),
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

// ---------------------------------------------------------------------------
// Logo / monograma
// ---------------------------------------------------------------------------

Color _stationColor(String seed) {
  var hash = 0;
  for (final unit in seed.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.68, 0.46).toColor();
}

class _RadioArtwork extends StatelessWidget {
  final radio_model.Radio radio;
  final double size;
  final double radius;

  const _RadioArtwork({
    required this.radio,
    required this.size,
    required this.radius,
  });

  String get _initials {
    final words = radio.name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return 'FM';
    if (words.length > 1 && words[1].isNotEmpty) {
      return (words.first.substring(0, 1) + words[1].substring(0, 1))
          .toUpperCase();
    }
    final length = math.min(2, words.first.length);
    return words.first.substring(0, length).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = radio.logoUrl.trim();
    final hasLogo = url.startsWith('http');
    final monogram = _RadioMonogram(
      initials: _initials,
      seed: radio.name,
      size: size,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: hasLogo
            ? Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Colors.white),
                  // Fondo: la misma imagen en miniatura, estirada. Rellena
                  // los costados de logos no cuadrados sin bordes blancos y
                  // sin usar filtros de blur (barato en listas largas).
                  Positioned.fill(
                    child: CachedNetworkImage(
                      key: ValueKey<String>('bd:$url'),
                      cacheManager: ImageCacheHelper.logoCacheManager,
                      imageUrl: url,
                      fit: BoxFit.cover,
                      memCacheWidth: 24,
                      filterQuality: FilterQuality.medium,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      placeholder: (_, __) => const SizedBox.shrink(),
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                  // Logo completo, sin padding y sin deformar.
                  Positioned.fill(
                    child: CachedNetworkImage(
                      key: ValueKey<String>(url),
                      cacheManager: ImageCacheHelper.logoCacheManager,
                      imageUrl: url,
                      fit: BoxFit.contain,
                      memCacheWidth: size >= 180 ? 640 : 160,
                      fadeInDuration: const Duration(milliseconds: 170),
                      placeholder: (_, __) => Center(
                        child: Icon(
                          Icons.radio_rounded,
                          size: size * 0.34,
                          color: AppTheme.textTertiary(context),
                        ),
                      ),
                      errorWidget: (_, __, ___) => monogram,
                    ),
                  ),
                ],
              )
            : monogram,
      ),
    );
  }
}

class _RadioMonogram extends StatelessWidget {
  final String initials;
  final String seed;
  final double size;

  const _RadioMonogram({
    required this.initials,
    required this.seed,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final base = _stationColor(seed);
    final dark = Color.lerp(base, Colors.black, 0.38)!;
    final fontSize = size >= 150 ? 78.0 : 21.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, dark],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -size * 0.22,
            top: -size * 0.26,
            width: size * 0.7,
            height: size * 0.7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Center(
            child: Text(
              initials,
              maxLines: 1,
              style: AppFont.primary(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: -fontSize * 0.03,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Skeleton / estado vacío
// ---------------------------------------------------------------------------

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.dx);

  final double dx;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * dx, 0, 0);
  }
}

class _RadioListSkeleton extends StatefulWidget {
  const _RadioListSkeleton({required this.count, required this.animate});

  final int count;
  final bool animate;

  @override
  State<_RadioListSkeleton> createState() => _RadioListSkeletonState();
}

class _RadioListSkeletonState extends State<_RadioListSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.surface3(context);
    final highlight = AppTheme.surface4(context);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final gradient = LinearGradient(
          begin: const Alignment(-1, 0),
          end: const Alignment(5, 0),
          colors: [base, highlight, base],
          stops: const [0.3, 0.5, 0.7],
          tileMode: TileMode.repeated,
          transform: _SlideGradient(_controller.value * 3),
        );

        return Column(
          children: [
            for (var i = 0; i < widget.count; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              Container(
                height: 82,
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(i == 0 ? 31 : 8),
                    topRight: Radius.circular(i == 0 ? 31 : 8),
                    bottomLeft:
                        Radius.circular(i == widget.count - 1 ? 31 : 8),
                    bottomRight:
                        Radius.circular(i == widget.count - 1 ? 31 : 8),
                  ),
                ),
              ),
            ],
          ],
        );
      },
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
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 10),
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
              size: 32,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isFavorites ? 'Aún no tienes favoritas' : 'Sin resultados',
            textAlign: TextAlign.center,
            style: AppFont.primary(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              isFavorites
                  ? 'Tocá el corazón de una emisora para guardarla acá.'
                  : 'Probá con otro nombre o seleccioná otra categoría.',
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 15,
                height: 1.5,
                fontWeight: FontWeight.w400,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onReset,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.textPrimary(context),
              foregroundColor: AppTheme.surface1(context),
              elevation: 0,
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: const StadiumBorder(),
              textStyle: AppFont.primary(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Ver todas las emisoras'),
          ),
        ],
      ),
    );
  }
}