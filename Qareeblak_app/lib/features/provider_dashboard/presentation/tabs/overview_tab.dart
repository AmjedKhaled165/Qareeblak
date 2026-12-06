import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/provider_dashboard_models.dart';
import '../provider_dashboard_provider.dart';
import '../widgets/order_detail_modal.dart';

/// Overview KPIs & quick-action shortcuts tab for `/provider-dashboard`.
class OverviewTab extends StatelessWidget {
  const OverviewTab({
    super.key,
    required this.state,
    required this.onRefresh,
    required this.onOpenOrdersPending,
    required this.onCreateOrder,
    required this.onAddService,
    this.onOpenAllOrders,
    this.onSelectBooking,
  });

  final ProviderDashboardState state;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenOrdersPending;
  final VoidCallback onCreateOrder;
  final VoidCallback onAddService;
  final VoidCallback? onOpenAllOrders;
  final void Function(ProviderBookingModel booking)? onSelectBooking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final stats = state.stats;
    final isOnline = state.provider?.isOnline ?? true;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Live availability status summary banner
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: (isOnline ? AppColors.success : AppColors.warning)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(
                color: (isOnline ? AppColors.success : AppColors.warning)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isOnline ? LucideIcons.circleCheck : LucideIcons.eyeOff,
                  color: isOnline
                      ? AppColors.successDarkText
                      : AppColors.warningDarkText,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isOnline
                            ? 'حسابك متاح لاستقبال الطلبات'
                            : 'حسابك مخفي مؤقتاً عن العملاء',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${stats.activeServicesCount} خدمة فعالة • ${stats.unreadChatsCount} محادثة غير مقروءة',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2x2 KPI Cards Grid
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: 'إجمالي الطلبات',
                  value: '${stats.totalOrders}',
                  icon: LucideIcons.shoppingBag,
                  accent: AppColors.primaryLight,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _KpiCard(
                  label: 'قيد الانتظار',
                  value: '${stats.pendingOrders}',
                  icon: LucideIcons.clock,
                  accent: AppColors.warningDarkText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: 'الإيرادات التقديرية',
                  value:
                      '${stats.estimatedRevenue == stats.estimatedRevenue.roundToDouble() ? stats.estimatedRevenue.toInt() : stats.estimatedRevenue.toStringAsFixed(0)} ج.م',
                  icon: LucideIcons.trendingUp,
                  accent: AppColors.successDarkText,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _KpiCard(
                  label: 'التقييم العام',
                  value:
                      '${stats.averageRating.toStringAsFixed(1)} (${stats.reviewsCount})',
                  icon: LucideIcons.star,
                  accent: AppColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          Text(
            'إجراءات سريعة',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                ),
                onPressed: onAddService,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('إضافة خدمة'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                ),
                onPressed: onCreateOrder,
                icon: const Icon(LucideIcons.packagePlus, size: 18),
                label: const Text('إنشاء طلب توصيل'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                ),
                onPressed: onOpenOrdersPending,
                icon: const Icon(LucideIcons.bellRing, size: 18),
                label: Text('الطلبات الجديدة (${stats.pendingOrders})'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          Row(
            children: [
              Expanded(
                child: Text(
                  'أحدث الطلبات',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpenAllOrders ?? onOpenOrdersPending,
                child: const Text('عرض الكل'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _RecentOrdersCard(
            bookings: state.bookings.take(5).toList(),
            state: state,
            onTapBooking: onSelectBooking,
          ),
        ],
      ),
    );
  }
}

class _RecentOrdersCard extends StatelessWidget {
  const _RecentOrdersCard({
    required this.bookings,
    required this.state,
    this.onTapBooking,
  });

  final List<ProviderBookingModel> bookings;
  final ProviderDashboardState state;
  final void Function(ProviderBookingModel booking)? onTapBooking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (bookings.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: qTheme.cardBorder),
        ),
        child: Center(
          child: Text(
            'لا توجد طلبات بعد',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: qTheme.textMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Column(
        children: [
          for (var i = 0; i < bookings.length; i++) ...[
            if (i > 0) Divider(height: 1, color: qTheme.cardBorder),
            Builder(
              builder: (ctx) {
                final b = bookings[i];
                final effStatus = state.effectiveStatusFor(b);
                final (label, color) = providerStatusVisual(effStatus);
                final price = b.effectivePrice;
                final priceText = price == price.roundToDouble()
                    ? '${price.toInt()} ج.م'
                    : '${price.toStringAsFixed(0)} ج.م';

                return InkWell(
                  onTap: onTapBooking == null ? null : () => onTapBooking!(b),
                  borderRadius: BorderRadius.vertical(
                    top: i == 0
                        ? const Radius.circular(AppSpacing.radiusLg)
                        : Radius.zero,
                    bottom: i == bookings.length - 1
                        ? const Radius.circular(AppSpacing.radiusLg)
                        : Radius.zero,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${b.serviceName} • $priceText',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusPill,
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: accent.withValues(alpha: 0.14),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: qTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
