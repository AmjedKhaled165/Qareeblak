import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';
import 'widgets/provider_search_dropdown.dart';

class _EditableOrderItem {
  _EditableOrderItem({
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
  String? providerId;
  String? providerName;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }
}

/// Edit Partner Order Screen (`/partner/orders/edit/:id`) matching
/// `src/app/partner/orders/edit/[id]/page.tsx`.
class EditPartnerOrderScreen extends ConsumerStatefulWidget {
  const EditPartnerOrderScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<EditPartnerOrderScreen> createState() =>
      _EditPartnerOrderScreenState();
}

class _EditPartnerOrderScreenState
    extends ConsumerState<EditPartnerOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _pickupCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  HalanOrderModel? _original;
  List<HalanUserModel> _couriers = const [];
  final List<_EditableOrderItem> _items = [];

  String _source = 'manual';
  String? _courierId;

  @override
  void initState() {
    super.initState();
    _loadOrder();
  }

  Future<void> _loadOrder() async {
    setState(() => _isLoading = true);
    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getOrderById(widget.orderId),
        repo.getUsers(role: 'courier'),
      ]);
      if (!mounted) return;
      final order = results[0] as HalanOrderModel?;
      final couriers = results[1] as List<HalanUserModel>;

      if (order != null) {
        _original = order;
        _nameCtrl.text = order.customerName;
        _phoneCtrl.text = order.customerPhone;
        _pickupCtrl.text = order.pickupAddress;
        _deliveryCtrl.text = order.deliveryAddress;
        _feeCtrl.text = order.deliveryFee.toStringAsFixed(0);
        _notesCtrl.text = order.notes ?? '';
        _source = const {'qareeblak', 'manual', 'whatsapp', 'maintenance'}
                .contains(order.source)
            ? order.source
            : 'manual';
        _courierId =
            (order.courierId != null && order.courierId!.isNotEmpty)
                ? order.courierId
                : null;
        for (final item in order.items) {
          _items.add(
            _EditableOrderItem(
              name: item.name,
              price: item.price,
              quantity: item.quantity,
              notes: item.notes,
              providerId: item.providerId,
              providerName: item.providerName,
            ),
          );
        }
      }
      setState(() {
        _couriers = couriers;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _pickupCtrl.dispose();
    _deliveryCtrl.dispose();
    _feeCtrl.dispose();
    _notesCtrl.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _original == null) {
      return;
    }

    final parsedItems = _items
        .where((i) => i.nameCtrl.text.trim().isNotEmpty)
        .map(
          (i) => HalanOrderItemModel(
            name: i.nameCtrl.text.trim(),
            price: double.tryParse(i.priceCtrl.text.trim()) ?? 0,
            quantity: int.tryParse(i.qtyCtrl.text.trim()) ?? 1,
            providerId: i.providerId,
            providerName: i.providerName,
            notes: i.notesCtrl.text.trim().isEmpty
                ? null
                : i.notesCtrl.text.trim(),
          ),
        )
        .toList();
    final fee = double.tryParse(_feeCtrl.text.trim()) ?? 0;

    setState(() => _isSaving = true);
    final repo = ref.read(partnerRepositoryProvider);
    try {
      // Match web logic: for Qareeblak-sourced orders, update courier/pricing via PATCH
      if (normalizeHalanSource(_original!.source) == 'qareeblak') {
        if (_courierId != null &&
            _courierId!.isNotEmpty &&
            _courierId != _original!.courierId) {
          await repo.assignOrderCourier(
            widget.orderId,
            courierId: _courierId!,
          );
        }
        await repo.updateCourierPricing(
          widget.orderId,
          deliveryFee: fee,
          notes: _notesCtrl.text.trim(),
        );
      } else {
        await repo.updateOrder(widget.orderId, {
          'customerName': _nameCtrl.text.trim(),
          'customerPhone': _phoneCtrl.text.trim(),
          'pickupAddress': _pickupCtrl.text.trim(),
          'deliveryAddress': _deliveryCtrl.text.trim(),
          'deliveryFee': fee,
          'source': _source,
          'courierId': _courierId,
          'notes': _notesCtrl.text.trim(),
          'items': parsedItems.map((i) => i.toJson()).toList(),
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث بيانات الطلب بنجاح')),
      );
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل حفظ التعديلات', e))),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _original != null
              ? 'تعديل الطلب #${_original!.displayId}'
              : 'تعديل الطلب',
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _original == null
              ? const Center(child: Text('تعذر تحميل بيانات الطلب'))
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                controller: _nameCtrl,
                                enabled: normalizeHalanSource(_original!.source) !=
                                    'qareeblak',
                                decoration: const InputDecoration(
                                  labelText: 'اسم العميل *',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'الاسم مطلوب'
                                        : null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                controller: _phoneCtrl,
                                enabled: normalizeHalanSource(_original!.source) !=
                                    'qareeblak',
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(
                                  labelText: 'رقم الهاتف *',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'الهاتف مطلوب'
                                        : null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                controller: _pickupCtrl,
                                enabled: normalizeHalanSource(_original!.source) !=
                                    'qareeblak',
                                decoration: const InputDecoration(
                                  labelText: 'عنوان الاستلام',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                controller: _deliveryCtrl,
                                enabled: normalizeHalanSource(_original!.source) !=
                                    'qareeblak',
                                decoration: const InputDecoration(
                                  labelText: 'عنوان التوصيل *',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'عنوان التوصيل مطلوب'
                                        : null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _feeCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'رسوم التوصيل (ج.م)',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _source,
                                      decoration: const InputDecoration(
                                        labelText: 'مصدر الطلب',
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'manual',
                                          child: Text('يدوي'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'whatsapp',
                                          child: Text('واتساب'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'qareeblak',
                                          child: Text('قريبلك'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'maintenance',
                                          child: Text('صيانة'),
                                        ),
                                      ],
                                      onChanged: normalizeHalanSource(
                                                  _original!.source) ==
                                              'qareeblak'
                                          ? null
                                          : (v) {
                                              if (v != null) {
                                                setState(() => _source = v);
                                              }
                                            },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              DropdownButtonFormField<String?>(
                                initialValue: _couriers.any(
                                  (c) => c.id == _courierId,
                                )
                                    ? _courierId
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'المندوب المعين',
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('غير معين'),
                                  ),
                                  ..._couriers.map(
                                    (c) => DropdownMenuItem<String?>(
                                      value: c.id,
                                      child: Text(c.name),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _courierId = v),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                controller: _notesCtrl,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  labelText: 'ملاحظات',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: AppSpacing.md),

                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'الأصناف (${_items.length})',
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (normalizeHalanSource(_original!.source) !=
                                      'qareeblak')
                                    TextButton.icon(
                                    onPressed: () {
                                      setState(
                                        () => _items.add(
                                          _EditableOrderItem(
                                            name: '',
                                            price: 0,
                                            quantity: 1,
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(LucideIcons.plus, size: 16),
                                    label: const Text('إضافة صنف'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              ..._items.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final item = entry.value;
                                return Container(
                                  margin: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  padding: const EdgeInsets.all(AppSpacing.sm),
                                  decoration: BoxDecoration(
                                    color: qTheme.elevatedSurface,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                    border:
                                        Border.all(color: qTheme.cardBorder),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextFormField(
                                              controller: item.nameCtrl,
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
                                              final removed = _items[idx];
                                              setState(() {
                                                _items.removeAt(idx);
                                              });
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback((_) {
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
                                            child: TextFormField(
                                              controller: item.qtyCtrl,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                labelText: 'الكمية',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.xs),
                                          Expanded(
                                            child: TextFormField(
                                              controller: item.priceCtrl,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                labelText: 'السعر',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (normalizeHalanSource(
                                              _original!.source) !=
                                          'qareeblak') ...[
                                        const SizedBox(height: AppSpacing.xs),
                                        TextFormField(
                                          controller: item.notesCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'ملاحظات الصنف (اختياري)',
                                            isDense: true,
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        ProviderSearchDropdown(
                                          initialProviderId: item.providerId,
                                          initialProviderName:
                                              item.providerName,
                                          onSelected: (provider) {
                                            setState(() {
                                              item.providerId = provider?.id;
                                              item.providerName =
                                                  provider?.name;
                                            });
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: AppSpacing.lg),

                      ElevatedButton.icon(
                        onPressed: _isSaving ? null : _save,
                        icon: const Icon(LucideIcons.save),
                        label: Text(
                          _isSaving ? 'جاري الحفظ...' : 'حفظ التعديلات',
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
