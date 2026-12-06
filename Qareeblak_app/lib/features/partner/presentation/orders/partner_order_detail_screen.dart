import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';
import '../providers/courier_tracking_provider.dart';
import '../widgets/contact_actions_helper.dart';

/// Partner Order Details & Operations Screen (`/partner/orders/:id`), matching
/// `src/app/partner/orders/[id]/page.tsx`.
class _InlineDetailItemRow {
  _InlineDetailItemRow({
    required String name,
    required double price,
    required int quantity,
    String? notes,
    this.providerId,
    this.providerName,
  })  : nameCtrl = TextEditingController(text: name),
        priceCtrl = TextEditingController(text: price.toStringAsFixed(0)),
        qtyCtrl = TextEditingController(text: '$quantity'),
        notesCtrl = TextEditingController(text: notes ?? '');

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController notesCtrl;
  final String? providerId;
  final String? providerName;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }
}

class PartnerOrderDetailScreen extends ConsumerStatefulWidget {
  const PartnerOrderDetailScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<PartnerOrderDetailScreen> createState() =>
      _PartnerOrderDetailScreenState();
}

class _PartnerOrderDetailScreenState
    extends ConsumerState<PartnerOrderDetailScreen> {
  final _feeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  SocketService? _socket;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isEditingItems = false;
  HalanOrderModel? _order;
  List<HalanUserModel> _couriers = const [];
  final List<_InlineDetailItemRow> _inlineItems = [];

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadData();
  }

  void _initSocket() {
    final socket = ref.read(socketServiceProvider);
    _socket = socket;
    socket.on('order-updated', _onSocketUpdate);
    socket.on('order_updated', _onSocketUpdate);
    socket.on('order-status-changed', _onSocketUpdate);
    socket.on('booking-updated', _onSocketUpdate);
  }

  void _onSocketUpdate(dynamic data) {
    if (!mounted) return;
    if (data is Map) {
      final incomingIds = {
        data['orderId']?.toString(),
        data['numericOrderId']?.toString(),
        data['encodedOrderId']?.toString(),
        data['halanOrderId']?.toString(),
        data['id']?.toString(),
      }..removeWhere((e) => e == null || e.isEmpty);

      if (incomingIds.isNotEmpty) {
        final knownIds = <String>{
          widget.orderId,
          if (_order != null) ...[
            _order!.id,
            _order!.displayId.toString(),
            _order!.orderNumber,
          ],
        };
        if (incomingIds.intersection(knownIds).isEmpty) {
          return;
        }
      }
    }
    _loadData(silent: true);
  }

  @override
  void dispose() {
    _socket?.off('order-updated', _onSocketUpdate);
    _socket?.off('order_updated', _onSocketUpdate);
    _socket?.off('order-status-changed', _onSocketUpdate);
    _socket?.off('booking-updated', _onSocketUpdate);
    _feeCtrl.dispose();
    _notesCtrl.dispose();
    for (final row in _inlineItems) {
      row.dispose();
    }
    _inlineItems.clear();
    super.dispose();
  }

  void _disposeInlineRowsDeferred(List<_InlineDetailItemRow> oldRows) {
    if (oldRows.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in oldRows) {
        r.dispose();
      }
    });
  }

  void _beginInlineItemsEdit(HalanOrderModel order) {
    final previous = List<_InlineDetailItemRow>.from(_inlineItems);
    _inlineItems
      ..clear()
      ..addAll(
        order.items.map(
          (i) => _InlineDetailItemRow(
            name: i.name,
            price: i.price,
            quantity: i.quantity,
            notes: i.notes,
            providerId: i.providerId,
            providerName: i.providerName,
          ),
        ),
      );
    setState(() => _isEditingItems = true);
    _disposeInlineRowsDeferred(previous);
  }

  void _cancelInlineItemsEdit() {
    final oldRows = List<_InlineDetailItemRow>.from(_inlineItems);
    _inlineItems.clear();
    setState(() => _isEditingItems = false);
    _disposeInlineRowsDeferred(oldRows);
  }

  Future<void> _saveInlineItems(HalanOrderModel order) async {
    final parsed = _inlineItems
        .where((r) => r.nameCtrl.text.trim().isNotEmpty)
        .map(
          (r) => HalanOrderItemModel(
            name: r.nameCtrl.text.trim(),
            price: double.tryParse(r.priceCtrl.text.trim()) ?? 0,
            quantity: (int.tryParse(r.qtyCtrl.text.trim()) ?? 1).clamp(1, 999),
            providerId: r.providerId,
            providerName: r.providerName,
            notes: r.notesCtrl.text.trim().isEmpty
                ? null
                : r.notesCtrl.text.trim(),
          ).toJson(),
        )
        .toList();
    if (parsed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى الإبقاء على صنف واحد على الأقل')),
      );
      return;
    }
    await _runAction(
      () async {
        await ref.read(partnerRepositoryProvider).updateOrder(
          widget.orderId,
          {'items': parsed},
        );
        if (!mounted) return;
        _cancelInlineItemsEdit();
      },
      'تم حفظ تعديلات الأصناف بنجاح',
    );
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final repo = ref.read(partnerRepositoryProvider);
    final role = ref.read(authSessionProvider).role;
    final canManage =
        role == UserRole.partnerOwner || role == UserRole.partnerSupervisor;

    try {
      final order = await repo.getOrderById(widget.orderId);
      List<HalanUserModel> couriers = _couriers;
      if (canManage && _couriers.isEmpty) {
        try {
          couriers = await repo.getUsers(role: 'courier');
        } catch (_) {}
      }
      if (!mounted) return;
      if (order != null) {
        _feeCtrl.text =
            order.deliveryFee > 0 ? order.deliveryFee.toStringAsFixed(0) : '0';
        _notesCtrl.text = order.notes ?? '';
      }
      setState(() {
        _order = order;
        _couriers = couriers;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _runAction(Future<void> Function() task, String okMsg) async {
    setState(() => _isSaving = true);
    try {
      await task();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg)));
      await _loadData(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر تنفيذ الإجراء', e))),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickManualCourier() async {
    if (_couriers.isEmpty) {
      try {
        _couriers = await ref
            .read(partnerRepositoryProvider)
            .getUsers(role: 'courier');
      } catch (_) {}
      if (!mounted) return;
    }

    final chosen = await showModalBottomSheet<HalanUserModel>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text(
                'اختر المندوب للتعيين اليدوي',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ),
            const Divider(height: 1),
            if (_couriers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('لا يوجد مناديب متاحون'),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _couriers.length,
                  itemBuilder: (_, idx) {
                    final c = _couriers[idx];
                    return ListTile(
                      leading: const Icon(
                        LucideIcons.bike,
                        color: AppColors.primaryLight,
                      ),
                      title: Text(c.name),
                      subtitle: Text(c.courierStatus),
                      onTap: () => Navigator.of(ctx).pop(c),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    await _runAction(
      () => ref
          .read(partnerRepositoryProvider)
          .assignOrderCourier(widget.orderId, courierId: chosen.id),
      'تم تعيين الطلب للمندوب ${chosen.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);
    final canManage = session.role == UserRole.partnerOwner ||
        session.role == UserRole.partnerSupervisor;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _order != null ? 'طلب #${_order!.displayId}' : 'تفاصيل الطلب',
        ),
        actions: [
          if (canManage && _order != null)
            IconButton(
              tooltip: 'تعديل الطلب',
              icon: const Icon(LucideIcons.pencil),
              onPressed: () async {
                final edited = await context.push(
                  AppRoutes.partnerOrderEditPath(widget.orderId),
                );
                if (edited == true && mounted) {
                  _loadData(silent: true);
                }
              },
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
          : _order == null
              ? const Center(child: Text('لم يتم العثور على الطلب'))
              : _buildBody(context, theme, qTheme, _order!, canManage),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    HalanOrderModel order,
    bool canManage,
  ) {
    final tracking = ref.watch(courierTrackingProvider);
    final nextAction = nextCourierOrderAction(order);
    final session = ref.watch(authSessionProvider);
    final isAssignedCourier = session.userId != null &&
        session.userId!.isNotEmpty &&
        order.matchesCourier(session.userId!);
    final canEditItemsInline =
        normalizeHalanSource(order.source) != 'qareeblak' &&
            !order.isDelivered &&
            !order.isCancelled &&
            (canManage || isAssignedCourier);
    final unassignedItems = order.subOrders.isNotEmpty
        ? order.items
            .where((i) => i.providerId == null || i.providerId!.trim().isEmpty)
            .toList()
        : const <HalanOrderItemModel>[];

    const timelineSteps = [
      ('pending', 'الانتظار'),
      ('confirmed', 'التحضير'),
      ('ready_for_pickup', 'التجهيز'),
      ('in_transit', 'التوصيل'),
      ('delivered', 'مكتمل'),
    ];
    final currentStepIndex = switch (order.status) {
      'pending' || 'assigned' => 0,
      'confirmed' => 1,
      'ready_for_pickup' || 'completed' => 2,
      'picked_up' || 'in_transit' || 'delivering' => 3,
      'delivered' || 'تم التوصيل' => 4,
      _ => 0,
    };

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          if (order.isModifiedByCourier || order.editHistory.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (order.isModifiedByCourier)
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.alertTriangle,
                          size: 18,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            'تم تعديل بيانات/أصناف الطلب بواسطة المندوب',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (order.editHistory.isNotEmpty) ...[
                    if (order.isModifiedByCourier)
                      const SizedBox(height: AppSpacing.xs),
                    Text(
                      'سجل التعديلات (${order.editHistory.length})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...order.editHistory.map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '• ${e.description}'
                          '${e.editedBy != null ? ' (${e.editedBy})' : ''}'
                          '${e.timestamp != null ? ' — ${DateFormat('MM/dd HH:mm').format(e.timestamp!.toLocal())}' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          // Header + Timeline Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        '#${order.displayId}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                        ),
                        child: Text(
                          order.arabicStatusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.primaryLight,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        order.arabicSourceLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    DateFormat('yyyy-MM-dd HH:mm')
                        .format(order.createdAt.toLocal()),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: qTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: timelineSteps.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final label = entry.value.$2;
                      final active = idx <= currentStepIndex;
                      return Expanded(
                        child: Column(
                          children: [
                            Container(
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.success
                                    : qTheme.cardBorder,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight:
                                    active ? FontWeight.w800 : FontWeight.w500,
                                color: active
                                    ? AppColors.successDarkText
                                    : qTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Customer & Contact Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'بيانات العميل والتوصيل',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${order.customerName} • ${order.customerPhone}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                        ),
                        onPressed: () =>
                            launchCustomerCall(context, order.customerPhone),
                        icon: const Icon(LucideIcons.phone, size: 15),
                        label: const Text('اتصال'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                        ),
                        onPressed: () => launchCustomerWhatsApp(
                          context,
                          order.customerPhone,
                        ),
                        icon: const Icon(LucideIcons.messageCircle, size: 15),
                        label: const Text('واتساب'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                        ),
                        onPressed: () =>
                            copyPhoneToClipboard(context, order.customerPhone),
                        icon: const Icon(LucideIcons.copy, size: 15),
                        label: const Text('نسخ'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (order.pickupAddress.isNotEmpty)
                    Text('الاستلام: ${order.pickupAddress}'),
                  Text('التوصيل: ${order.deliveryAddress}'),
                  if (order.courierName != null &&
                      order.courierName!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'المندوب المعين: ${order.courierName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Sub-Orders Breakdown (Split / Parent orders)
          if (order.subOrders.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'الطلبات الفرعية حسب المتجر (${order.subOrders.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ...order.subOrders.map(
                      (sub) => Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: qTheme.elevatedSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: qTheme.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    sub.providerName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  sub.arabicStatusLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.primaryLight,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            ...sub.items.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  '• ${item.name} × ${item.quantity} — ${item.lineTotal.toStringAsFixed(0)} ج.م',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'الإجمالي الفرعي: ${sub.price.toStringAsFixed(0)} ج.م',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.successDarkText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (unassignedItems.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'أصناف غير مرتبطة بمتجر (${unassignedItems.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ...unassignedItems.map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('• ${item.name} × ${item.quantity}'),
                            ),
                            Text('${item.lineTotal.toStringAsFixed(0)} ج.م'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.sm),

          // Items & Totals Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الأصناف والإجمالي',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (canEditItemsInline && !_isEditingItems)
                        TextButton.icon(
                          onPressed: () => _beginInlineItemsEdit(order),
                          icon: const Icon(LucideIcons.pencil, size: 15),
                          label: const Text('تعديل الأصناف'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (_isEditingItems) ...[
                    ..._inlineItems.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: qTheme.elevatedSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: qTheme.cardBorder),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: row.nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'اسم الصنف',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    LucideIcons.trash2,
                                    size: 16,
                                    color: AppColors.error,
                                  ),
                                  onPressed: () {
                                    final removed = _inlineItems[idx];
                                    setState(() => _inlineItems.removeAt(idx));
                                    _disposeInlineRowsDeferred([removed]);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: row.qtyCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'الكمية',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: TextField(
                                    controller: row.priceCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'السعر',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            TextField(
                              controller: row.notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'ملاحظات (اختياري)',
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setState(
                              () => _inlineItems.add(
                                _InlineDetailItemRow(
                                  name: '',
                                  price: 0,
                                  quantity: 1,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: const Text('إضافة صنف'),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed:
                                  _isSaving ? null : _cancelInlineItemsEdit,
                              child: const Text('إلغاء'),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(100, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                              ),
                              onPressed: _isSaving
                                  ? null
                                  : () => _saveInlineItems(order),
                              child: const Text('حفظ الأصناف'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ] else if (order.items.isEmpty)
                    Text(
                      'لا توجد أصناف مفصلة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textMuted,
                      ),
                    )
                  else
                    ...order.items.map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('${item.name} × ${item.quantity}'),
                            ),
                            Text('${item.lineTotal.toStringAsFixed(0)} ج.م'),
                          ],
                        ),
                      ),
                    ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('رسوم التوصيل'),
                      Text('${order.deliveryFee.toStringAsFixed(0)} ج.م'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الإجمالي النهائي',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${order.grandTotal.toStringAsFixed(0)} ج.م',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: AppColors.successDarkText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Dispatcher / Owner Operations
          if (canManage)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'عمليات التشغيل والتوجيه',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _runAction(
                                    () => ref
                                        .read(partnerRepositoryProvider)
                                        .autoAssignOrder(widget.orderId),
                                    'تم تشغيل التعيين التلقائي',
                                  ),
                          icon: const Icon(LucideIcons.sparkles, size: 16),
                          label: const Text('تعيين تلقائي'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _runAction(
                                    () => ref
                                        .read(partnerRepositoryProvider)
                                        .publishOrder(widget.orderId),
                                    'تم نشر الطلب للمناديب',
                                  ),
                          icon: const Icon(LucideIcons.megaphone, size: 16),
                          label: const Text('نشر للمناديب'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: _isSaving ? null : _pickManualCourier,
                          icon: const Icon(LucideIcons.userCheck, size: 16),
                          label: const Text('تعيين مندوب يدوياً'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: AppSpacing.sm),

          // Inline Courier Pricing & Status Progression
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'تعديل رسوم التوصيل والملاحظات',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _feeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'رسوم التوصيل (ج.م)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ElevatedButton.icon(
                    onPressed: _isSaving
                        ? null
                        : () {
                            final fee =
                                double.tryParse(_feeCtrl.text.trim()) ?? 0;
                            final isQareeblak =
                                normalizeHalanSource(order.source) ==
                                    'qareeblak';
                            _runAction(
                              () => ref
                                  .read(partnerRepositoryProvider)
                                  .updateCourierPricing(
                                    widget.orderId,
                                    deliveryFee: fee,
                                    notes: _notesCtrl.text.trim(),
                                    items: isQareeblak ? null : order.items,
                                  ),
                              'تم حفظ التسعير والملاحظات',
                            );
                          },
                    icon: const Icon(LucideIcons.save, size: 16),
                    label: const Text('حفظ التعديل'),
                  ),
                  if (nextAction != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    OutlinedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () {
                              if (nextAction.blockedByProviders) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'لا يمكن الاستلام قبل تجهيز جميع المتاجر',
                                    ),
                                  ),
                                );
                                return;
                              }
                              _runAction(
                                () => ref
                                    .read(partnerRepositoryProvider)
                                    .updateOrderStatus(
                                      widget.orderId,
                                      status: nextAction.nextStatus,
                                      latitude:
                                          tracking.effectivePosition?.latitude,
                                      longitude:
                                          tracking.effectivePosition?.longitude,
                                    ),
                                'تم تحديث حالة الطلب: ${nextAction.label}',
                              );
                            },
                      icon: const Icon(LucideIcons.arrowLeftCircle, size: 16),
                      label: Text(nextAction.label),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
