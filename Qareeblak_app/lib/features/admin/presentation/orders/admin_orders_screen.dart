import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';
import 'admin_order_details_sheet.dart';

enum _AdminOrderSort {
  newest('الأحدث أولاً'),
  oldest('الأقدم أولاً'),
  highestPrice('الأعلى سعراً'),
  lowestPrice('الأقل سعراً');

  const _AdminOrderSort(this.label);
  final String label;
}

/// Super Admin Orders Operations Center (`/admin/orders`, `/delivery`, `/maintenance`)
/// matching `src/components/admin/OrdersManager.tsx`.
class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({
    super.key,
    required this.currentPath,
    this.pageTitle = 'مركز العمليات وإدارة الطلبات',
    this.initialType = '',
    this.initialSearch = '',
    this.hideTypeFilter = false,
    this.enableAutoRefresh = true,
    this.refreshInterval = const Duration(seconds: 30),
  });

  final String currentPath;
  final String pageTitle;
  final String initialType;
  final String initialSearch;
  final bool hideTypeFilter;
  final bool enableAutoRefresh;
  final Duration refreshInterval;

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _autoRefreshTimer;

  late String _typeFilter;
  String _statusFilter = '';
  DateTimeRange? _dateRange;
  _AdminOrderSort _sortBy = _AdminOrderSort.newest;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  String? _nextLastId;
  List<AdminOrderModel> _orders = const [];

  @override
  void initState() {
    super.initState();
    _typeFilter = widget.initialType;
    _searchCtrl.text = widget.initialSearch;
    _loadFirstPage();
    if (widget.enableAutoRefresh) {
      _autoRefreshTimer = Timer.periodic(widget.refreshInterval, (_) {
        if (mounted) _loadFirstPage(silent: true);
      });
    }
  }

  @override
  void didUpdateWidget(covariant AdminOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialType != widget.initialType ||
        oldWidget.initialSearch != widget.initialSearch) {
      _typeFilter = widget.initialType;
      _searchCtrl.text = widget.initialSearch;
      _loadFirstPage();
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  String? get _dateFromStr => _dateRange != null
      ? DateFormat('yyyy-MM-dd').format(_dateRange!.start)
      : null;

  String? get _dateToStr => _dateRange != null
      ? DateFormat('yyyy-MM-dd').format(_dateRange!.end)
      : null;

  Future<void> _loadFirstPage({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    try {
      final page = await ref.read(adminRepositoryProvider).getOrders(
            type: _typeFilter.isEmpty ? null : _typeFilter,
            status: _statusFilter.isEmpty ? null : _statusFilter,
            search: _searchCtrl.text.trim(),
            dateFrom: _dateFromStr,
            dateTo: _dateToStr,
          );
      if (!mounted) return;
      setState(() {
        _orders = page.orders;
        _nextLastId = page.nextLastId;
        _hasMore = page.hasMore;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  List<AdminOrderModel> get _sortedOrders {
    final list = List<AdminOrderModel>.from(_orders);
    switch (_sortBy) {
      case _AdminOrderSort.newest:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _AdminOrderSort.oldest:
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case _AdminOrderSort.highestPrice:
        list.sort((a, b) => b.grandTotal.compareTo(a.grandTotal));
      case _AdminOrderSort.lowestPrice:
        list.sort((a, b) => a.grandTotal.compareTo(b.grandTotal));
    }
    return list;
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _nextLastId == null) return;
    setState(() => _isLoadingMore = true);
    try {
      final page = await ref.read(adminRepositoryProvider).getOrders(
            lastId: _nextLastId,
            type: _typeFilter.isEmpty ? null : _typeFilter,
            status: _statusFilter.isEmpty ? null : _statusFilter,
            search: _searchCtrl.text.trim(),
            dateFrom: _dateFromStr,
            dateTo: _dateToStr,
          );
      if (!mounted) return;
      setState(() {
        _orders = [..._orders, ...page.orders];
        _nextLastId = page.nextLastId;
        _hasMore = page.hasMore;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 7)),
      initialDateRange: _dateRange,
    );
    if (picked != null && mounted) {
      setState(() => _dateRange = picked);
      _loadFirstPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final displayedOrders = _sortedOrders;

    final pendingCount = _orders
        .where(
          (o) =>
              o.status == 'pending' || o.status == 'pending_appointment',
        )
        .length;
    final activeCount = _orders
        .where(
          (o) => const {
            'confirmed',
            'accepted',
            'preparing',
            'ready',
            'ready_for_pickup',
            'assigned',
          }.contains(o.status),
        )
        .length;
    final transitCount = _orders
        .where(
          (o) => const {'picked_up', 'in_transit', 'delivering'}
              .contains(o.status),
        )
        .length;
    final completedCount = _orders
        .where((o) => o.status == 'delivered' || o.status == 'completed')
        .length;

    return AdminShellScaffold(
      title: widget.pageTitle,
      currentPath: widget.currentPath,
      actions: [
        DropdownButtonHideUnderline(
          child: DropdownButton<_AdminOrderSort>(
            value: _sortBy,
            icon: const Icon(LucideIcons.arrowUpDown, size: 16),
            onChanged: (next) {
              if (next != null) setState(() => _sortBy = next);
            },
            items: _AdminOrderSort.values
                .map(
                  (s) => DropdownMenuItem(
                    value: s,
                    child: Text(
                      s.label,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadFirstPage,
        ),
      ],
      body: Column(
        children: [
          // 5 Quick-Stats KPI Strip
          SizedBox(
            height: 68,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                0,
              ),
              children: [
                _OrderQuickStatChip(
                  label: 'الإجمالي',
                  count: _orders.length,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(width: AppSpacing.xs),
                _OrderQuickStatChip(
                  label: 'قيد الانتظار',
                  count: pendingCount,
                  color: AppColors.warningDarkText,
                ),
                const SizedBox(width: AppSpacing.xs),
                _OrderQuickStatChip(
                  label: 'قيد التحضير',
                  count: activeCount,
                  color: AppColors.infoDarkText,
                ),
                const SizedBox(width: AppSpacing.xs),
                _OrderQuickStatChip(
                  label: 'قيد التوصيل',
                  count: transitCount,
                  color: AppColors.violet,
                ),
                const SizedBox(width: AppSpacing.xs),
                _OrderQuickStatChip(
                  label: 'مكتمل',
                  count: completedCount,
                  color: AppColors.successDarkText,
                ),
              ],
            ),
          ),

          // Search & Date Filter
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onSubmitted: (_) => _loadFirstPage(),
                    decoration: InputDecoration(
                      hintText: 'بحث برقم الطلب، العميل، أو المتجر...',
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                _loadFirstPage();
                              },
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _pickDateRange,
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(
                    _dateRange == null ? 'التاريخ' : '$_dateFromStr',
                  ),
                ),
                if (_dateRange != null)
                  IconButton(
                    tooltip: 'مسح التاريخ',
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () {
                      setState(() => _dateRange = null);
                      _loadFirstPage();
                    },
                  ),
              ],
            ),
          ),

          // Type Filter Strip
          if (!widget.hideTypeFilter)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                itemCount: kAdminOrderTypes.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
                itemBuilder: (_, idx) {
                  final entry = kAdminOrderTypes.entries.elementAt(idx);
                  return ChoiceChip(
                    label: Text(entry.value),
                    selected: _typeFilter == entry.key,
                    onSelected: (_) {
                      setState(() => _typeFilter = entry.key);
                      _loadFirstPage();
                    },
                  );
                },
              ),
            ),

          // Status Filter Strip
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                  child: ChoiceChip(
                    label: const Text('كل الحالات'),
                    selected: _statusFilter.isEmpty,
                    onSelected: (_) {
                      setState(() => _statusFilter = '');
                      _loadFirstPage();
                    },
                  ),
                ),
                ...kAdminOrderStatuses.entries.map(
                  (e) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _statusFilter == e.key,
                      onSelected: (_) {
                        setState(() => _statusFilter = e.key);
                        _loadFirstPage();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),

          // Orders List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _orders.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد طلبات مطابقة',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: qTheme.textMuted,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadFirstPage,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: displayedOrders.length + (_hasMore ? 1 : 0),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (context, idx) {
                            if (idx >= displayedOrders.length) {
                              return Center(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 42),
                                  ),
                                  onPressed:
                                      _isLoadingMore ? null : _loadMore,
                                  child: Text(
                                    _isLoadingMore
                                        ? 'جاري التحميل...'
                                        : 'عرض المزيد',
                                  ),
                                ),
                              );
                            }

                            final order = displayedOrders[idx];
                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusLg,
                                ),
                                onTap: () => AdminOrderDetailsSheet.show(
                                  context,
                                  orderId: order.id,
                                  initialOrder: order,
                                  onUpdated: _loadFirstPage,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            '#${order.displayId}',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.xs),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryLight
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AppSpacing.radiusPill,
                                              ),
                                            ),
                                            child: Text(
                                              order.arabicStatusLabel,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: AppColors.primaryLight,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '${order.grandTotal.toStringAsFixed(0)} ج.م',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                              color: AppColors.successDarkText,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${order.customerName} • ${order.customerPhone}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (order.providerName.isNotEmpty)
                                        Text(
                                          'المتجر: ${order.providerName}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: qTheme.textSecondary,
                                          ),
                                        ),
                                      Row(
                                        children: [
                                          Text(
                                            order.arabicTypeLabel,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: qTheme.textMuted,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            DateFormat('yyyy-MM-dd HH:mm')
                                                .format(
                                              order.createdAt.toLocal(),
                                            ),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: qTheme.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _OrderQuickStatChip extends StatelessWidget {
  const _OrderQuickStatChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 100),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: qTheme.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
