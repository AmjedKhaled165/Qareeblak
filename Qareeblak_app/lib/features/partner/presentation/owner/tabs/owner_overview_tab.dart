import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/app_smart_image.dart';
import '../../partner_owner_provider.dart';

/// Overview KPIs & Supervisor breakdown cards for `/partner/owner` matching
/// `src/app/partner/owner/tabs/OwnerOverviewTab.tsx`.
class OwnerOverviewTab extends StatelessWidget {
  const OwnerOverviewTab({
    super.key,
    required this.state,
    required this.onRefresh,
    required this.onNavigateTab,
  });

  final PartnerOwnerState state;
  final Future<void> Function() onRefresh;
  final void Function(int tabIndex) onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final analytics = state.analytics;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // 2x2 Summary KPIs
          Row(
            children: [
              Expanded(
                child: _OwnerKpiCard(
                  title: 'إجمالي المبيعات',
                  value: '${analytics.totalSales.toStringAsFixed(0)} ج.م',
                  icon: LucideIcons.trendingUp,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _OwnerKpiCard(
                  title: 'رسوم التوصيل',
                  value: '${analytics.totalDeliveryFees.toStringAsFixed(0)} ج.م',
                  icon: LucideIcons.dollarSign,
                  color: AppColors.successDarkText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _OwnerKpiCard(
                  title: 'إيرادات قريبلك',
                  value:
                      '${analytics.qareeblakDeliveryRevenue.toStringAsFixed(0)} ج.م',
                  icon: LucideIcons.bike,
                  color: AppColors.violetDeep,
                  onTap: () => onNavigateTab(1),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _OwnerKpiCard(
                  title: 'المكتملة / الكل',
                  value:
                      '${analytics.deliveredOrders} / ${analytics.totalOrders}',
                  icon: LucideIcons.circleCheck,
                  color: AppColors.secondary,
                  onTap: () => onNavigateTab(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Quick jump pills
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              ActionChip(
                avatar: const Icon(LucideIcons.package, size: 15),
                label: const Text('كل الطلبات'),
                onPressed: () => onNavigateTab(1),
              ),
              ActionChip(
                avatar: const Icon(LucideIcons.users, size: 15),
                label: const Text('إدارة الفريق'),
                onPressed: () => onNavigateTab(2),
              ),
              ActionChip(
                avatar: const Icon(LucideIcons.shoppingBag, size: 15),
                label: const Text('المنتجات'),
                onPressed: () => onNavigateTab(3),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          Row(
            children: [
              Container(
                width: 4,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'أداء المشرفين (المناطق)',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          if (analytics.supervisors.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'لا يوجد مشرفين مسجلين حالياً',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (final s in analytics.supervisors)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  onTap: () => context.push(
                    '/partner/manager-details/${Uri.encodeComponent(s.supervisor.id)}',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: AppSmartImage(
                                imageUrl: s.supervisor.avatar,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.supervisor.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    '${s.assignedCouriersCount} مندوب متاح',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: qTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(LucideIcons.chevronLeft, size: 18),
                          ],
                        ),
                        const Divider(height: AppSpacing.md),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _MiniMetric(
                              label: 'الطلبات',
                              value: '${s.totalOrders}',
                            ),
                            _MiniMetric(
                              label: 'رسوم التوصيل',
                              value: '${s.deliveryFees.toStringAsFixed(0)} ج.م',
                            ),
                            _MiniMetric(
                              label: 'المبيعات',
                              value: '${s.sales.toStringAsFixed(0)} ج.م',
                            ),
                          ],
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
}

class _OwnerKpiCard extends StatelessWidget {
  const _OwnerKpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: qTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: qTheme.textMuted,
          ),
        ),
      ],
    );
  }
}
