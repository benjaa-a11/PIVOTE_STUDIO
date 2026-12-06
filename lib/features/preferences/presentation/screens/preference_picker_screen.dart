import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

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

/// Selector de pantalla completa con búsqueda sin tildes, selección simple o
/// múltiple y estados de carga/error. Devuelve la lista de elementos elegidos.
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
          title: 'LÍMITE',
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
            final hay = normalizeSoccerText('${i.title} ${i.subtitle}');
            return q.split(' ').every(hay.contains);
          }).toList();
    // Seleccionados primero cuando no se está buscando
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
    final hPad = AppResponsive.horizontalPadding(context);
    final accent = AppTheme.accent(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 6, hPad, 0),
                    child: PivoteSubHeader(
                      title: widget.title,
                      subtitle: widget.subtitle,
                      trailing: PivoteIconButton(
                        icon: Icons.refresh_rounded,
                        tooltip: 'Actualizar lista',
                        onTap: () => unawaited(_load(force: true)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppTheme.surface1(context),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppTheme.border(context)),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 13),
                          Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: AppTheme.textTertiary(context),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              contextMenuBuilder:
                                  PivoteContextMenu.editableTextBuilder,
                              onChanged: (v) => setState(() => _query = v),
                              style: AppFont.primary(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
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
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.textTertiary(context),
                                ),
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppTheme.textTertiary(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: _buildBody(hPad, bottom, accent)),
                  if (widget.multi)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        4,
                        hPad,
                        14 + bottom,
                      ),
                      child: ProfileActionButton(
                        label: _selected.isEmpty
                            ? 'Listo'
                            : 'Listo · ${_selected.length} elegido${_selected.length == 1 ? '' : 's'}',
                        onTap: () => Navigator.of(context)
                            .pop(_selected.values.toList()),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(double hPad, double bottom, Color accent) {
    if (_loading && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PivoteLoader(size: 28, strokeWidth: 2.6, color: accent),
            const SizedBox(height: 14),
            Text(
              'Cargando desde la agenda de fútbol…',
              style: AppFont.primary(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null && _items.isEmpty) {
      return Center(
        child: AppStateView.error(
          icon: Icons.wifi_off_rounded,
          title: 'No se pudo cargar',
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
          title: 'Sin resultados',
          subtitle: 'Probá con otro nombre o revisá la ortografía.',
          compact: true,
        ),
      );
    }

    return ListView.separated(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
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

class _PickerTile extends StatelessWidget {
  final PickerItem item;
  final bool selected;
  final bool showCheck;
  final IconData fallbackIcon;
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
    final accent = AppTheme.accent(context);

    Widget leading;
    if (item.emoji != null) {
      leading = Text(item.emoji!, style: const TextStyle(fontSize: 22));
    } else if ((item.logoUrl ?? '').isNotEmpty) {
      leading = CachedNetworkImage(
        imageUrl: item.logoUrl!,
        cacheManager: ImageCacheHelper.logoCacheManager,
        fit: BoxFit.contain,
        memCacheWidth: 120,
        errorWidget: (_, __, ___) => Icon(
          fallbackIcon,
          size: 20,
          color: AppTheme.textTertiary(context),
        ),
      );
    } else {
      leading = Icon(
        fallbackIcon,
        size: 20,
        color: AppTheme.textTertiary(context),
      );
    }

    return ApplePressable(
      scaleDownFactor: 0.98,
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accentDim(context) : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.5)
                : AppTheme.border(context),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme.surface2(context),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppTheme.border(context)),
              ),
              child: leading,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.primary(
                      fontSize: 14.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: selected ? accent : AppTheme.textPrimary(context),
                    ),
                  ),
                  if (item.subtitle.isNotEmpty)
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.primary(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textTertiary(context),
                      ),
                    ),
                ],
              ),
            ),
            if (showCheck)
              AnimatedContainer(
                duration: AppMotion.fast,
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? accent : Colors.transparent,
                  border: Border.all(
                    color: selected ? accent : AppTheme.border(context),
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: AppTheme.onAccent(context),
                      )
                    : null,
              )
            else
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppTheme.textTertiary(context),
              ),
          ],
        ),
      ),
    );
  }
}
