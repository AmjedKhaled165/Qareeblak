import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/partner_models.dart';
import '../../partner_owner_provider.dart';
import '../../widgets/contact_actions_helper.dart';

/// Filterable list of all Halan delivery orders with supervisor/source metadata
/// editor modal (`PATCH /halan/orders/:id/meta`) & courier assignment.
class OwnerOrdersTab extends ConsumerStatefulWidget {
  const OwnerOrdersTab({super.key});

  @override
  ConsumerState<OwnerOrdersTab> createState() => _OwnerOrdersTabState();
}

class _OwnerOrdersTabState extends ConsumerState<OwnerOrdersTab> {
  final _searchCtrl = TextEditingController();
  String _sourceFilter = 'all';
  String _statusFilter = 'all';
  String _courierFilter = 'all';
  String _supervisorFilter = 'all';
  bool _selectionMode = false;
  final Set<String> _selectedOrderIds = <String>{};
  String _bulkCourierId = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSelection(String orderId) {
    setState(() {
      if (_selectedOrderIds.contains(orderId)) {
        _selectedOrderIds.remove(orderId);
      } else {
        _selectedOrderIds.add(orderId);
      }
      if (_selectedOrderIds.isEmpty) {
        _selectionMode = false;
      }
    });
  }

  Future<void> _executeBulkAssign(PartnerOwnerNotifier notifier) async {
    if (_selectedOrderIds.isEmpty || _bulkCourierId.isEmpty) return;
    final count = await notifier.bulkAssignCourier(
      _selectedOrderIds.toList(growable: false),
      _bulkCourierId,
    );
    if (!mounted) return;
    if (count > 0) {
      setState(() {
        _selectedOrderIds.clear();
        _selectionMode = false;
      });
    }
  }

  Future<void> _openMetaSheet(
    HalanOrderModel order,
    PartnerOwnerState state,
  ) async {
    String selectedSource =
        const {'qareeblak', 'manual', 'whatsapp', 'maintenance'}
                .contains(order.source)
            ? order.source
            : 'manual';
    String selectedSupervisor = order.supervisorId ?? '';
    String selectedCourier = order.courierId ?? '';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottom = MediaQuery.of(ctx).viewInsets.bottom;
            final isQareeblakSource = order.source == 'qareeblak';

            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg + bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'طلب #${order.displayId} • ${order.customerName}',
                            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          icon: const Icon(LucideIcons.x),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${order.deliveryAddress} • ${order.customerPhone}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    if (order.customerPhone.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () =>
                                launchCustomerCall(ctx, order.customerPhone),
                            icon: const Icon(LucideIcons.phone, size: 14),
                            label: const Text('اتصال'),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () => launchCustomerWhatsApp(
                              ctx,
                              order.customerPhone,
                            ),
                            icon: const Icon(
                              LucideIcons.messageCircle,
                              size: 14,
                            ),
                            label: const Text('واتساب'),
                          ),
                        ],
                      ),
                    ],
                    if (order.items.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'الأصناف (${order.items.length})',
                        style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      ...order.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '• ${item.name} × ${item.quantity}',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ),
                              Text(
                                '${item.lineTotal.toStringAsFixed(0)} ج.م',
                                style: Theme.of(ctx).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'التوصيل: ${order.deliveryFee.toStringAsFixed(0)} ج.م • الإجمالي: ${order.grandTotal.toStringAsFixed(0)} ج.م',
                      style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.successDarkText,
                          ),
                    ),
                    if (order.editHistory.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.08),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'سجل التعديلات (${order.editHistory.length})',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.warning,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            ...order.editHistory.map(
                              (entry) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• ${entry.description}'
                                  '${entry.editedBy != null ? ' (${entry.editedBy})' : ''}'
                                  '${entry.timestamp != null ? ' — ${DateFormat('MM/dd HH:mm').format(entry.timestamp!.toLocal())}' : ''}',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),

                    DropdownButtonFormField<String>(
                      initialValue: selectedSource,
                      decoration: const InputDecoration(
                        labelText: 'مصدر الطلب',
                        prefixIcon: Icon(LucideIcons.globe, size: 18),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'qareeblak',
                          child: Text('قريبلك'),
                        ),
                        DropdownMenuItem(value: 'manual', child: Text('يدوي')),
                        DropdownMenuItem(
                          value: 'whatsapp',
                          child: Text('واتساب'),
                        ),
                        DropdownMenuItem(
                          value: 'maintenance',
                          child: Text('صيانة'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(() => selectedSource = v);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    DropdownButtonFormField<String>(
                      initialValue: state.supervisors.any(
                        (m) => m.id == selectedSupervisor,
                      )
                          ? selectedSupervisor
                          : '',
                      decoration: InputDecoration(
                        labelText: isQareeblakSource
                            ? 'المشرف (مقفل لطلبات قريبلك)'
                            : 'المشرف المسؤول',
                        prefixIcon: const Icon(LucideIcons.userCheck, size: 18),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('غير معين'),
                        ),
                        for (final m in state.supervisors)
                          DropdownMenuItem(value: m.id, child: Text(m.name)),
                      ],
                      onChanged: isQareeblakSource
                          ? null
                          : (v) {
                              setSheetState(
                                () => selectedSupervisor = v ?? '',
                              );
                            },
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    DropdownButtonFormField<String>(
                      initialValue:
                          state.couriers.any((c) => c.id == selectedCourier)
                              ? selectedCourier
                              : '',
                      decoration: const InputDecoration(
                        labelText: 'المندوب المعين',
                        prefixIcon: Icon(LucideIcons.truck, size: 18),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('غير معين'),
                        ),
                        for (final c in state.couriers)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text('${c.name} (${c.courierStatus})'),
                          ),
                      ],
                      onChanged: (v) {
                        setSheetState(() => selectedCourier = v ?? '');
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      icon: const Icon(LucideIcons.save, size: 18),
                      label: const Text('حفظ التعديلات'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true && mounted) {
      final notifier = ref.read(partnerOwnerProvider.notifier);
      await notifier.updateOrderMeta(
        order.id,
        source: selectedSource,
        supervisorId: order.source == 'qareeblak' ? null : selectedSupervisor,
      );
      if (selectedCourier.isNotEmpty && selectedCourier != order.courierId) {
        await notifier.assignOrderCourier(order.id, selectedCourier);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(partnerOwnerProvider);
    final notifier = ref.read(partnerOwnerProvider.notifier);

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = state.filteredOrdersForPeriod.where((o) {
      if (_sourceFilter != 'all' && o.source != _sourceFilter) return false;
      if (_statusFilter != 'all') {
        if (_statusFilter == 'cancelled') {
          if (!o.isCancelled) return false;
        } else if (_statusFilter == 'delivered') {
          if (!o.isDelivered) return false;
        } else if (_statusFilter == 'in_transit') {
          if (o.status != 'in_transit' && o.status != 'delivering') {
            return false;
          }
        } else if (o.status != _statusFilter) {
          return false;
        }
      }
      if (_courierFilter == 'unassigned') {
        if (o.courierId != null && o.courierId!.trim().isNotEmpty) return false;
      } else if (_courierFilter != 'all' && !o.matchesCourier(_courierFilter)) {
        return false;
      }
      if (_supervisorFilter == 'unassigned') {
        if (o.supervisorId != null && o.supervisorId!.trim().isNotEmpty) {
          return false;
        }
      } else if (_supervisorFilter != 'all' &&
          (o.supervisorId ?? '').trim() != _supervisorFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return o.customerName.toLowerCase().contains(query) ||
          o.customerPhone.contains(query) ||
          o.displayId.toLowerCase().contains(query) ||
          o.deliveryAddress.toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        Container(
          color: theme.cardColor,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'ابحث باسم العميل، الهاتف، أو رقم الطلب...',
                        prefixIcon: Icon(LucideIcons.search, size: 18),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.outlined(
                    tooltip: _selectionMode ? 'إلغاء التحديد' : 'تعيين جماعي',
                    onPressed: () {
                      setState(() {
                        _selectionMode = !_selectionMode;
                        if (!_selectionMode) _selectedOrderIds.clear();
                      });
                    },
                    icon: Icon(
                      _selectionMode
                          ? LucideIcons.x
                          : LucideIcons.checkSquare,
                      size: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final item in const [
                      ('all', 'الكل'),
                      ('qareeblak', 'قريبلك'),
                      ('manual', 'يدوي'),
                      ('whatsapp', 'واتساب'),
                      ('maintenance', 'صيانة'),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(item.$2),
                          selected: _sourceFilter == item.$1,
                          onSelected: (_) =>
                              setState(() => _sourceFilter = item.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final st in const [
                      ('all', 'كل الحالات'),
                      ('pending', 'قيد الانتظار'),
                      ('assigned', 'تم التعيين'),
                      ('picked_up', 'تم الاستلام'),
                      ('in_transit', 'في الطريق'),
                      ('delivered', 'مكتمل'),
                      ('cancelled', 'ملغي'),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: FilterChip(
                          label: Text(st.$2),
                          selected: _statusFilter == st.$1,
                          onSelected: (_) =>
                              setState(() => _statusFilter = st.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _supervisorFilter == 'all' ||
                              _supervisorFilter == 'unassigned' ||
                              state.supervisors
                                  .any((m) => m.id == _supervisorFilter)
                          ? _supervisorFilter
                          : 'all',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'المشرف',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text('كل المشرفين'),
                        ),
                        const DropdownMenuItem(
                          value: 'unassigned',
                          child: Text('بدون مشرف'),
                        ),
                        for (final m in state.supervisors)
                          DropdownMenuItem(value: m.id, child: Text(m.name)),
                      ],
                      onChanged: (v) =>
                          setState(() => _supervisorFilter = v ?? 'all'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _courierFilter == 'all' ||
                              _courierFilter == 'unassigned' ||
                              state.couriers.any((c) => c.id == _courierFilter)
                          ? _courierFilter
                          : 'all',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'المندوب',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text('كل المناديب'),
                        ),
                        const DropdownMenuItem(
                          value: 'unassigned',
                          child: Text('بدون مندوب'),
                        ),
                        for (final c in state.couriers)
                          DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (v) =>
                          setState(() => _courierFilter = v ?? 'all'),
                    ),
                  ),
                ],
              ),
              if (_selectionMode && _selectedOrderIds.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: state.couriers.any(
                            (c) => c.id == _bulkCourierId,
                          )
                              ? _bulkCourierId
                              : '',
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText:
                                'تعيين (${_selectedOrderIds.length}) طلب للمندوب',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('اختر مندوباً...'),
                            ),
                            for (final c in state.couriers)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text('${c.name} (${c.courierStatus})'),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _bulkCourierId = v ?? ''),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed:
                            state.isMutating || _bulkCourierId.isEmpty
                                ? null
                                : () => _executeBulkAssign(notifier),
                        child: const Text('تعيين جماعي'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: qTheme.cardBorder),

        Expanded(
          child: RefreshIndicator(
            onRefresh: () => notifier.refreshAll(),
            child: filtered.isEmpty
                ? ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 64),
                        child: Column(
                          children: [
                            Icon(
                              LucideIcons.packageSearch,
                              size: 44,
                              color: qTheme.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'لا توجد طلبات مطابقة في هذه الفترة',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: qTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final o = filtered[index];
                      final isSelected = _selectedOrderIds.contains(o.id);
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                          onLongPress: () {
                            setState(() {
                              _selectionMode = true;
                              _selectedOrderIds.add(o.id);
                            });
                          },
                          onTap: _selectionMode
                              ? () => _toggleSelection(o.id)
                              : () => _openMetaSheet(o, state),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (_selectionMode) ...[
                                      Checkbox(
                                        value: isSelected,
                                        onChanged: (_) =>
                                            _toggleSelection(o.id),
                                      ),
                                    ],
                                    Expanded(
                                      child: Text(
                                        '#${o.displayId} • ${o.customerName}',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    if (o.isEdited) ...[
                                      const _BadgePill(
                                        text: 'معدل',
                                        color: AppColors.warning,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    _BadgePill(
                                      text: o.arabicSourceLabel,
                                      color: AppColors.primaryLight,
                                    ),
                                    const SizedBox(width: 4),
                                    _BadgePill(
                                      text: o.arabicStatusLabel,
                                      color: o.isDelivered
                                          ? AppColors.successDarkText
                                          : AppColors.secondary,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  o.deliveryAddress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: qTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Text(
                                      'المشرف: ${o.supervisorName ?? 'غير معين'}',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Text(
                                      'المندوب: ${o.courierName ?? 'غير معين'}',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${o.grandTotal.toStringAsFixed(0)} ج.م',
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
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
                    },
                  ),
          ),
        ),
        if (state.ordersTotalPages > 1 || state.ordersPage > 1)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(top: BorderSide(color: qTheme.cardBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(84, 38),
                  ),
                  onPressed: state.ordersPage > 1 && !state.isLoading
                      ? () => notifier.fetchOrdersPage(
                            page: state.ordersPage - 1,
                            status:
                                _statusFilter == 'all' ? null : _statusFilter,
                            source:
                                _sourceFilter == 'all' ? null : _sourceFilter,
                            courierId: _courierFilter == 'all' ||
                                    _courierFilter == 'unassigned'
                                ? null
                                : _courierFilter,
                            supervisorId: _supervisorFilter == 'all' ||
                                    _supervisorFilter == 'unassigned'
                                ? null
                                : _supervisorFilter,
                          )
                      : null,
                  child: const Text('السابق'),
                ),
                Text(
                  'صفحة ${state.ordersPage} من ${state.ordersTotalPages}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(84, 38),
                  ),
                  onPressed: state.ordersPage < state.ordersTotalPages &&
                          !state.isLoading
                      ? () => notifier.fetchOrdersPage(
                            page: state.ordersPage + 1,
                            status:
                                _statusFilter == 'all' ? null : _statusFilter,
                            source:
                                _sourceFilter == 'all' ? null : _sourceFilter,
                            courierId: _courierFilter == 'all' ||
                                    _courierFilter == 'unassigned'
                                ? null
                                : _courierFilter,
                            supervisorId: _supervisorFilter == 'all' ||
                                    _supervisorFilter == 'unassigned'
                                ? null
                                : _supervisorFilter,
                          )
                      : null,
                  child: const Text('التالي'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
