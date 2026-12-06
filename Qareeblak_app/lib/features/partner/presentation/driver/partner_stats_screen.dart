import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';

/// Courier Performance & Historical Earnings Screen (`/partner/stats`),
/// matching `src/app/partner/stats/page.tsx`.
class PartnerStatsScreen extends ConsumerStatefulWidget {
  const PartnerStatsScreen({super.key});

  @override
  ConsumerState<PartnerStatsScreen> createState() => _PartnerStatsScreenState();
}

class _PartnerStatsScreenState extends ConsumerState<PartnerStatsScreen> {
  PartnerPeriodFilter _period = PartnerPeriodFilter.today;
  DateTime? _customDate;
  bool _isLoading = true;
  List<HalanOrderModel> _orders = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  String get _periodQueryKey {
    return switch (_period) {
      PartnerPeriodFilter.today => 'today',
      PartnerPeriodFilter.week => 'week',
      PartnerPeriodFilter.month => 'month',
      PartnerPeriodFilter.custom => 'custom',
    };
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    try {
      final customStr = _period == PartnerPeriodFilter.custom && _customDate != null
          ? DateFormat('yyyy-MM-dd').format(_customDate!)
          : null;
      final list = await ref.read(partnerRepositoryProvider).getCourierHistory(
            period: _periodQueryKey,
            customDate: customStr,
          );
      if (!mounted) return;
      setState(() {
        _orders = list;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() {
        _customDate = picked;
        _period = PartnerPeriodFilter.custom;
      });
      await _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final completed = _orders.where((o) => o.isDelivered).toList();
    final activeCount =
        _orders.where((o) => !o.isDelivered && !o.isCancelled).length;
    final totalDeliveryEarnings =
        completed.fold<double>(0, (sum, o) => sum + o.deliveryFee);
    final totalOrderValue =
        completed.fold<double>(0, (sum, o) => sum + o.grandTotal);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إحصائيات الأداء والأرباح'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loadHistory,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            // Period Selector Strip
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: PartnerPeriodFilter.values.map((p) {
                  final selected = _period == p;
                  final label =
                      p == PartnerPeriodFilter.custom && _customDate != null
                          ? DateFormat('yyyy-MM-dd').format(_customDate!)
                          : p.arabicLabel;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: AppSpacing.xs,
                    ),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: selected,
                      onSelected: (_) {
                        if (p == PartnerPeriodFilter.custom) {
                          _pickCustomDate();
                        } else {
                          setState(() => _period = p);
                          _loadHistory();
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // Highlighted Earnings Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.successDarkText, AppColors.success],
                ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'أرباح رسوم التوصيل',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${totalDeliveryEarnings.toStringAsFixed(0)} ج.م',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'إجمالي التحصيل: ${totalOrderValue.toStringAsFixed(0)} ج.م • مكتمل ${completed.length} من ${_orders.length}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // 3 Mini KPI Tiles
            Row(
              children: [
                Expanded(
                  child: _StatMiniCard(
                    label: 'المكتملة',
                    value: '${completed.length}',
                    color: AppColors.successDarkText,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: _StatMiniCard(
                    label: 'النشطة',
                    value: '$activeCount',
                    color: AppColors.primaryLight,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: _StatMiniCard(
                    label: 'الإجمالي',
                    value: '${_orders.length}',
                    color: AppColors.violet,
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.lg),
            Text(
              'سجل التوصيلات',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_orders.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    children: [
                      Icon(
                        LucideIcons.packageOpen,
                        size: 48,
                        color: qTheme.textMuted,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'لا توجد توصيلات مسجلة لهذه الفترة',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._orders.map(
                (order) => Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: ListTile(
                    onTap: () => context.push(
                      AppRoutes.partnerOrderDetailPath(order.id),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: (order.isDelivered
                              ? AppColors.success
                              : AppColors.primaryLight)
                          .withValues(alpha: 0.14),
                      child: Icon(
                        order.isDelivered
                            ? LucideIcons.circleCheck
                            : LucideIcons.bike,
                        color: order.isDelivered
                            ? AppColors.successDarkText
                            : AppColors.primaryLight,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      '#${order.displayId} • ${order.customerName}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      '${DateFormat('yyyy-MM-dd HH:mm').format(order.createdAt.toLocal())} • ${order.arabicStatusLabel}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${order.deliveryFee.toStringAsFixed(0)} ج.م',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.successDarkText,
                          ),
                        ),
                        Text(
                          'إجمالي ${order.grandTotal.toStringAsFixed(0)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatMiniCard extends StatelessWidget {
  const _StatMiniCard({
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
    final qTheme = context.qTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            Text(
              label,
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
