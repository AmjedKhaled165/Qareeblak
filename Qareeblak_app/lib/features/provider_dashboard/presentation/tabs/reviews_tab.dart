import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/domain/discovery_models.dart';

/// Customer ratings breakdown and reviews feed for `/provider-dashboard`.
class ReviewsTab extends StatelessWidget {
  const ReviewsTab({
    super.key,
    required this.provider,
    required this.onRefresh,
  });

  final ProviderModel? provider;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final reviews = provider?.reviewsList ?? const <ReviewModel>[];
    final avgRating = provider?.rating ?? 0.0;
    final totalCount =
        (provider?.reviewsCount ?? 0) > 0 ? provider!.reviewsCount : reviews.length;

    final countsByStar = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (final r in reviews) {
      countsByStar[r.rating] = (countsByStar[r.rating] ?? 0) + 1;
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Rating Breakdown Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Column(
                    children: [
                      Text(
                        avgRating.toStringAsFixed(1),
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Row(
                        children: List.generate(
                          5,
                          (i) => Icon(
                            LucideIcons.star,
                            size: 16,
                            color: i < avgRating.round()
                                ? AppColors.highlightLight
                                : qTheme.textMuted.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$totalCount تقييم',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      children: [
                        for (var star = 5; star >= 1; star--)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  child: Text(
                                    '$star',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                                const Icon(
                                  LucideIcons.star,
                                  size: 12,
                                  color: AppColors.highlightLight,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: LinearProgressIndicator(
                                    value: reviews.isEmpty
                                        ? 0
                                        : (countsByStar[star] ?? 0) /
                                            reviews.length,
                                    minHeight: 6,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 22,
                                  child: Text(
                                    '${countsByStar[star] ?? 0}',
                                    textAlign: TextAlign.end,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          if (reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    LucideIcons.messageSquareHeart,
                    size: 44,
                    color: qTheme.textMuted,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'لا توجد تقييمات من العملاء حتى الآن',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final r in reviews)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor:
                                theme.colorScheme.primary.withValues(alpha: 0.12),
                            child: Text(
                              r.userName.isNotEmpty ? r.userName[0] : 'ع',
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              r.userName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Row(
                            children: List.generate(
                              5,
                              (i) => Icon(
                                LucideIcons.star,
                                size: 14,
                                color: i < r.rating
                                    ? AppColors.highlightLight
                                    : qTheme.textMuted.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (r.comment.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(r.comment, style: theme.textTheme.bodyMedium),
                      ],
                      if (r.date != null && r.date!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          r.date!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: qTheme.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
