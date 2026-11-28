import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/common/loading_shimmer.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Fila de filtros de categoría de Inicio renovada para **Pivote v5.0**.
///
/// Incluye skeleton sincronizado mientras inicializa el catálogo y centrado
/// horizontal suave al seleccionar una categoría.
class CategoryChipsRow extends StatefulWidget {
  const CategoryChipsRow({super.key});

  @override
  State<CategoryChipsRow> createState() => _CategoryChipsRowState();
}

class _CategoryChipsRowState extends State<CategoryChipsRow> {
  final Map<String, GlobalKey> _chipKeys = {};

  GlobalKey _keyFor(String category) {
    return _chipKeys.putIfAbsent(category, () => GlobalKey());
  }

  void _scrollToCategory(String category) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chipKeys[category]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 280),
          curve: V5Motion.springOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChannelProvider>(
      builder: (context, provider, child) {
        final categories = provider.categories;
        final isPending =
            (!provider.isInitialized || provider.isLoading) &&
            provider.allChannels.isEmpty;

        if (isPending) {
          return const PivoteCategoryChipsSkeleton();
        }

        if (categories.length <= 1) return const SizedBox.shrink();

        return SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: AppResponsive.screenHorizontalPadding(context),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, index) {
              final category = categories[index];
              final isSelected = provider.selectedCategory == category;
              return KeyedSubtree(
                key: _keyFor(category),
                child: PivoteFilterPill(
                  label: category,
                  selected: isSelected,
                  onTap: () {
                    provider.filterByCategory(category);
                    _scrollToCategory(category);
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}
