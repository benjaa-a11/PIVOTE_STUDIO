import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

/// Elemento genérico seleccionable (equipo, liga o país).
class PickerItem {
  final String id;
  final String title;
  final String subtitle;
  final String? logoUrl;
  final String? emoji;
  final Object? data;

  const PickerItem({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.logoUrl,
    this.emoji,
    this.data,
  });
}

typedef PickerLoader = Future<List<PickerItem>> Function({bool force});

/// Selector renovado con cabecera fija con difuminación suave, botón atrás siempre
/// accesible, buscador píldora y filas agrupadas con radios `31 / 8`.
class PreferencePickerScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final String searchHint;
  final PickerLoader loader;
  final List<PickerItem> initialSelected;
  final bool multi;
  final int? maxSelection;
  final IconData fallbackIcon;

  const PreferencePickerScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.searchHint,
    required this.loader,
    this.initialSelected = const [],
    this.multi = true,
    this.maxSelection,
    this.fallbackIcon = Icons.shield_outlined,
  });

  @override
  State<PreferencePickerScreen> createState() => _PreferencePickerScreenState();
}

class _PreferencePickerScreenState extends State<PreferencePickerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);
  final Map<String, PickerItem> _selected = {};

  List<PickerItem> _items = const [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    for (final item in widget.initialSelected) {
      _selected[item.id] = item;
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _scrollY.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.loader(force: force);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _tap(PickerItem item) {
    unawaited(HapticFeedback.selectionClick());
    if (!widget.multi) {
      Navigator.of(context).pop(<PickerItem>[item]);
      return;
    }
    setState(() {
      if (_selected.containsKey(item.id)) {
        _selected.remove(item.id);
        return;
      }
      final max = widget.maxSelection;
      if (max != null && _selected.length >= max) {
        showPvToast(context, 'Puedes elegir hasta $max opciones.');
        return;
      }
      _selected[item.id] = item;
    });
  }

  List<PickerItem> get _filtered {
    final q = normalizeSoccerText(_query);
    final base = q.isEmpty
        ? _items
        : _items.where((i) {
            final hay = normalizeSoccerText('${i.title} ${i.subtitle}');
            return q.split(' ').where((t) => t.isNotEmpty).every(hay.contains);
          }).toList();

    if (q.isEmpty && widget.multi && _selected.isNotEmpty) {
      final sel = base.where((i) => _selected.containsKey(i.id)).toList();
      final rest = base.where((i) => !_selected.containsKey(i.id)).toList();
      final missing = _selected.values
          .where((s) => !base.any((b) => b.id == s.id))
          .toList();
      return [...missing, ...sel, ...rest];
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final mq = MediaQuery.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: p.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: p.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.bg1,
      ),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          backgroundColor: p.bg,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isCard = width >= 600;
              final topInset = isCard ? 0.0 : mq.padding.top;
              final bottomInset = isCard ? 0.0 : mq.padding.bottom;
              final sheetRadius =
                  isCard ? 54.0 : (width <= 420 ? 46.0 : 54.0);
              final outerPad = isCard ? (width >= 760 ? 28.0 : 20.0) : 0.0;
              final heroHeight = topInset + 168.0;
              const overlap = 56.0;
              final sheetTop = heroHeight - overlap;

              Widget screen = ColoredBox(
                color: p.bg1,
                child: Stack(
                  children: [
                    // Hero superior
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _scrollY,
                        builder: (context, y, _) {
                          final fade = ((y - 6) / 36).clamp(0.0, 1.0);
                          return _PickerHero(
                            height: heroHeight,
                            topInset: topInset,
                            title: widget.title,
                            subtitle: widget.subtitle,
                            titleOpacity: 1.0 - fade,
                          );
                        },
                      ),
                    ),
                    // Hoja inferior con buscador fijo y lista scrollable
                    Positioned.fill(
                      top: sheetTop,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: p.bg1,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(sheetRadius),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(sheetRadius),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(24, 24, 24, 10),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    PvField(
                                      controller: _searchController,
                                      focusNode: _searchFocus,
                                      hint: widget.searchHint,
                                      textInputAction: TextInputAction.search,
                                      onChanged: (v) =>
                                          setState(() => _query = v),
                                      prefix: Icon(
                                        Icons.search_rounded,
                                        size: 20,
                                        color: p.ink3,
                                      ),
                                      suffix: _query.isNotEmpty
                                          ? PvPress(
                                              scale: 0.9,
                                              onTap: () {
                                                _searchController.clear();
                                                setState(() => _query = '');
                                              },
                                              child: SizedBox(
                                                width: 34,
                                                height: 34,
                                                child: Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                  color: p.ink3,
                                                ),
                                              ),
                                            )
                                          : null,
                                    ),
                                    if (!_loading && _items.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _filtered.length == 1
                                                  ? '1 resultado'
                                                  : '${_filtered.length} disponibles',
                                              style: pvFont(
                                                fontSize: 13.5,
                                                color: p.ink2,
                                              ),
                                            ),
                                            if (widget.multi &&
                                                _selected.isNotEmpty)
                                              Text(
                                                '${_selected.length} seleccionado${_selected.length == 1 ? '' : 's'}',
                                                style: pvFont(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.ink,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Stack(
                                  children: [
                                    NotificationListener<ScrollNotification>(
                                      onNotification: (n) {
                                        if (n.metrics.axis == Axis.vertical) {
                                          final y =
                                              n.metrics.pixels.clamp(0.0, 60.0);
                                          if ((y - _scrollY.value).abs() >
                                              0.5) {
                                            _scrollY.value = y;
                                          }
                                        }
                                        return false;
                                      },
                                      child: _buildBody(
                                        p: p,
                                        bottomInset:
                                            widget.multi ? 8 : bottomInset + 20,
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      left: 0,
                                      right: 0,
                                      child: IgnorePointer(
                                        child: ValueListenableBuilder<double>(
                                          valueListenable: _scrollY,
                                          builder: (context, y, _) {
                                            final t =
                                                (y / 24.0).clamp(0.0, 1.0);
                                            if (t <= 0.01) {
                                              return const SizedBox.shrink();
                                            }
                                            return ClipRect(
                                              child: BackdropFilter(
                                                filter: ui.ImageFilter.blur(
                                                  sigmaX: 10.0 * t,
                                                  sigmaY: 10.0 * t,
                                                ),
                                                child: Container(
                                                  height: 16,
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                      colors: [
                                                        p.bg1.withValues(
                                                            alpha: 0.92 * t),
                                                        p.bg1.withValues(
                                                            alpha: 0.0),
                                                      ],
                                                    ),
                                                    border: Border(
                                                      top: BorderSide(
                                                        color: p.line
                                                            .withValues(
                                                                alpha: t),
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
                                  ],
                                ),
                              ),
                              if (widget.multi)
                                Container(
                                  padding: EdgeInsets.fromLTRB(
                                      24, 8, 24, 18 + bottomInset),
                                  decoration: BoxDecoration(
                                    color: p.bg1,
                                    border: Border(
                                      top: BorderSide(color: p.line, width: 1),
                                    ),
                                  ),
                                  child: PvButton(
                                    marginTop: 0,
                                    label: _selected.isEmpty
                                        ? 'Listo'
                                        : 'Guardar · ${_selected.length} elegido${_selected.length == 1 ? '' : 's'}',
                                    onTap: () => Navigator.of(context)
                                        .pop(_selected.values.toList()),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Cabecera fija con difuminación suave y botón atrás siempre accesible
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _scrollY,
                        builder: (context, y, _) {
                          final t = (y / 36.0).clamp(0.0, 1.0);
                          return PvStickyTopBar(
                            title: widget.title,
                            topInset: topInset,
                            progress: t,
                            showBack: true,
                            centerTitle: true,
                            onBack: () => Navigator.maybePop(context),
                            trailing: PvIconButton(
                              icon: Icons.refresh_rounded,
                              iconSize: 21,
                              tooltip: 'Actualizar lista',
                              surfaceColor: t > 0.45 ? p.bg3 : p.bg1,
                              onTap: () => unawaited(_load(force: true)),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );

              if (isCard) {
                screen = Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: outerPad,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 520,
                        maxHeight: 920,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(54),
                          border: Border.all(color: p.line, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: p.isDark ? 0.55 : 0.08),
                              blurRadius: 40,
                              offset: const Offset(0, 16),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: screen,
                      ),
                    ),
                  ),
                );
              }

              return screen;
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required PvPalette p,
    required double bottomInset,
  }) {
    if (_loading && _items.isEmpty) {
      return ListView.builder(
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 6, 24, bottomInset + 16),
        itemCount: 7,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: p.bg3,
              borderRadius: pvRadiusFor(i, 7),
            ),
          ),
        ),
      );
    }

    if (_error != null && _items.isEmpty) {
      return SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 36, 24, bottomInset + 20),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
              child: Icon(Icons.wifi_off_rounded, size: 32, color: p.ink),
            ),
            const SizedBox(height: 12),
            Text(
              'No se pudo cargar',
              style: pvFont(
                  fontSize: 20, fontWeight: FontWeight.w700, color: p.ink),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: pvFont(fontSize: 15, height: 1.5, color: p.ink2),
            ),
            PvButton(
              label: 'Reintentar',
              onTap: () => unawaited(_load(force: true)),
            ),
          ],
        ),
      );
    }

    final list = _filtered;
    if (list.isEmpty) {
      return SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(24, 42, 24, bottomInset + 20),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
              child: Icon(Icons.search_off_rounded, size: 32, color: p.ink),
            ),
            const SizedBox(height: 12),
            Text(
              'Sin resultados',
              style: pvFont(
                  fontSize: 20, fontWeight: FontWeight.w700, color: p.ink),
            ),
            const SizedBox(height: 8),
            Text(
              'Prueba con otro nombre o revisa la ortografía.',
              textAlign: TextAlign.center,
              style: pvFont(fontSize: 15, height: 1.5, color: p.ink2),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      physics: const ClampingScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(24, 4, 24, bottomInset + 16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final item = list[i];
        return PvRise(
          index: math.min(i, 8),
          child: _PickerRow(
            item: item,
            selected: _selected.containsKey(item.id),
            showCheck: widget.multi,
            fallbackIcon: widget.fallbackIcon,
            borderRadius: pvRadiusFor(i, list.length),
            onTap: () => _tap(item),
          ),
        );
      },
    );
  }
}

class _PickerHero extends StatelessWidget {
  const _PickerHero({
    required this.height,
    required this.topInset,
    required this.title,
    required this.subtitle,
    required this.titleOpacity,
  });

  final double height;
  final double topInset;
  final String title;
  final String subtitle;
  final double titleOpacity;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return SizedBox(
      height: height,
      child: ClipRect(
        child: ColoredBox(
          color: p.bg4,
          child: Stack(
            children: [
              Positioned(
                left: -84,
                top: topInset + 70,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(color: p.bg3, shape: BoxShape.circle),
                ),
              ),
              Positioned(
                right: -70,
                top: topInset + 100,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(color: p.line, shape: BoxShape.circle),
                ),
              ),
              Positioned(
                left: 72,
                right: 72,
                top: topInset + 22,
                child: Opacity(
                  opacity: titleOpacity.clamp(0.0, 1.0),
                  child: Column(
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: pvFont(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.22,
                          color: p.ink,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: pvFont(
                            fontSize: 13.5,
                            color: p.ink2,
                          ),
                        ),
                      ],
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
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.item,
    required this.selected,
    required this.showCheck,
    required this.fallbackIcon,
    required this.borderRadius,
    required this.onTap,
  });

  final PickerItem item;
  final bool selected;
  final bool showCheck;
  final IconData fallbackIcon;
  final BorderRadius borderRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final calm = pvReduceMotion(context);

    Widget leading;
    if (item.emoji != null) {
      leading = Text(item.emoji!, style: const TextStyle(fontSize: 21));
    } else if ((item.logoUrl ?? '').isNotEmpty) {
      leading = CachedNetworkImage(
        imageUrl: item.logoUrl!,
        cacheManager: ImageCacheHelper.logoCacheManager,
        fit: BoxFit.contain,
        memCacheWidth: 120,
        errorWidget: (_, __, ___) =>
            Icon(fallbackIcon, size: 20, color: p.ink3),
      );
    } else {
      leading = Icon(fallbackIcon, size: 20, color: p.ink3);
    }

    return PvPress(
      scale: 0.985,
      onTap: onTap,
      child: AnimatedContainer(
        duration: calm ? Duration.zero : const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.fromLTRB(14, 10, 20, 10),
        decoration: BoxDecoration(
          color: p.bg3,
          borderRadius: borderRadius,
          border: Border.all(
            color: selected ? p.acc : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              padding: const EdgeInsets.all(6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.bg1, shape: BoxShape.circle),
              child: leading,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pvFont(
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pvFont(fontSize: 13, color: p.ink3),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (showCheck)
              AnimatedContainer(
                duration:
                    calm ? Duration.zero : const Duration(milliseconds: 180),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? p.acc : p.bg1,
                ),
                child: selected
                    ? Icon(Icons.check_rounded, size: 15, color: p.on)
                    : null,
              )
            else
              Icon(Icons.chevron_right_rounded, size: 20, color: p.ink3),
          ],
        ),
      ),
    );
  }
}
