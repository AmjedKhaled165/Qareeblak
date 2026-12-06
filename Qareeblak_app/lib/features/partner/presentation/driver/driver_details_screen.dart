import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_excel_exporter.dart';
import '../../domain/partner_models.dart';
import '../widgets/contact_actions_helper.dart';
import '../../../../core/widgets/app_toast.dart';

/// Supervisor / Owner Drill-Down Screen for a Specific Courier (`/partner/driver-details/:id`),
/// matching `src/app/partner/driver-details/[id]/page.tsx`.
class DriverDetailsScreen extends ConsumerStatefulWidget {
  const DriverDetailsScreen({
    super.key,
    required this.driverId,
  });

  final String driverId;

  @override
  ConsumerState<DriverDetailsScreen> createState() =>
      _DriverDetailsScreenState();
}

class _DriverDetailsScreenState extends ConsumerState<DriverDetailsScreen> {
  PartnerPeriodFilter _period = PartnerPeriodFilter.today;
  DateTime? _customDate;
  bool _isLoading = true;
  bool _isExporting = false;
  HalanUserModel? _driver;
  List<HalanOrderModel> _orders = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final repo = ref.read(partnerRepositoryProvider);
    try {
      HalanUserModel? found;
      try {
        found = await repo.getUserById(widget.driverId);
      } catch (_) {}

      if (found == null) {
        final couriers = await repo.getUsers(role: 'courier');
        found = couriers.where((u) => u.id == widget.driverId).firstOrNull;
      }

      final driverOrders = await repo.getOrders(courierId: widget.driverId);
      if (!mounted) return;
      setState(() {
        _driver = found;
        _orders = driverOrders;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcel() async {
    final driver = _driver;
    if (driver == null || _isExporting) return;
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
      final label = _period == PartnerPeriodFilter.custom && _customDate != null
          ? DateFormat('yyyy-MM-dd').format(_customDate!)
          : _period.arabicLabel;
      final bytes = buildDriverReportWorkbookBytes(
        driver: driver,
        orders: filtered,
        periodLabel: label,
      );
      await ref.read(partnerExcelSaverProvider).saveAndShare(
            bytes: bytes,
            fileName:
                'driver_${driver.name.replaceAll(' ', '_')}_${DateFormat('yyyyMMdd').format(DateTime.now())}.xlsx',
            subject: 'تقرير المندوب - ${driver.name}',
          );
      if (mounted) AppToast.success('تم تصدير تقرير المندوب بنجاح');
    } catch (e) {
      if (mounted) {
        AppToast.error(formatArabicError(e));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final filtered = _orders
        .where(
          (o) => isDateInPartnerPeriod(
            o.createdAt,
            _period,
            customDate: _customDate,
          ),
        )
        .toList();
    final delivered = filtered.where((o) => o.isDelivered).toList();
    final totalSales =
        delivered.fold<double>(0, (sum, o) => sum + o.grandTotal);
    final totalDeliveryFees =
        delivered.fold<double>(0, (sum, o) => sum + o.deliveryFee);

    return Scaffold(
      appBar: AppBar(
        title: Text(_driver?.name ?? 'تفاصيل المندوب'),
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
            onPressed: _driver == null || _isExporting ? null : _exportExcel,
          ),
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  // Profile Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 26,
                                backgroundColor:
                                    AppColors.primaryLight.withValues(alpha: 0.14),
                                child: const Icon(
                                  LucideIcons.bike,
                                  color: AppColors.primaryLight,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _driver?.name ?? 'مندوب #${widget.driverId}',
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    if ((_driver?.username ?? '').isNotEmpty)
                                      Text(
                                        '@${_driver!.username}',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: qTheme.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: (_driver?.isAvailable ?? false)
                                      ? AppColors.success.withValues(alpha: 0.14)
                                      : qTheme.elevatedSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  _driver?.courierStatus ?? 'غير معروف',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: (_driver?.isAvailable ?? false)
                                        ? AppColors.successDarkText
                                        : qTheme.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                ),
                                onPressed: () {
                                  final encodedName = Uri.encodeComponent(
                                    _driver?.name ?? 'المندوب',
                                  );
                                  context.push(
                                    '${AppRoutes.partnerTrackingPath(widget.driverId)}?name=$encodedName',
                                  );
                                },
                                icon: const Icon(LucideIcons.navigation, size: 16),
                                label: const Text('التتبع المباشر'),
                              ),
                              if ((_driver?.phone ?? '').isNotEmpty) ...[
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                  ),
                                  onPressed: () => launchCustomerCall(
                                    context,
                                    _driver!.phone!,
                                  ),
                                  icon: const Icon(LucideIcons.phone, size: 16),
                                  label: const Text('اتصال'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                  ),
                                  onPressed: () => launchCustomerWhatsApp(
                                    context,
                                    _driver!.phone!,
                                  ),
                                  icon: const Icon(
                                    LucideIcons.messageCircle,
                                    size: 16,
                                  ),
                                  label: const Text('واتساب'),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: AppSpacing.md),

                  // Period Filter Row
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: PartnerPeriodFilter.values.map((p) {
                        final selected = _period == p;
                        final label = p == PartnerPeriodFilter.custom &&
                                _customDate != null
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
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: AppSpacing.md),

                  // KPI Summary Row
                  Row(
                    children: [
                      Expanded(
                        child: _KpiTile(
                          title: 'إجمالي الطلبات',
                          value: '${filtered.length}',
                          icon: LucideIcons.package,
                          color: AppColors.primaryLight,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _KpiTile(
                          title: 'المكتملة',
                          value: '${delivered.length}',
                          icon: LucideIcons.circleCheck,
                          color: AppColors.successDarkText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: _KpiTile(
                          title: 'رسوم التوصيل',
                          value: '${totalDeliveryFees.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.wallet,
                          color: AppColors.violet,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _KpiTile(
                          title: 'إجمالي المبيعات',
                          value: '${totalSales.toStringAsFixed(0)} ج.م',
                          icon: LucideIcons.banknote,
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'سجل الطلبات (${filtered.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),

                  if (filtered.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Center(
                          child: Text(
                            'لا توجد طلبات خلال هذه الفترة',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: qTheme.textMuted,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    ...filtered.map(
                      (order) => Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: ListTile(
                          onTap: () => context.push(
                            AppRoutes.partnerOrderDetailPath(order.id),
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
                                '${order.grandTotal.toStringAsFixed(0)} ج.م',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.successDarkText,
                                ),
                              ),
                              Text(
                                '+ ${order.deliveryFee.toStringAsFixed(0)} توصيل',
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

class _KpiTile extends StatelessWidget {
  const _KpiTile({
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
