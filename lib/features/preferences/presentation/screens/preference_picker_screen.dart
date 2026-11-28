import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Elemento seleccionable ejecutivo (club, competición o selección nacional) — Cero emojis.
class PickerItem {
  final String id;
  final String title;
  final String subtitle;
  final String? logoUrl;
  final String? countryCode;
  final Object? data;

  const PickerItem({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.logoUrl,
    this.countryCode,
    this.data,
  });
}

typedef PickerLoader = Future<List<PickerItem>> Function({bool force});

/// Selector de pantalla completa **Pivote v5.0** con búsqueda instantánea sin tildes,
/// cinta interactiva de seleccionados, insignias vectoriales (cero emojis) y
/// skeletons sincronizados.
class PreferencePickerScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final String searchHint;
  final PickerLoader loader;
  final List<PickerItem> initialSelected;
  final bool multi;
  final int? maxSelection;
  final V5IconKind fallbackIcon;

  const PreferencePickerScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.searchHint,
    required this.loader,
    this.initialSelected = const [],
    this.multi = true,
    this.maxSelection,
    this.fallbackIcon = V5IconKind.shield,
  });

  @override
  State<PreferencePickerScreen> createState() => _PreferencePickerScreenState();
}

class _PreferencePickerScreenState extends State<PreferencePickerScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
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
    _searchFocus.addListener(_onFocusChange);
    unawaited(_load());
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_onFocusChange);
    _searchFocus.dispose();
    _searchController.dispose();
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
    if (!widget.multi) {
      unawaited(HapticFeedback.selectionClick());
      Navigator.of(context).pop(<PickerItem>[item]);
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      if (_selected.containsKey(item.id)) {
        _selected.remove(item.id);
        return;
      }
      final max = widget.maxSelection;
      if (max != null && _selected.length >= max) {
        AppNotifications.showWarning(
          context,
          'Podés elegir hasta $max opciones.',
        );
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
            final hay = normalizeSoccerText(
              '${i.title} ${i.subtitle} ${i.countryCode ?? ''}',
            );
            return q.split(' ').every(hay.contains);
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
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.horizontalPadding(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    final content = SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              // ── Cabecera limpia Pivote v5.0 (Sin botón reload manual) ──
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 12),
                child: Row(
                  children: [
                    ApplePressable(
                      scaleDownFactor: 0.93,
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xCC12121A)
                              : AppTheme.surface1(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.12)
                                : AppTheme.border(context),
                          ),
                        ),
                        child: V5VectorIcon(
                          kind: V5IconKind.chevronLeft,
                          size: 18,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFont.primary(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFont.primary(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_loading && _items.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF14141D)
                              : AppTheme.surface2(context),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.10)
                                : AppTheme.border(context),
                          ),
                        ),
                        child: Text(
                          '${_items.length}',
                          style: AppFont.mono(
                            fontSize: 10.8,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ── Campo de búsqueda con anillo violeta v5.0 ──
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
                child: AnimatedContainer(
                  duration: V5Motion.hover,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF111117)
                        : AppTheme.surface1(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _searchFocus.hasFocus
                          ? V5Colors.focusBorder
                          : (isDark
                              ? V5Colors.fieldBorder
                              : AppTheme.border(context)),
                    ),
                    boxShadow: _searchFocus.hasFocus
                        ? const [
                            BoxShadow(
                              color: V5Colors.focusRing,
                              spreadRadius: 2.5,
                              blurRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      V5VectorIcon(
                        kind: V5IconKind.search,
                        size: 17.5,
                        color: _searchFocus.hasFocus
                            ? V5Colors.violet300
                            : AppTheme.textTertiary(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          contextMenuBuilder:
                              PivoteContextMenu.editableTextBuilder,
                          onChanged: (v) => setState(() => _query = v),
                          style: AppFont.primary(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textPrimary(context),
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            hintText: widget.searchHint,
                            hintStyle: AppFont.primary(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 10,
                            ),
                            child: V5VectorIcon(
                              kind: V5IconKind.close,
                              size: 15,
                              color: AppTheme.textTertiary(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // ── Cinta horizontal de elementos elegidos en modo múltiple ──
              if (widget.multi && _selected.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      itemCount: _selected.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 7),
                      itemBuilder: (context, index) {
                        final sel = _selected.values.elementAt(index);
                        return _SelectedMiniPill(
                          item: sel,
                          fallbackIcon: widget.fallbackIcon,
                          onRemove: () {
                            unawaited(HapticFeedback.selectionClick());
                            setState(() => _selected.remove(sel.id));
                          },
                        );
                      },
                    ),
                  ),
                ),

              // ── Lista o Skeleton sincronizado ──
              Expanded(child: _buildBody(hPad)),

              // ── Barra inferior de confirmación de alto contraste ──
              if (widget.multi)
                ClipRect(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        10,
                        hPad,
                        14 + bottom,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xDD08080C)
                            : AppTheme.bg(context).withValues(alpha: 0.92),
                        border: Border(
                          top: BorderSide(
                            color: isDark
                                ? V5Colors.white.withValues(alpha: 0.08)
                                : AppTheme.border(context),
                          ),
                        ),
                      ),
                      child: ApplePressable(
                        scaleDownFactor: 0.975,
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.of(context)
                            .pop(_selected.values.toList()),
                        child: Container(
                          height: 50,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isDark
                                ? V5Colors.white
                                : AppTheme.accent(context),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              V5VectorIcon(
                                kind: V5IconKind.check,
                                size: 16,
                                strokeWidth: 2.3,
                                color: isDark
                                    ? V5Colors.ctaText
                                    : Colors.white,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _selected.isEmpty
                                    ? 'Guardar selección'
                                    : 'Guardar · ${_selected.length} ${_selected.length == 1 ? 'seleccionado' : 'seleccionados'}',
                                style: AppFont.primary(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? V5Colors.ctaText
                                      : Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: isDark
          ? V5AtmosphereBackdrop(child: content)
          : PivoteAmbientBackdrop(child: content),
    );
  }

  Widget _buildBody(double hPad) {
    if (_loading && _items.isEmpty) {
      return const PivotePreferencePickerSkeleton(itemCount: 8);
    }

    if (_error != null && _items.isEmpty) {
      return Center(
        child: AppStateView.error(
          icon: Icons.wifi_off_rounded,
          title: 'Catálogo sin conexión',
          subtitle: _error!,
          actionLabel: 'Reintentar',
          onAction: () => unawaited(_load(force: true)),
          compact: true,
        ),
      );
    }

    final list = _filtered;
    if (list.isEmpty) {
      return const Center(
        child: AppStateView.empty(
          icon: Icons.search_off_rounded,
          title: 'Sin coincidencias',
          subtitle: 'Probá con otro nombre o verificá la búsqueda.',
          compact: true,
        ),
      );
    }

    return ListView.separated(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 20),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (context, i) {
        final item = list[i];
        return _PickerTile(
          item: item,
          selected: _selected.containsKey(item.id),
          showCheck: widget.multi,
          fallbackIcon: widget.fallbackIcon,
          onTap: () => _tap(item),
        );
      },
    );
  }
}

class _SelectedMiniPill extends StatelessWidget {
  final PickerItem item;
  final V5IconKind fallbackIcon;
  final VoidCallback onRemove;

  const _SelectedMiniPill({
    required this.item,
    required this.fallbackIcon,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    Widget leading;
    if (item.countryCode != null) {
      leading = V5CountryBadge(
        code: item.countryCode,
        size: 20,
        highlighted: true,
      );
    } else if ((item.logoUrl ?? '').isNotEmpty) {
      leading = SizedBox(
        width: 18,
        height: 18,
        child: CachedNetworkImage(
          imageUrl: item.logoUrl!,
          cacheManager: ImageCacheHelper.logoCacheManager,
          fit: BoxFit.contain,
          memCacheWidth: 72,
          errorWidget: (_, __, ___) => V5VectorIcon(
            kind: fallbackIcon,
            size: 13,
            color: V5Colors.violet200,
          ),
        ),
      );
    } else {
      leading = V5VectorIcon(
        kind: fallbackIcon,
        size: 13,
        color: V5Colors.violet200,
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
      decoration: BoxDecoration(
        color: V5Colors.violet500.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: V5Colors.violet400.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? V5Colors.violet200
                    : AppTheme.textPrimary(context),
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: V5VectorIcon(
                kind: V5IconKind.close,
                size: 12,
                color: isDark
                    ? V5Colors.violet200
                    : AppTheme.textSecondary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final PickerItem item;
  final bool selected;
  final bool showCheck;
  final V5IconKind fallbackIcon;
  final VoidCallback onTap;

  const _PickerTile({
    required this.item,
    required this.selected,
    required this.showCheck,
    required this.fallbackIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    Widget leading;
    if (item.countryCode != null) {
      leading = V5CountryBadge(
        code: item.countryCode,
        size: 44,
        highlighted: selected,
      );
    } else {
      leading = Container(
        width: 44,
        height: 44,
        padding: const EdgeInsets.all(7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF151520)
              : AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? V5Colors.violet400.withValues(alpha: 0.50)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.09)
                    : AppTheme.border(context)),
          ),
        ),
        child: (item.logoUrl ?? '').isNotEmpty
            ? CachedNetworkImage(
                imageUrl: item.logoUrl!,
                cacheManager: ImageCacheHelper.logoCacheManager,
                fit: BoxFit.contain,
                memCacheWidth: 120,
                errorWidget: (_, __, ___) => V5VectorIcon(
                  kind: fallbackIcon,
                  size: 19,
                  color: AppTheme.textTertiary(context),
                ),
              )
            : V5VectorIcon(
                kind: fallbackIcon,
                size: 19,
                color: selected
                    ? V5Colors.violet300
                    : AppTheme.textTertiary(context),
              ),
      );
    }

    return ApplePressable(
      scaleDownFactor: 0.985,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: V5Motion.hover,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? (isDark
                  ? const Color(0xFF161124)
                  : AppTheme.accentDim(context))
              : (isDark
                  ? const Color(0xFF0D0D14)
                  : AppTheme.surface1(context)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? V5Colors.violet500.withValues(alpha: 0.62)
                : (isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context)),
            width: selected ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: selected && isDark
                          ? V5Colors.white
                          : AppTheme.textPrimary(context),
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                        color: selected && isDark
                            ? V5Colors.violet300
                            : AppTheme.textTertiary(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (showCheck)
              AnimatedContainer(
                duration: V5Motion.hover,
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? V5Colors.violet600 : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? V5Colors.violet400
                        : (isDark
                            ? V5Colors.white.withValues(alpha: 0.20)
                            : AppTheme.border(context)),
                    width: 1.4,
                  ),
                ),
                child: selected
                    ? const V5VectorIcon(
                        kind: V5IconKind.check,
                        size: 13,
                        strokeWidth: 2.5,
                        color: V5Colors.white,
                      )
                    : null,
              )
            else
              V5VectorIcon(
                kind: selected ? V5IconKind.check : V5IconKind.chevronRight,
                size: 16,
                strokeWidth: selected ? 2.4 : 1.8,
                color: selected
                    ? V5Colors.violet300
                    : AppTheme.textTertiary(context),
              ),
          ],
        ),
      ),
    );
  }
}
