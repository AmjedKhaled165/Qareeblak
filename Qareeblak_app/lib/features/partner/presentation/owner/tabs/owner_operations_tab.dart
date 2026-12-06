import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/router/app_routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../partner_owner_provider.dart';

/// Live Operations hub inside Owner Dashboard providing fleet status counts
/// and direct shortcuts to Orders CRUD, Create Order, Fleet Map, and Settings.
class OwnerOperationsTab extends StatelessWidget {
  const OwnerOperationsTab({super.key, required this.state});

  final PartnerOwnerState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final pendingCount = state.orders
        .where((o) => o.status == 'pending' || o.status == 'ready_for_pickup')
        .length;
    final activeDeliveryCount = state.orders
        .where(
          (o) =>
              o.status == 'assigned' ||
              o.status == 'picked_up' ||
              o.status == 'in_transit',
        )
        .length;
    final onlineDrivers =
        state.couriers.where((c) => c.isAvailable).length;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text(
          'حالة التشغيل اللحظية',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _OpsStatCard(
                label: 'بانتظار التوجيه',
                value: '$pendingCount',
                color: AppColors.warningDarkText,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _OpsStatCard(
                label: 'جاري التوصيل',
                value: '$activeDeliveryCount',
                color: AppColors.primaryLight,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _OpsStatCard(
                label: 'مناديب متاحين',
                value: '$onlineDrivers',
                color: AppColors.successDarkText,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        Text(
          'روابط العمليات السريعة',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _ShortcutTile(
          title: 'إدارة وتوزيع طلبات التوصيل',
          subtitle: 'عرض كل الطلبات، الفلترة، التعيين الفردي والجماعي',
          icon: LucideIcons.package,
          color: AppColors.primaryLight,
          onTap: () => context.push(AppRoutes.partnerOrders),
        ),
        _ShortcutTile(
          title: 'إنشاء طلب توصيل جديد',
          subtitle: 'دعم التوصيل الفردي والمتعدد مع تعيين المندوب',
          icon: LucideIcons.plus,
          color: AppColors.secondary,
          onTap: () => context.push(AppRoutes.partnerOrdersCreate),
        ),
        _ShortcutTile(
          title: 'خريطة المناديب المباشرة',
          subtitle: 'متابعة حركة جميع المناديب داخل أسيوط الجديدة',
          icon: LucideIcons.mapPin,
          color: AppColors.successDarkText,
          onTap: () => context.push(AppRoutes.partnerMap),
        ),
        _ShortcutTile(
          title: 'إعدادات الحساب والنظام',
          subtitle: 'تعديل البيانات، أرقام الدفع، وكلمة المرور',
          icon: LucideIcons.settings,
          color: qTheme.textSecondary,
          onTap: () => context.push(AppRoutes.partnerSettings),
        ),
      ],
    );
  }
}

class _OpsStatCard extends StatelessWidget {
  const _OpsStatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(LucideIcons.chevronLeft, size: 18),
      ),
    );
  }
}
