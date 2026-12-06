import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/provider_dashboard_models.dart';

class _OrderRowCtrls {
  _OrderRowCtrls({String name = '', String price = '', String qty = '1'})
      : nameCtrl = TextEditingController(text: name),
        priceCtrl = TextEditingController(text: price),
        qtyCtrl = TextEditingController(text: qty);

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
  }
}

class _OrderBatchEntry {
  _OrderBatchEntry({
    List<_OrderRowCtrls>? rows,
    String phone = '',
    String address = '',
  })  : rows = rows ?? [_OrderRowCtrls()],
        phoneCtrl = TextEditingController(text: phone),
        addressCtrl = TextEditingController(text: address);

  final List<_OrderRowCtrls> rows;
  final TextEditingController phoneCtrl;
  final TextEditingController addressCtrl;

  double get total => rows.fold<double>(0, (sum, row) {
        final price = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
        final qty = int.tryParse(row.qtyCtrl.text.trim()) ?? 0;
        if (price <= 0 || qty <= 0) return sum;
        return sum + (price * qty);
      });

  bool get isValid {
    if (rows.isEmpty) return false;
    for (final row in rows) {
      final price = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      final qty = int.tryParse(row.qtyCtrl.text.trim()) ?? 0;
      if (row.nameCtrl.text.trim().isEmpty || price <= 0 || qty <= 0) {
        return false;
      }
    }
    return true;
  }

  ProviderOrderPayload toPayload() {
    final items = rows
        .map(
          (r) => HalanOrderItem(
            name: r.nameCtrl.text.trim(),
            price: double.parse(r.priceCtrl.text.trim()),
            quantity: int.parse(r.qtyCtrl.text.trim()),
          ),
        )
        .toList();

    return ProviderOrderPayload(
      items: items,
      customerPhone:
          phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
      deliveryAddress:
          addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
    );
  }

  void dispose() {
    for (final row in rows) {
      row.dispose();
    }
    phoneCtrl.dispose();
    addressCtrl.dispose();
  }
}

/// Modal bottom sheet allowing service providers to create single/batch or edit
/// Provider-Initiated Halan delivery orders (`POST/PUT /api/provider-orders`).
class ProviderOrderModal extends StatefulWidget {
  const ProviderOrderModal({
    super.key,
    this.existingOrder,
    this.allowBatch = false,
  });

  final ProviderBookingModel? existingOrder;
  final bool allowBatch;

  static Future<ProviderOrderPayload?> show(
    BuildContext context, {
    ProviderBookingModel? existingOrder,
  }) async {
    final res = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProviderOrderModal(existingOrder: existingOrder),
    );
    if (res is ProviderOrderPayload) return res;
    if (res is List<ProviderOrderPayload> && res.isNotEmpty) return res.first;
    return null;
  }

  static Future<List<ProviderOrderPayload>?> showBatch(
    BuildContext context,
  ) async {
    final res = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProviderOrderModal(allowBatch: true),
    );
    if (res is List<ProviderOrderPayload>) return res;
    if (res is ProviderOrderPayload) return [res];
    return null;
  }

  @override
  State<ProviderOrderModal> createState() => _ProviderOrderModalState();
}

class _ProviderOrderModalState extends State<ProviderOrderModal> {
  final List<_OrderBatchEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingOrder;
    if (existing != null && existing.items.isNotEmpty) {
      _entries.add(
        _OrderBatchEntry(
          rows: existing.items
              .map(
                (item) => _OrderRowCtrls(
                  name: item.name,
                  price: item.price == item.price.roundToDouble()
                      ? item.price.toInt().toString()
                      : item.price.toString(),
                  qty: item.quantity.toString(),
                ),
              )
              .toList(),
          phone: existing.extractedPhone ?? '',
          address: existing.extractedAddress ?? '',
        ),
      );
    } else {
      _entries.add(_OrderBatchEntry());
    }
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  double get _total =>
      _entries.fold<double>(0, (sum, entry) => sum + entry.total);

  bool get _canSubmit =>
      _entries.isNotEmpty && _entries.every((e) => e.isValid);

  void _submit() {
    if (!_canSubmit) return;
    final payloads = _entries.map((e) => e.toPayload()).toList();
    if (widget.allowBatch) {
      Navigator.of(context).pop(payloads);
    } else {
      Navigator.of(context).pop(payloads.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.existingOrder != null;
    final isBatch = widget.allowBatch && !isEditing;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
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
                CircleAvatar(
                  backgroundColor:
                      AppColors.secondary.withValues(alpha: 0.14),
                  child: const Icon(
                    LucideIcons.packagePlus,
                    color: AppColors.secondary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    isEditing ? 'تعديل طلب التوصيل' : 'إنشاء طلب توصيل جديد',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            for (var orderIdx = 0; orderIdx < _entries.length; orderIdx++)
              _buildOrderCard(context, theme, qTheme, orderIdx, isBatch),

            if (isBatch) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => setState(() => _entries.add(_OrderBatchEntry())),
                icon: const Icon(LucideIcons.userPlus, size: 16),
                label: const Text('إضافة طلب آخر (لعميل جديد)'),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            const Divider(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الإجمالي',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                    ),
                    Text(
                      '${_total == _total.roundToDouble() ? _total.toInt() : _total.toStringAsFixed(2)} ج.م',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.successDarkText,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 12,
                    ),
                  ),
                  onPressed: _canSubmit ? _submit : null,
                  icon: const Icon(LucideIcons.check, size: 18),
                  label: Text(
                    isEditing
                        ? 'حفظ التعديلات'
                        : (_entries.length > 1
                            ? 'إرسال ${_entries.length} طلبات للتوصيل'
                            : 'إرسال الطلب للتوصيل'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    int orderIdx,
    bool isBatch,
  ) {
    final entry = _entries[orderIdx];
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: isBatch ? const EdgeInsets.all(AppSpacing.sm) : EdgeInsets.zero,
      decoration: isBatch
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(color: qTheme.cardBorder),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_entries.length > 1) ...[
            Row(
              children: [
                Text(
                  'طلب #${orderIdx + 1}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppColors.secondary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'حذف هذا الطلب',
                  color: AppColors.error,
                  onPressed: () {
                    final removed = _entries[orderIdx];
                    setState(() {
                      _entries.removeAt(orderIdx);
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      removed.dispose();
                    });
                  },
                  icon: const Icon(LucideIcons.trash2, size: 18),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          for (var i = 0; i < entry.rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Container(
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
                            controller: entry.rows[i].nameCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'اسم الصنف / المنتج',
                              isDense: true,
                            ),
                          ),
                        ),
                        if (entry.rows.length > 1)
                          IconButton(
                            tooltip: 'حذف الصنف',
                            color: AppColors.error,
                            onPressed: () {
                              final removed = entry.rows[i];
                              setState(() {
                                entry.rows.removeAt(i);
                              });
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                removed.dispose();
                              });
                            },
                            icon: const Icon(LucideIcons.trash2, size: 18),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: entry.rows[i].priceCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'السعر',
                              suffixText: 'ج.م',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: TextField(
                            controller: entry.rows[i].qtyCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'الكمية',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () =>
                setState(() => entry.rows.add(_OrderRowCtrls())),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('إضافة صنف آخر'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: entry.phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'رقم هاتف العميل (اختياري)',
              prefixIcon: Icon(LucideIcons.phone, size: 18),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: entry.addressCtrl,
            decoration: const InputDecoration(
              labelText: 'عنوان التوصيل (اختياري)',
              prefixIcon: Icon(LucideIcons.mapPin, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}
