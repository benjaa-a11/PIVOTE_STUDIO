import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_typography.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/home/presentation/widgets/search_radio_tile.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/shared/widgets/common/app_state_views.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

class RadiosScreen extends StatefulWidget {
  const RadiosScreen({super.key});

  @override
  State<RadiosScreen> createState() => _RadiosScreenState();
}

class _RadiosScreenState extends State<RadiosScreen> {
  String _selectedCategory = 'Todas';

  @override
  Widget build(BuildContext context) {
    final radioProvider = context.watch<RadioProvider>();
    final isDark = AppTheme.isDark(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hPad = AppResponsive.screenHorizontalPadding(context);
    final accent = AppTheme.accent(context);

    return Scaffold(
      backgroundColor: isDark ? V5Colors.canvas : AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: RefreshIndicator(
              color: accent,
              backgroundColor: AppTheme.surface1(context),
              edgeOffset: topPad + 12,
              onRefresh: () async {
                unawaited(HapticFeedback.lightImpact());
                await radioProvider.loadRadiosFromFirestore();
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: hPad.add(EdgeInsets.only(top: topPad + 14)),
                    sliver: SliverToBoxAdapter(
                      child: _buildHeader(context, radioProvider.radios.length),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _buildCategoryPills(context, radioProvider),
                  ),
                  SliverPadding(
                    padding: hPad.add(const EdgeInsets.only(top: 14)),
                    sliver: _buildRadiosList(context, radioProvider),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(height: math.max(110, bottomPad + 94)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int totalCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Radio',
            style: AppFont.display(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.55,
              height: 1.12,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            totalCount == 0
                ? 'Emisoras seleccionadas'
                : totalCount == 1
                    ? '1 emisora disponible'
                    : '$totalCount emisoras disponibles',
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPills(BuildContext context, RadioProvider provider) {
    final categories = [
      'Todas',
      'Favoritas',
      ...provider.categories.where((c) => c != 'Todas'),
    ];
    final favCount = provider.radios.where((r) => r.isFavorite).length;

    return SizedBox(
      height: 38,
      child: ListView.separated(
        padding: AppResponsive.screenHorizontalPadding(context),
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = categories[index];
          final isFavPill = cat == 'Favoritas';
          return PivoteFilterPill(
            label: cat,
            count: isFavPill && favCount > 0 ? favCount : null,
            selected: _selectedCategory == cat,
            onTap: () {
              if (_selectedCategory == cat) return;
              unawaited(HapticFeedback.selectionClick());
              setState(() => _selectedCategory = cat);
            },
          );
        },
      ),
    );
  }

  Widget _buildRadiosList(BuildContext context, RadioProvider provider) {
    if ((provider.isLoading || !provider.isInitialized) &&
        provider.radios.isEmpty) {
      return const PivoteRadioListSkeleton(itemCount: 7);
    }

    var list = provider.radios;
    if (_selectedCategory == 'Favoritas') {
      list = list.where((r) => r.isFavorite).toList();
    } else if (_selectedCategory != 'Todas') {
      list = list.where((r) => r.category == _selectedCategory).toList();
    }

    if (list.isEmpty) {
      final isFav = _selectedCategory == 'Favoritas';
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: AppStateView.empty(
            icon: isFav ? Icons.favorite_border_rounded : Icons.radio_rounded,
            title: isFav ? 'Sin emisoras favoritas' : 'No hay emisoras',
            subtitle: isFav
                ? 'Marcá cualquier emisora como favorita para acceder rápido.'
                : 'Probá seleccionando otra categoría.',
            compact: true,
          ),
        ),
      );
    }

    return SliverList.separated(
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) => SearchRadioTile(
        key: ValueKey(list[index].id),
        radio: list[index],
      ),
    );
  }
}
