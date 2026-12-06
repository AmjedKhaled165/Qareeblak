import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

import '../constants/app_spacing.dart';
import '../theme/app_theme.dart';

/// Base shimmer box matching `src/components/ui/skeleton.tsx`.
class AppShimmerBox extends StatelessWidget {
  const AppShimmerBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = AppSpacing.radiusSm,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final qTheme = context.qTheme;
    return Shimmer.fromColors(
      baseColor: qTheme.shimmerBase,
      highlightColor: qTheme.shimmerHighlight,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: qTheme.shimmerBase,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

/// Provider / Order card skeleton matching `src/components/features/skeleton-card.tsx`.
class AppCardSkeleton extends StatelessWidget {
  const AppCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            AppShimmerBox(height: 130, borderRadius: AppSpacing.radiusMd),
            SizedBox(height: AppSpacing.sm),
            AppShimmerBox(width: 160, height: 18),
            SizedBox(height: AppSpacing.xs),
            AppShimmerBox(width: 220, height: 14),
            SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppShimmerBox(width: 80, height: 24, borderRadius: 20),
                AppShimmerBox(width: 60, height: 24, borderRadius: 20),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Vertical list of shimmer cards for loading states.
class AppListSkeleton extends StatelessWidget {
  const AppListSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, _) => const AppCardSkeleton(),
    );
  }
}
