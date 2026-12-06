import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../partner/presentation/widgets/contact_actions_helper.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';

class _EditableAdminItem {
  _EditableAdminItem({
    required String name,
    required double price,
    required int quantity,
  })  : nameCtrl = TextEditingController(text: name),
        priceCtrl = TextEditingController(text: price.toStringAsFixed(0)),
        qtyCtrl = TextEditingController(text: '$quantity');

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
  }
}

/// Super Admin "God-Mode" Order Inspection & Intervention Sheet
/// matching `src/components/admin/OrderDetailsModal.tsx`.
class AdminOrderDetailsSheet extends ConsumerStatefulWidget {
  const AdminOrderDetailsSheet({
    super.key,
    required this.orderId,
    this.initialOrder,
    this.onUpdated,
  });

  final String orderId;
  final AdminOrderModel? initialOrder;
  final VoidCallback? onUpdated;

  static Future<void> show(
    BuildContext context, {
    required String orderId,
    AdminOrderModel? initialOrder,
    VoidCallback? onUpdated,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: AdminOrderDetailsSheet(
          orderId: orderId,
          initialOrder: initialOrder,
          onUpdated: onUpdated,
        ),
      ),
    );
  }

  @override
  ConsumerState<AdminOrderDetailsSheet> createState() =>
      _AdminOrderDetailsSheetState();
}

class _AdminOrderDetailsSheetState
    extends ConsumerState<AdminOrderDetailsSheet> {
  final _priceCtrl = TextEditingController();
  final _deliveryFeeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _providerIdCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  final List<_EditableAdminItem> _items = [];
  List<AvailableCourierModel> _couriers = const [];
  AdminOrderModel? _order;
  int _tab = 0; // 0: التفاصيل, 1: تعديل إجباري, 2: إعادة التعيين, 3: تغيير الحالة
  bool _isLoading = true;
  bool _isSaving = false;
  String? _selectedCourierId;
  String _selectedStatus = 'pending';
  String? _feedbackText;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _order = widget.initialOrder;
    _hydrateControllers(widget.initialOrder);
    _loadFresh();
  }

  void _hydrateControllers(AdminOrderModel? order) {
    if (order == null) return;
    _priceCtrl.text = order.price.toStringAsFixed(0);
    _deliveryFeeCtrl.text = order.deliveryFee.toStringAsFixed(0);
    _notesCtrl.text = order.notes ?? '';
    _providerIdCtrl.text = order.providerId ?? '';
    _selectedCourierId =
        (order.courierId != null && order.courierId!.isNotEmpty)
            ? order.courierId
            : null;
    _selectedStatus = kAdminOrderStatuses.containsKey(order.status)
        ? order.status
        : 'pending';
    for (final i in _items) {
      i.dispose();
    }
    _items.clear();
    for (final item in order.items) {
      _items.add(
        _EditableAdminItem(
          name: item.name,
          price: item.price,
          quantity: item.quantity,
        ),
      );
    }
  }

  Future<void> _loadFresh() async {
    final repo = ref.read(adminRepositoryProvider);
    try {
      AdminOrderModel? fresh;
      try {
        fresh = await repo.getOrderById(widget.orderId);
      } catch (_) {
        fresh = _order;
      }
      List<AvailableCourierModel> couriers = const [];
      try {
        couriers = await repo.getAvailableCouriers();
      } catch (_) {}

      if (!mounted) return;
      if (fresh != null) {
        _hydrateControllers(fresh);
      }
      setState(() {
        _order = fresh;
        _couriers = couriers;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _deliveryFeeCtrl.dispose();
    _notesCtrl.dispose();
    _providerIdCtrl.dispose();
    _reasonCtrl.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _saveForceEdit() async {
    if (_order?.isExtraService == true) {
      setState(() {
        _feedbackText = 'طلبات الخدمات الإضافية مقفولة ولا تقبل التعديل الإجباري';
        _feedbackIsError = true;
      });
      return;
    }
    final price = double.tryParse(_priceCtrl.text.trim());
    final deliveryFee = double.tryParse(_deliveryFeeCtrl.text.trim());
    final editedItems = _items
        .where((i) => i.nameCtrl.text.trim().isNotEmpty)
        .map(
          (i) => AdminOrderItemModel(
            name: i.nameCtrl.text.trim(),
            price: double.tryParse(i.priceCtrl.text.trim()) ?? 0,
            quantity: int.tryParse(i.qtyCtrl.text.trim()) ?? 1,
          ),
        )
        .toList();

    setState(() {
      _isSaving = true;
      _feedbackText = null;
    });
    try {
      await ref.read(adminRepositoryProvider).forceEditOrder(
            widget.orderId,
            price: price,
            deliveryFee: deliveryFee,
            notes: _notesCtrl.text.trim(),
            items: editedItems,
          );
      if (!mounted) return;
      setState(() {
        _feedbackText = 'تم حفظ التعديلات الإجبارية بنجاح';
        _feedbackIsError = false;
      });
      widget.onUpdated?.call();
      await _loadFresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackText = formatArabicActionError('فشل التعديل الإجباري', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveReassign() async {
    setState(() {
      _isSaving = true;
      _feedbackText = null;
    });
    try {
      await ref.read(adminRepositoryProvider).reassignOrder(
            widget.orderId,
            courierId: _selectedCourierId,
            providerId: _providerIdCtrl.text.trim().isNotEmpty
                ? _providerIdCtrl.text.trim()
                : null,
          );
      if (!mounted) return;
      setState(() {
        _feedbackText = 'تمت إعادة التعيين بنجاح';
        _feedbackIsError = false;
      });
      widget.onUpdated?.call();
      await _loadFresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackText = formatArabicActionError('فشل إعادة التعيين', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveForceStatus() async {
    if (_order?.isExtraService == true) {
      setState(() {
        _feedbackText = 'طلبات الخدمات الإضافية مقفولة ولا تقبل تغيير الحالة الإجباري';
        _feedbackIsError = true;
      });
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(() {
        _feedbackText = 'يرجى إدخال سبب تغيير الحالة الإجباري';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _feedbackText = null;
    });
    try {
      await ref.read(adminRepositoryProvider).forceOrderStatus(
            widget.orderId,
            status: _selectedStatus,
            reason: reason,
          );
      if (!mounted) return;
      setState(() {
        _feedbackText = 'تم فرض الحالة الجديدة بنجاح';
        _feedbackIsError = false;
      });
      widget.onUpdated?.call();
      await _loadFresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackText = formatArabicActionError('فشل تغيير الحالة', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الطلب'),
        content: Text(
          'هل أنت متأكد من حذف الطلب #${_order?.displayId ?? widget.orderId}؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: AppColors.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSaving = true;
      _feedbackText = null;
    });
    try {
      final result =
          await ref.read(adminRepositoryProvider).deleteOrder(widget.orderId);
      if (!mounted) return;
      if (result.success) {
        widget.onUpdated?.call();
        Navigator.of(context).pop();
      } else {
        setState(() {
          _feedbackText = result.message;
          _feedbackIsError = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackText = formatArabicActionError('تعذر حذف الطلب', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final order = _order;
    final isExtraLocked = order?.isExtraService == true;
    final effectiveTab =
        (isExtraLocked && (_tab == 1 || _tab == 3)) ? 0 : _tab;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Flexible(
              child: Text(
                order != null
                    ? 'إدارة الطلب #${order.displayId}'
                    : 'إدارة الطلب #${widget.orderId}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isExtraLocked) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '🔒 خدمات إضافية - قريبلك',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.warningDarkText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'إغلاق',
            icon: const Icon(LucideIcons.x),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _isLoading && order == null
          ? const Center(child: CircularProgressIndicator())
          : order == null
              ? const Center(child: Text('تعذر تحميل تفاصيل الطلب'))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs,
                        AppSpacing.md,
                        AppSpacing.xs,
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _GodModeTabChip(
                              label: 'التفاصيل',
                              selected: effectiveTab == 0,
                              onTap: () => setState(() => _tab = 0),
                            ),
                            if (!isExtraLocked)
                              _GodModeTabChip(
                                label: 'تعديل إجباري',
                                selected: effectiveTab == 1,
                                onTap: () => setState(() => _tab = 1),
                              ),
                            _GodModeTabChip(
                              label: 'إعادة التعيين',
                              selected: effectiveTab == 2,
                              onTap: () => setState(() => _tab = 2),
                            ),
                            if (!isExtraLocked)
                              _GodModeTabChip(
                                label: 'تغيير الحالة',
                                selected: effectiveTab == 3,
                                onTap: () => setState(() => _tab = 3),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_feedbackText != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 4,
                        ),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: (_feedbackIsError
                                  ? AppColors.error
                                  : AppColors.success)
                              .withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Text(
                          _feedbackText!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: _feedbackIsError
                                ? AppColors.errorDarkText
                                : AppColors.successDarkText,
                          ),
                        ),
                      ),
                    Expanded(
                      child: switch (effectiveTab) {
                        0 => _buildDetailsTab(theme, qTheme, order),
                        1 => _buildForceEditTab(theme, qTheme),
                        2 => _buildReassignTab(theme, order),
                        _ => _buildForceStatusTab(theme, order),
                      },
                    ),
                  ],
                ),
    );
  }

  Widget _buildDetailsTab(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    AdminOrderModel order,
  ) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      order.arabicStatusLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      DateFormat('yyyy-MM-dd HH:mm')
                          .format(order.createdAt.toLocal()),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: qTheme.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('العميل: ${order.customerName}'),
                if (order.customerPhone.isNotEmpty) ...[
                  Text('الهاتف: ${order.customerPhone}'),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () =>
                            launchCustomerCall(context, order.customerPhone),
                        icon: const Icon(LucideIcons.phone, size: 14),
                        label: const Text('اتصال'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () => launchCustomerWhatsApp(
                          context,
                          order.customerPhone,
                        ),
                        icon: const Icon(LucideIcons.messageCircle, size: 14),
                        label: const Text('واتساب'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () =>
                            copyPhoneToClipboard(context, order.customerPhone),
                        icon: const Icon(LucideIcons.copy, size: 14),
                        label: const Text('نسخ'),
                      ),
                    ],
                  ),
                ],
                const Divider(),
                if (order.providerName.isNotEmpty)
                  Text('مقدم الخدمة: ${order.providerName}'),
                if (order.courierName != null && order.courierName!.isNotEmpty)
                  Text('المندوب: ${order.courierName}'),
                if (order.resolvedDeliveryAddress != null)
                  Text('عنوان التوصيل: ${order.resolvedDeliveryAddress}'),
                if (order.notes != null && order.notes!.isNotEmpty)
                  Text('ملاحظات: ${order.notes}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'الأصناف والملخص المالي',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (order.items.isEmpty)
                  const Text('لا توجد أصناف مفصلة')
                else
                  ...order.items.map(
                    (i) => Row(
                      children: [
                        Expanded(child: Text('${i.name} × ${i.quantity}')),
                        Text('${i.lineTotal.toStringAsFixed(0)} ج.م'),
                      ],
                    ),
                  ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('قيمة الطلب'),
                    Text('${order.itemsTotal.toStringAsFixed(0)} ج.م'),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('رسوم التوصيل'),
                    Text('${order.deliveryFee.toStringAsFixed(0)} ج.م'),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الإجمالي الكلي',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '${order.grandTotal.toStringAsFixed(0)} ج.م',
                      style: theme.textTheme.titleSmall?.copyWith(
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
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
          ),
          onPressed: _isSaving ? null : _deleteOrder,
          icon: const Icon(LucideIcons.trash2, size: 16),
          label: const Text('حذف الطلب'),
        ),
      ],
    );
  }

  Widget _buildForceEditTab(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
  ) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        TextField(
          controller: _priceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'قيمة الطلب الإجمالية (ج.م)'),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _deliveryFeeCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'رسوم التوصيل (ج.م)'),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _notesCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'ملاحظات إدارية'),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              'الأصناف (${_items.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () {
                setState(
                  () => _items.add(
                    _EditableAdminItem(name: '', price: 0, quantity: 1),
                  ),
                );
              },
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('إضافة صنف'),
            ),
          ],
        ),
        ..._items.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: qTheme.elevatedSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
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
                          labelText: 'الصنف',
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
                        final removed = _items[idx];
                        setState(() {
                          _items.removeAt(idx);
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          removed.dispose();
                        });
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
              ],
            ),
          );
        }),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _saveForceEdit,
          icon: const Icon(LucideIcons.save, size: 16),
          label: const Text('حفظ التعديل الإجباري'),
        ),
      ],
    );
  }

  Widget _buildReassignTab(ThemeData theme, AdminOrderModel order) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        DropdownButtonFormField<String?>(
          initialValue:
              _couriers.any((c) => c.id == _selectedCourierId)
                  ? _selectedCourierId
                  : null,
          decoration: const InputDecoration(
            labelText: 'تعيين مندوب متاح',
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('بدون تغيير المندوب'),
            ),
            ..._couriers.map(
              (c) => DropdownMenuItem<String?>(
                value: c.id,
                child: Text('${c.name} (${c.activeOrders} طلبات)'),
              ),
            ),
          ],
          onChanged: (v) => setState(() => _selectedCourierId = v),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _providerIdCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'معرّف مقدم الخدمة (اختياري)',
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _saveReassign,
          icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
          label: const Text('تنفيذ إعادة التعيين'),
        ),
      ],
    );
  }

  Widget _buildForceStatusTab(ThemeData theme, AdminOrderModel order) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _selectedStatus,
          decoration: const InputDecoration(labelText: 'الحالة الإجبارية الجديدة'),
          items: kAdminOrderStatuses.entries
              .map(
                (e) => DropdownMenuItem<String>(
                  value: e.key,
                  child: Text(e.value),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _selectedStatus = v);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'سبب التغيير الإجباري *',
            hintText: 'اكتب سبب تجاوز الحالة الإداري...',
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: _isSaving ? null : _saveForceStatus,
          icon: const Icon(LucideIcons.shieldAlert, size: 16),
          label: const Text('فرض الحالة الآن'),
        ),
      ],
    );
  }
}

class _GodModeTabChip extends StatelessWidget {
  const _GodModeTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}
