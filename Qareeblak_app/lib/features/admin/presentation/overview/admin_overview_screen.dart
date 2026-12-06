import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Platform Overview Screen (`/admin`) matching `src/app/admin/page.tsx`.
class AdminOverviewScreen extends ConsumerStatefulWidget {
  const AdminOverviewScreen({super.key});

  @override
  ConsumerState<AdminOverviewScreen> createState() =>
      _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends ConsumerState<AdminOverviewScreen> {
  bool _isLoading = true;
  AdminStatsModel _stats = const AdminStatsModel();
  List<ProviderJoinRequestModel> _requests = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getStats(),
        repo.getJoinRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as AdminStatsModel;
        _requests = results[1] as List<ProviderJoinRequestModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final pendingRequests = _requests.where((r) => r.isPending).toList();

    return AdminShellScaffold(
      title: 'لوحة المسؤول — النظرة العامة',
      currentPath: AppRoutes.admin,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadData,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  if (pendingRequests.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.bellRing,
                            color: AppColors.warningDarkText,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'يوجد ${pendingRequests.length} طلب انضمام معلق لمقدمي خدمات جدد',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.warningDarkText,
                              ),
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              backgroundColor: AppColors.warningDarkText,
                            ),
                            onPressed: () =>
                                context.go(AppRoutes.adminRequests),
                            child: const Text('مراجعة'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Horizontal / Scrollable KPI Carousel + 2-Col Grid
                  Row(
                    children: [
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'إجمالي المستخدمين',
                          value: '${_stats.totalUsers}',
                          icon: LucideIcons.users,
                          color: AppColors.primaryLight,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'مقدمي الخدمات',
                          value: '${_stats.totalProviders}',
                          icon: LucideIcons.store,
                          color: AppColors.violet,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'إجمالي الطلبات',
                          value: '${_stats.totalBookings}',
                          icon: LucideIcons.shoppingBag,
                          color: AppColors.secondary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'إجمالي الإيرادات',
                          value: '${_stats.totalRevenue.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.banknote,
                          color: AppColors.successDarkText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'طلبات معلقة',
                          value: '${_stats.pendingOrdersCount}',
                          icon: LucideIcons.clock,
                          color: AppColors.warningDarkText,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _AdminKpiCard(
                          title: 'الشكاوى المعلقة',
                          value: '${_stats.pendingComplaints}',
                          icon: LucideIcons.messageSquareWarning,
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: AppSpacing.lg),

                  Text(
                    'الاختصارات السريعة',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _QuickActionChip(
                        label: 'المراقبة الحية',
                        icon: LucideIcons.activity,
                        color: AppColors.successDarkText,
                        onTap: () => context.go(AppRoutes.adminLive),
                      ),
                      _QuickActionChip(
                        label: 'مركز الطلبات',
                        icon: LucideIcons.package,
                        color: AppColors.primaryLight,
                        onTap: () => context.go(AppRoutes.adminOrders),
                      ),
                      _QuickActionChip(
                        label: 'إدارة المستخدمين',
                        icon: LucideIcons.users,
                        color: AppColors.violet,
                        onTap: () => context.go(AppRoutes.adminUsers),
                      ),
                      _QuickActionChip(
                        label: 'طلبات الانضمام',
                        icon: LucideIcons.fileCheck,
                        color: AppColors.secondary,
                        onTap: () => context.go(AppRoutes.adminRequests),
                      ),
                    ],
                  ),

                  if (_stats.bookingStats.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'توزيع حالات الطلبات',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: _stats.bookingStats.entries.map((e) {
                                final label =
                                    kAdminOrderStatuses[e.key] ?? e.key;
                                return Chip(
                                  label: Text('$label: ${e.value}'),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  if (_stats.topProviders.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'أفضل مقدمي الخدمات (آخر 30 يوم)',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            ..._stats.topProviders.map(
                              (prov) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  backgroundColor:
                                      AppColors.violet.withValues(alpha: 0.14),
                                  child: const Icon(
                                    LucideIcons.store,
                                    size: 16,
                                    color: AppColors.violet,
                                  ),
                                ),
                                title: Text(
                                  prov.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text('${prov.totalOrders} طلبات'),
                                trailing: Text(
                                  '${prov.totalRevenue.toStringAsFixed(0)} ج.م',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: qTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
    );
  }
}

class _AdminKpiCard extends StatelessWidget {
  const _AdminKpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: qTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      onPressed: onTap,
    );
  }
}
