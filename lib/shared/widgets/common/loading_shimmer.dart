import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/core/theme/v5_design_system.dart';

/// Envoltorio Shimmer **Pivote v5.0** optimizado a 120 fps.
///
/// En modo oscuro emplea un barrido especular obsidiana-amatista (`#14141D` →
/// `#251F33`) que armoniza con el resplandor violeta superior sin saturar, y
/// respeta automáticamente `MediaQuery.disableAnimations` para accesibilidad y tests.
class PivoteShimmer extends StatelessWidget {
  final Widget child;
  final Duration period;

  const PivoteShimmer({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 1280),
  });

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final isDark = AppTheme.isDark(context);

    if (disable) {
      return Opacity(opacity: 0.85, child: child);
    }

    return RepaintBoundary(
      child: Shimmer.fromColors(
        baseColor: isDark ? const Color(0xFF14141D) : AppColors.lightBg2,
        highlightColor: isDark ? const Color(0xFF262034) : AppColors.lightBg1,
        period: period,
        child: child,
      ),
    );
  }
}

/// Bloque óseo individual de alta precisión para esqueletos de Pivote v5.0.
class PivoteShimmerBone extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final bool isCircle;

  const PivoteShimmerBone({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = AppRadius.xs,
    this.isCircle = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return Container(
      width: isCircle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181822) : AppColors.lightBg2,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Bloque rectangular con shimmer (compatibilidad con llamadas existentes).
class LoadingShimmer extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const LoadingShimmer({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = AppRadius.card,
  });

  @override
  Widget build(BuildContext context) {
    return PivoteShimmer(
      child: PivoteShimmerBone(
        width: width,
        height: height,
        borderRadius: borderRadius,
      ),
    );
  }
}

/// Skeleton sincronizado para la fila horizontal de `CategoryChipsRow` en Home.
/// Mantiene la altura exacta de 38px para evitar saltos de layout al hidratar canales.
class PivoteCategoryChipsSkeleton extends StatelessWidget {
  const PivoteCategoryChipsSkeleton({super.key});

  static const List<double> _widths = [72, 92, 82, 68, 86];

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return SizedBox(
      height: 38,
      child: Padding(
        padding: AppResponsive.screenHorizontalPadding(context),
        child: PivoteShimmer(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(
              children: List.generate(_widths.length, (i) {
                return Container(
                  width: _widths[i],
                  height: 36,
                  margin: EdgeInsets.only(
                    right: i < _widths.length - 1 ? AppSpacing.sm : 0,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF16161F) : AppColors.lightBg2,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grilla shimmer compatible con llamadas existentes.
class LoadingShimmerList extends StatelessWidget {
  final int itemCount;
  final double itemHeight;

  const LoadingShimmerList({
    super.key,
    this.itemCount = 6,
    this.itemHeight = 140,
  });

  @override
  Widget build(BuildContext context) {
    return PivoteShimmer(
      child: GridView.builder(
        padding: AppResponsive.screenHorizontalPadding(context)
            .add(const EdgeInsets.symmetric(vertical: 16)),
        physics: const ClampingScrollPhysics(),
        gridDelegate: AppResponsive.channelGridDelegate(context),
        itemCount: itemCount,
        itemBuilder: (context, index) => _ChannelCardSkeleton(index: index),
      ),
    );
  }
}

/// Esqueleto anatómico fiel de `ChannelCard` (escenario del logo + hairline + pie).
class _ChannelCardSkeleton extends StatelessWidget {
  final int index;

  const _ChannelCardSkeleton({this.index = 0});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final titleWidth = switch (index % 3) {
      0 => 104.0,
      1 => 84.0,
      _ => 94.0,
    };
    final subtitleWidth = index.isEven ? 58.0 : 48.0;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D0D13) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.08)
              : AppTheme.border(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (isDark)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.78),
                    radius: 1.0,
                    colors: [
                      V5Colors.violet500.withValues(alpha: 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          PivoteShimmer(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Container(
                      width: 66,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF191924)
                            : AppColors.lightBg2,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.08)
                      : AppTheme.border(context),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  color: isDark
                      ? const Color(0x8809090D)
                      : AppColors.lightBg1.withValues(alpha: 0.85),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PivoteShimmerBone(
                        width: titleWidth,
                        height: 12.5,
                        borderRadius: 5,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          PivoteShimmerBone(
                            width: subtitleWidth,
                            height: 9.5,
                            borderRadius: 4,
                          ),
                          const Spacer(),
                          const PivoteShimmerBone(
                            height: 10,
                            isCircle: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// SliverGrid skeleton para la pantalla de Inicio (Canales en vivo).
class PivoteChannelGridSkeleton extends StatelessWidget {
  final int itemCount;

  const PivoteChannelGridSkeleton({super.key, this.itemCount = 8});

  @override
  Widget build(BuildContext context) {
    return SliverGrid(
      gridDelegate: AppResponsive.channelGridDelegate(
        context,
        aspectRatio: 1.12,
        spacing: 12,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) => _ChannelCardSkeleton(index: index),
        childCount: itemCount,
      ),
    );
  }
}

/// Skeleton horizontal sincronizado fiel al `MatchesHero` mientras cargan los partidos.
class PivoteMatchesHeroSkeleton extends StatelessWidget {
  const PivoteMatchesHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final cardWidth = AppResponsive.heroCardWidth(context);
    final hPad = AppResponsive.screenHorizontalPadding(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: hPad,
          child: const PivoteShimmer(
            child: Row(
              children: [
                PivoteShimmerBone(width: 3.5, height: 17, borderRadius: 4),
                SizedBox(width: 10),
                PivoteShimmerBone(width: 144, height: 17, borderRadius: 6),
                SizedBox(width: 8),
                PivoteShimmerBone(
                  width: 26,
                  height: 18,
                  borderRadius: AppRadius.pill,
                ),
                Spacer(),
                PivoteShimmerBone(
                  width: 72,
                  height: 26,
                  borderRadius: AppRadius.pill,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 232,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: hPad,
            itemCount: 2,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, __) => Container(
              width: cardWidth,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0D0D13)
                    : AppTheme.surface1(context),
                borderRadius: BorderRadius.circular(AppRadius.hero),
                border: Border.all(
                  color: isDark
                      ? V5Colors.white.withValues(alpha: 0.09)
                      : AppTheme.border(context),
                ),
              ),
              child: const PivoteShimmer(
                child: Column(
                  children: [
                    Row(
                      children: [
                        PivoteShimmerBone(
                          width: 20,
                          height: 20,
                          borderRadius: 6,
                        ),
                        SizedBox(width: 8),
                        PivoteShimmerBone(
                          width: 128,
                          height: 12,
                          borderRadius: 5,
                        ),
                        Spacer(),
                        PivoteShimmerBone(
                          width: 58,
                          height: 22,
                          borderRadius: AppRadius.pill,
                        ),
                      ],
                    ),
                    Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            PivoteShimmerBone(height: 52, isCircle: true),
                            SizedBox(height: 9),
                            PivoteShimmerBone(
                              width: 66,
                              height: 11.5,
                              borderRadius: 5,
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            PivoteShimmerBone(
                              width: 68,
                              height: 36,
                              borderRadius: 10,
                            ),
                            SizedBox(height: 6),
                            PivoteShimmerBone(
                              width: 42,
                              height: 10,
                              borderRadius: 4,
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            PivoteShimmerBone(height: 52, isCircle: true),
                            SizedBox(height: 9),
                            PivoteShimmerBone(
                              width: 66,
                              height: 11.5,
                              borderRadius: 5,
                            ),
                          ],
                        ),
                      ],
                    ),
                    Spacer(),
                    PivoteShimmerBone(
                      width: double.infinity,
                      height: 38,
                      borderRadius: 12,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// Skeleton fiel a las tarjetas de ligas y filas limpias de partidos en `FutbolScreen` (Pivote v5.0).
class PivoteFutbolSkeleton extends StatelessWidget {
  final int leagueCount;

  const PivoteFutbolSkeleton({super.key, this.leagueCount = 3});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.screenHorizontalPadding(context);

    return SliverPadding(
      padding: hPad.add(const EdgeInsets.only(bottom: 120)),
      sliver: SliverList.separated(
        itemCount: leagueCount,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (context, idx) {
          final rows = idx == 0 ? 3 : 2;
          return Container(
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0C0C12)
                  : AppTheme.surface1(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? V5Colors.white.withValues(alpha: 0.08)
                    : AppTheme.border(context),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                if (isDark && idx == 0)
                  Positioned(
                    top: -40,
                    left: -40,
                    width: 180,
                    height: 120,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            colors: [
                              V5Colors.violet500.withValues(alpha: 0.10),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                PivoteShimmer(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 13, 14, 12),
                        child: Row(
                          children: [
                            const PivoteShimmerBone(
                              width: 34,
                              height: 34,
                              borderRadius: 10,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  PivoteShimmerBone(
                                    width: idx == 0 ? 156 : 124,
                                    height: 13.5,
                                    borderRadius: 5,
                                  ),
                                  const SizedBox(height: 5),
                                  const PivoteShimmerBone(
                                    width: 76,
                                    height: 10,
                                    borderRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            const PivoteShimmerBone(
                              width: 30,
                              height: 22,
                              borderRadius: AppRadius.pill,
                            ),
                            const SizedBox(width: 8),
                            const PivoteShimmerBone(
                              width: 16,
                              height: 16,
                              borderRadius: 5,
                            ),
                          ],
                        ),
                      ),
                      for (int r = 0; r < rows; r++) ...[
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: isDark
                              ? V5Colors.white.withValues(alpha: 0.07)
                              : AppTheme.border(context),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                          child: Row(
                            children: [
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  PivoteShimmerBone(
                                    width: 48,
                                    height: 20,
                                    borderRadius: 6,
                                  ),
                                  SizedBox(height: 5),
                                  PivoteShimmerBone(
                                    width: 38,
                                    height: 9,
                                    borderRadius: 4,
                                  ),
                                ],
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        const PivoteShimmerBone(
                                          height: 22,
                                          isCircle: true,
                                        ),
                                        const SizedBox(width: 10),
                                        PivoteShimmerBone(
                                          width: r.isEven ? 124 : 104,
                                          height: 12.5,
                                          borderRadius: 5,
                                        ),
                                        const Spacer(),
                                        const PivoteShimmerBone(
                                          width: 16,
                                          height: 15,
                                          borderRadius: 4,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 9),
                                    Row(
                                      children: [
                                        const PivoteShimmerBone(
                                          height: 22,
                                          isCircle: true,
                                        ),
                                        const SizedBox(width: 10),
                                        PivoteShimmerBone(
                                          width: r.isEven ? 98 : 118,
                                          height: 12.5,
                                          borderRadius: 5,
                                        ),
                                        const Spacer(),
                                        const PivoteShimmerBone(
                                          width: 16,
                                          height: 15,
                                          borderRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              const PivoteShimmerBone(
                                width: 12,
                                height: 14,
                                borderRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Skeleton anatómico multicapa para `MatchDetailScreen` (Pivote v5.0).
class PivoteMatchDetailSkeleton extends StatelessWidget {
  const PivoteMatchDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final surface = isDark
        ? const Color(0xFF0C0C12)
        : AppTheme.surface1(context);
    final border = isDark
        ? V5Colors.white.withValues(alpha: 0.08)
        : AppTheme.border(context);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: PivoteShimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    PivoteShimmerBone(width: 148, height: 14, borderRadius: 5),
                    Spacer(),
                    PivoteShimmerBone(
                      width: 62,
                      height: 20,
                      borderRadius: AppRadius.pill,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    PivoteShimmerBone(
                      width: 64,
                      height: 26,
                      borderRadius: AppRadius.pill,
                    ),
                    SizedBox(width: 8),
                    PivoteShimmerBone(
                      width: 72,
                      height: 26,
                      borderRadius: AppRadius.pill,
                    ),
                    SizedBox(width: 8),
                    PivoteShimmerBone(
                      width: 78,
                      height: 26,
                      borderRadius: AppRadius.pill,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (int i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: i.isEven
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  PivoteShimmerBone(
                                    width: i == 0 ? 116 : 96,
                                    height: 12.5,
                                    borderRadius: 5,
                                  ),
                                  const SizedBox(height: 5),
                                  const PivoteShimmerBone(
                                    width: 68,
                                    height: 9.5,
                                    borderRadius: 4,
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: PivoteShimmerBone(
                          width: 44,
                          height: 24,
                          borderRadius: 7,
                        ),
                      ),
                      Expanded(
                        child: i.isOdd
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  PivoteShimmerBone(
                                    width: i == 1 ? 108 : 92,
                                    height: 12.5,
                                    borderRadius: 5,
                                  ),
                                  const SizedBox(height: 5),
                                  const PivoteShimmerBone(
                                    width: 64,
                                    height: 9.5,
                                    borderRadius: 4,
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: const PivoteShimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PivoteShimmerBone(width: 132, height: 14, borderRadius: 5),
                SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: PivoteShimmerBone(height: 58, borderRadius: 12),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: PivoteShimmerBone(height: 58, borderRadius: 12),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: PivoteShimmerBone(height: 58, borderRadius: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Skeleton anatómico para el selector de clubes, ligas y países en `PreferencePickerScreen`.
class PivotePreferencePickerSkeleton extends StatelessWidget {
  final int itemCount;

  const PivotePreferencePickerSkeleton({super.key, this.itemCount = 8});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final hPad = AppResponsive.horizontalPadding(context);

    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (context, index) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0D0D14) : AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? V5Colors.white.withValues(alpha: 0.08)
                : AppTheme.border(context),
          ),
        ),
        child: PivoteShimmer(
          child: Row(
            children: [
              const PivoteShimmerBone(
                width: 44,
                height: 44,
                borderRadius: 12,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PivoteShimmerBone(
                      width: index.isEven ? 148 : 118,
                      height: 14,
                      borderRadius: 5,
                    ),
                    const SizedBox(height: 6),
                    PivoteShimmerBone(
                      width: index.isEven ? 88 : 104,
                      height: 10.5,
                      borderRadius: 4,
                    ),
                  ],
                ),
              ),
              const PivoteShimmerBone(height: 22, isCircle: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton fiel a `SearchRadioTile` para `RadiosScreen` (Pivote v5.0).
class PivoteRadioListSkeleton extends StatelessWidget {
  final int itemCount;

  const PivoteRadioListSkeleton({super.key, this.itemCount = 7});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0C0C12)
                : AppTheme.surface1(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? V5Colors.white.withValues(alpha: 0.085)
                  : AppTheme.border(context),
            ),
          ),
          child: PivoteShimmer(
            child: Row(
              children: [
                const PivoteShimmerBone(
                  width: 50,
                  height: 50,
                  borderRadius: 13,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PivoteShimmerBone(
                        width: index.isEven ? 144 : 118,
                        height: 14,
                        borderRadius: 5,
                      ),
                      const SizedBox(height: 7),
                      const PivoteShimmerBone(
                        width: 96,
                        height: 11,
                        borderRadius: 4,
                      ),
                    ],
                  ),
                ),
                const PivoteShimmerBone(height: 20, isCircle: true),
                const SizedBox(width: 12),
                const PivoteShimmerBone(height: 36, isCircle: true),
              ],
            ),
          ),
        ),
        childCount: itemCount,
      ),
    );
  }
}

/// Skeleton fiel a las filas de canales en `HistoryScreen`.
class PivoteHistorySkeleton extends StatelessWidget {
  final int itemCount;

  const PivoteHistorySkeleton({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: PivoteShimmer(
        child: Column(
          children: [
            for (int i = 0; i < itemCount; i++) ...[
              if (i > 0)
                Divider(height: 1, thickness: 1, color: AppTheme.border(context)),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    const PivoteShimmerBone(
                      width: 42,
                      height: 42,
                      borderRadius: AppRadius.sm,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PivoteShimmerBone(
                            width: i.isEven ? 136 : 108,
                            height: 14,
                            borderRadius: 6,
                          ),
                          const SizedBox(height: 6),
                          const PivoteShimmerBone(
                            width: 78,
                            height: 11,
                            borderRadius: 5,
                          ),
                        ],
                      ),
                    ),
                    const PivoteShimmerBone(height: 20, isCircle: true),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Skeleton anatómico para la guía EPG en `PlayerScreen` (Pivote v5.0).
class PivoteProgramGuideSkeleton extends StatelessWidget {
  const PivoteProgramGuideSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E0E14) : AppTheme.surface1(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? V5Colors.white.withValues(alpha: 0.09)
              : AppTheme.border(context),
        ),
      ),
      child: const PivoteShimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PivoteShimmerBone(width: 28, height: 28, borderRadius: 8),
                SizedBox(width: 10),
                PivoteShimmerBone(width: 148, height: 14, borderRadius: 5),
                Spacer(),
                PivoteShimmerBone(height: 24, isCircle: true),
              ],
            ),
            SizedBox(height: 16),
            Row(
              children: [
                PivoteShimmerBone(width: 92, height: 22, borderRadius: 7),
                SizedBox(width: 10),
                Expanded(
                  child: PivoteShimmerBone(height: 13.5, borderRadius: 5),
                ),
              ],
            ),
            SizedBox(height: 12),
            Row(
              children: [
                PivoteShimmerBone(width: 56, height: 22, borderRadius: 7),
                SizedBox(width: 10),
                Expanded(
                  child: PivoteShimmerBone(height: 12.5, borderRadius: 5),
                ),
              ],
            ),
            SizedBox(height: 12),
            Row(
              children: [
                PivoteShimmerBone(width: 56, height: 22, borderRadius: 7),
                SizedBox(width: 10),
                PivoteShimmerBone(width: 164, height: 12.5, borderRadius: 5),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
