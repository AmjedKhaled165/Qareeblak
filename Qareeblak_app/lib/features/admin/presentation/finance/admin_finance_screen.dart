import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Financial Overview & Providers Performance Screen (`/admin/finance`)
/// matching `src/app/admin/finance/page.tsx`.
class AdminFinanceScreen extends ConsumerStatefulWidget {
  const AdminFinanceScreen({super.key});

  @override
  ConsumerState<AdminFinanceScreen> createState() => _AdminFinanceScreenState();
}

class _AdminFinanceScreenState extends ConsumerState<AdminFinanceScreen> {
  bool _isLoading = true;
  String? _error;
  AdminFinanceSummaryModel _summary = const AdminFinanceSummaryModel();
  List<ProviderPerformanceModel> _providers = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final repo = ref.read(adminRepositoryProvider);
    try {
      final summaryFuture = repo.getFinanceSummary();
      final perfFuture = repo
          .getProvidersPerformance()
          .catchError((_) => const <ProviderPerformanceModel>[]);
      final results = await Future.wait([summaryFuture, perfFuture]);
      if (!mounted) return;
      setState(() {
        _summary = results[0] as AdminFinanceSummaryModel;
        _providers = results[1] as List<ProviderPerformanceModel>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = formatArabicActionError('تعذر تحميل الملخص المالي', e);
        _isLoading = false;
      });
    }
  }

  void _openProviderSheet(ProviderPerformanceModel provider) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: _ProviderFinanceDrillDownSheet(provider: provider),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return AdminShellScaffold(
      title: 'الإدارة المالية والأرباح',
      currentPath: AppRoutes.adminFinance,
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
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.errorDarkText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                  // 4 KPI Cards
                  Row(
                    children: [
                      Expanded(
                        child: _FinanceKpiCard(
                          title: 'إجمالي المبيعات',
                          value: '${_summary.totalRevenue.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.trendingUp,
                          color: AppColors.primaryLight,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _FinanceKpiCard(
                          title: 'عمولة المنصة',
                          value:
                              '${_summary.platformCommission.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.wallet,
                          color: AppColors.successDarkText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: _FinanceKpiCard(
                          title: 'المستحقات المعلقة',
                          value:
                              '${_summary.remainingPayouts.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.clock,
                          color: AppColors.warningDarkText,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _FinanceKpiCard(
                          title: 'إجمالي التحويلات',
                          value:
                              '${_summary.totalPayouts.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.banknote,
                          color: AppColors.violet,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: AppSpacing.md),

                  ElevatedButton.icon(
                    onPressed: () => context.go(AppRoutes.adminFinancePayouts),
                    icon: const Icon(LucideIcons.arrowLeftRight, size: 18),
                    label: const Text('تسوية الحسابات والمدفوعات'),
                  ),

                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'أداء ومستحقات مقدمي الخدمات (${_providers.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),

                  if (_providers.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Center(
                          child: Text(
                            'لا توجد تقارير أداء متاحة حالياً',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: qTheme.textMuted,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    ..._providers.map(
                      (prov) => Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: ListTile(
                          onTap: () => _openProviderSheet(prov),
                          leading: CircleAvatar(
                            backgroundColor:
                                AppColors.primaryLight.withValues(alpha: 0.14),
                            child: const Icon(
                              LucideIcons.store,
                              size: 18,
                              color: AppColors.primaryLight,
                            ),
                          ),
                          title: Text(
                            prov.providerName,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${prov.completedOrders} طلب مكتمل • عمولة ${prov.commissionDue.toStringAsFixed(0)} ج.م',
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${prov.totalRevenue.toStringAsFixed(0)} ج.م',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.successDarkText,
                                ),
                              ),
                              Text(
                                'صافي ${prov.netBalance.toStringAsFixed(0)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
    );
  }
}

class _FinanceKpiCard extends StatelessWidget {
  const _FinanceKpiCard({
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
            Icon(icon, size: 20, color: color),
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

class _ProviderFinanceDrillDownSheet extends ConsumerStatefulWidget {
  const _ProviderFinanceDrillDownSheet({required this.provider});
  final ProviderPerformanceModel provider;

  @override
  ConsumerState<_ProviderFinanceDrillDownSheet> createState() =>
      _ProviderFinanceDrillDownSheetState();
}

class _ProviderFinanceDrillDownSheetState
    extends ConsumerState<_ProviderFinanceDrillDownSheet> {
  bool _loading = true;
  Map<String, dynamic> _report = const {};
  List<AdminOrderModel> _orders = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(adminRepositoryProvider);
    try {
      final reportFuture = repo
          .getProviderFinanceReport(widget.provider.providerId)
          .catchError((_) => const <String, dynamic>{});
      final ordersFuture = repo
          .getProviderPerformanceOrders(widget.provider.providerId)
          .catchError((_) => const <AdminOrderModel>[]);
      final results = await Future.wait([reportFuture, ordersFuture]);
      if (!mounted) return;
      setState(() {
        _report = results[0] as Map<String, dynamic>;
        _orders = results[1] as List<AdminOrderModel>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.provider;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('التقرير المالي: ${p.providerName}'),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.x),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('إجمالي الإيرادات: ${p.totalRevenue.toStringAsFixed(0)} ج.م'),
                        Text('العمولة المستحقة: ${p.commissionDue.toStringAsFixed(0)} ج.م'),
                        Text('المدفوع مسبقاً: ${p.totalPaid.toStringAsFixed(0)} ج.م'),
                        Text(
                          'الصافي المستحق: ${p.netBalance.toStringAsFixed(0)} ج.م',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.successDarkText,
                          ),
                        ),
                        if (_report['total_payouts'] != null)
                          Text('مسحوبات مسجلة: ${_report['total_payouts']} ج.م'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'أحدث الطلبات (${_orders.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (_orders.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.lg),
                    child: Center(child: Text('لا توجد طلبات مسجلة')),
                  )
                else
                  ..._orders.map(
                    (o) => Card(
                      child: ListTile(
                        title: Text('#${o.displayId} • ${o.customerName}'),
                        subtitle: Text(o.arabicStatusLabel),
                        trailing: Text('${o.grandTotal.toStringAsFixed(0)} ج.م'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
