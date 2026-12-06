import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_excel_exporter.dart';
import '../../domain/partner_models.dart';
import '../widgets/contact_actions_helper.dart';

/// Drill-down statistics & orders view for a specific supervisor
/// (`/partner/manager-details/:id`) matching
/// `src/app/partner/manager-details/[id]/page.tsx`.
class ManagerDetailsScreen extends ConsumerStatefulWidget {
  const ManagerDetailsScreen({super.key, required this.managerId});

  final String managerId;

  @override
  ConsumerState<ManagerDetailsScreen> createState() =>
      _ManagerDetailsScreenState();
}

class _ManagerDetailsScreenState extends ConsumerState<ManagerDetailsScreen> {
  PartnerPeriodFilter _period = PartnerPeriodFilter.month;
  DateTime? _customDate;
  HalanUserModel? _manager;
  List<HalanUserModel> _assignedCouriers = const [];
  List<HalanOrderModel> _orders = const [];
  bool _isLoading = true;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getUserById(widget.managerId),
        repo.getUsers(role: 'courier', supervisorId: widget.managerId),
        repo.getOrders(supervisorId: widget.managerId),
      ]);
      if (!mounted) return;
      final fetchedOrders = (results[2] as List<HalanOrderModel>).where((o) {
        return o.supervisorId == null || o.supervisorId == widget.managerId;
      }).toList();

      setState(() {
        _manager = results[0] as HalanUserModel?;
        _assignedCouriers = results[1] as List<HalanUserModel>;
        _orders = fetchedOrders;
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
    }
  }

  Future<void> _exportExcel() async {
    final manager = _manager;
    if (manager == null || _isExporting) return;
    setState(() => _isExporting = true);
    try {
      final filtered = _orders
          .where(
            (o) => isDateInPartnerPeriod(
              o.createdAt,
              _period,
              customDate: _customDate,
            ),
          )
          .toList();
      final periodLabel =
          _period == PartnerPeriodFilter.custom && _customDate != null
              ? DateFormat('yyyy-MM-dd').format(_customDate!)
              : _period.arabicLabel;
      final bytes = buildManagerReportWorkbookBytes(
        manager: manager,
        supervisedCouriers: _assignedCouriers,
        orders: filtered,
        periodLabel: periodLabel,
      );
      await ref.read(partnerExcelSaverProvider).saveAndShare(
            bytes: bytes,
            fileName:
                'manager_${manager.name.replaceAll(' ', '_')}_${DateFormat('yyyyMMdd').format(DateTime.now())}.xlsx',
            subject: 'تقرير المشرف - ${manager.name}',
          );
      if (mounted) AppToast.success('تم تصدير تقرير المشرف بنجاح');
    } catch (e) {
      if (mounted) {
        AppToast.error(formatArabicError(e));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openOrderSheet(HalanOrderModel order) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'تفاصيل الطلب #${order.displayId}',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(LucideIcons.x),
                  ),
                ],
              ),
              const Divider(),
              Text('العميل: ${order.customerName}'),
              Text('الهاتف: ${order.customerPhone}'),
              Text('العنوان: ${order.deliveryAddress}'),
              const SizedBox(height: AppSpacing.sm),
              for (final item in order.items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item.name} ×${item.quantity}'),
                  trailing: Text('${item.lineTotal.toStringAsFixed(0)} ج.م'),
                ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w900)),
                  Text(
                    '${order.grandTotal.toStringAsFixed(0)} ج.م',
                    style: const TextStyle(
                      color: AppColors.successDarkText,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final filteredOrders = _orders
        .where(
          (o) => isDateInPartnerPeriod(
            o.createdAt,
            _period,
            customDate: _customDate,
          ),
        )
        .toList();
    final delivered = filteredOrders.where((o) => o.isDelivered).toList();
    final totalFees =
        delivered.fold<double>(0, (sum, o) => sum + o.deliveryFee);
    final totalSales =
        delivered.fold<double>(0, (sum, o) => sum + o.grandTotal);

    return Scaffold(
      appBar: AppBar(
        title: Text(_manager?.name ?? 'تفاصيل المشرف'),
        actions: [
          IconButton(
            tooltip: 'تصدير إكسل',
            icon: _isExporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.fileSpreadsheet),
            onPressed: _manager == null || _isExporting ? null : _exportExcel,
          ),
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _load,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  if (_manager != null &&
                      _manager!.phone != null &&
                      _manager!.phone!.trim().isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _manager!.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    _manager!.phone!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: qTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'اتصال بالمشرف',
                              onPressed: () =>
                                  launchCustomerCall(context, _manager!.phone!),
                              icon: const Icon(
                                LucideIcons.phone,
                                size: 18,
                                color: AppColors.successDarkText,
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton.filledTonal(
                              tooltip: 'واتساب المشرف',
                              onPressed: () => launchCustomerWhatsApp(
                                context,
                                _manager!.phone!,
                              ),
                              icon: const Icon(
                                LucideIcons.messageCircle,
                                size: 18,
                                color: AppColors.primaryLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  // Period selector chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final p in const [
                          PartnerPeriodFilter.today,
                          PartnerPeriodFilter.week,
                          PartnerPeriodFilter.month,
                          PartnerPeriodFilter.custom,
                        ])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              label: Text(
                                p == PartnerPeriodFilter.custom &&
                                        _customDate != null
                                    ? DateFormat('MM/dd').format(_customDate!)
                                    : p.arabicLabel,
                              ),
                              selected: _period == p,
                              onSelected: (_) {
                                if (p == PartnerPeriodFilter.custom) {
                                  _pickCustomDate();
                                } else {
                                  setState(() => _period = p);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  Row(
                    children: [
                      Expanded(
                        child: _DetailStat(
                          label: 'إجمالي المبيعات',
                          value: '${totalSales.toStringAsFixed(0)} ج.م',
                          color: AppColors.primaryLight,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _DetailStat(
                          label: 'رسوم التوصيل',
                          value: '${totalFees.toStringAsFixed(0)} ج.م',
                          color: AppColors.successDarkText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: _DetailStat(
                          label: 'إجمالي الطلبات',
                          value: '${filteredOrders.length}',
                          color: AppColors.secondary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _DetailStat(
                          label: 'تم توصيلها',
                          value: '${delivered.length}',
                          color: AppColors.violetDeep,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Text(
                    'المناديب التابعون (${_assignedCouriers.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _assignedCouriers
                        .map(
                          (c) => Chip(
                            avatar: const Icon(LucideIcons.bike, size: 14),
                            label: Text(c.name),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Text(
                    'سجل الطلبات (${filteredOrders.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (filteredOrders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'لا توجد طلبات في هذه الفترة',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    )
                  else
                    for (final o in filteredOrders)
                      Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: ListTile(
                          onTap: () => _openOrderSheet(o),
                          title: Text('#${o.displayId} • ${o.customerName}'),
                          subtitle: Text(
                            '${o.arabicStatusLabel} • +${o.deliveryFee.toStringAsFixed(0)} توصيل',
                          ),
                          trailing: Text(
                            '${o.grandTotal.toStringAsFixed(0)} ج.م',
                            style: const TextStyle(
                              color: AppColors.successDarkText,
                              fontWeight: FontWeight.w900,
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

class _DetailStat extends StatelessWidget {
  const _DetailStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w900,
                  ),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
