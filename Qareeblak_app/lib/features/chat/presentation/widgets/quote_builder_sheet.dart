import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/chat_models.dart';

/// Result emitted when a Provider confirms a price quote in [QuoteBuilderSheet].
@immutable
class QuoteBuilderPayload {
  const QuoteBuilderPayload({
    required this.items,
    this.appointmentDate,
    this.appointmentTime,
    this.appointmentType,
  });

  final List<QuoteItemModel> items;
  final String? appointmentDate;
  final String? appointmentTime;
  final String? appointmentType;
}

class _EditableQuoteRow {
  _EditableQuoteRow()
      : nameCtrl = TextEditingController(),
        priceCtrl = TextEditingController();

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
  }
}

/// Reusable modal sheet allowing a service provider or pharmacist to compose
/// either a multi-item quote or a car-service/appointment quote.
class QuoteBuilderSheet extends StatefulWidget {
  const QuoteBuilderSheet({
    super.key,
    this.isCarService = false,
  });

  final bool isCarService;

  static Future<QuoteBuilderPayload?> show(
    BuildContext context, {
    bool isCarService = false,
  }) {
    return showModalBottomSheet<QuoteBuilderPayload>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuoteBuilderSheet(isCarService: isCarService),
    );
  }

  @override
  State<QuoteBuilderSheet> createState() => _QuoteBuilderSheetState();
}

class _QuoteBuilderSheetState extends State<QuoteBuilderSheet> {
  late bool _carMode;
  final List<_EditableQuoteRow> _rows = [_EditableQuoteRow()];

  final _carServiceCtrl = TextEditingController();
  final _carPriceCtrl = TextEditingController();
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  @override
  void initState() {
    super.initState();
    _carMode = widget.isCarService;
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _carServiceCtrl.dispose();
    _carPriceCtrl.dispose();
    super.dispose();
  }

  double get _computedTotal {
    if (_carMode) {
      return double.tryParse(_carPriceCtrl.text.trim()) ?? 0;
    }
    return _rows.fold<double>(0, (sum, row) {
      final price = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      return sum + (price > 0 ? price : 0);
    });
  }

  bool get _canSubmit {
    if (_carMode) {
      final price = double.tryParse(_carPriceCtrl.text.trim()) ?? 0;
      return _carServiceCtrl.text.trim().isNotEmpty &&
          _selectedDate != null &&
          _selectedTime != null &&
          price > 0;
    }
    if (_rows.isEmpty) return false;
    for (final row in _rows) {
      final price = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      if (row.nameCtrl.text.trim().isEmpty || price <= 0) {
        return false;
      }
    }
    return true;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      setState(() => _selectedTime = picked);
    }
  }

  void _submit() {
    if (!_canSubmit) return;

    if (_carMode) {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate!);
      final hour = _selectedTime!.hour.toString().padLeft(2, '0');
      final min = _selectedTime!.minute.toString().padLeft(2, '0');
      final timeStr = '$hour:$min';
      final price = double.parse(_carPriceCtrl.text.trim());

      Navigator.of(context).pop(
        QuoteBuilderPayload(
          items: [
            QuoteItemModel(
              name: _carServiceCtrl.text.trim(),
              price: price,
            ),
          ],
          appointmentDate: dateStr,
          appointmentTime: timeStr,
          appointmentType: 'car_service',
        ),
      );
      return;
    }

    final items = _rows
        .map(
          (row) => QuoteItemModel(
            name: row.nameCtrl.text.trim(),
            price: double.parse(row.priceCtrl.text.trim()),
          ),
        )
        .toList();

    Navigator.of(context).pop(QuoteBuilderPayload(items: items));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
        AppSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Icon(
                    _carMode ? LucideIcons.car : LucideIcons.shoppingBag,
                    color: AppColors.successDarkText,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    _carMode ? 'إرسال عرض توصيل / موعد' : 'إنشاء عرض سعر',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق النموذج',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            // Mode selector
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('منتجات / خدمات'),
                  icon: Icon(LucideIcons.listChecks, size: 16),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text('رحلة / موعد'),
                  icon: Icon(LucideIcons.calendarClock, size: 16),
                ),
              ],
              selected: {_carMode},
              onSelectionChanged: (sel) => setState(() => _carMode = sel.first),
            ),
            const SizedBox(height: AppSpacing.md),

            if (_carMode) ...[
              TextField(
                controller: _carServiceCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'الخدمة',
                  hintText: 'مثال: توصيل من المطار',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(LucideIcons.calendar, size: 16),
                      label: Text(
                        _selectedDate != null
                            ? DateFormat('yyyy-MM-dd').format(_selectedDate!)
                            : 'تاريخ الرحلة',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(LucideIcons.clock, size: 16),
                      label: Text(
                        _selectedTime != null
                            ? '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
                            : 'وقت الرحلة',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _carPriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'السعر (ج.م)',
                  hintText: '0',
                ),
              ),
            ] else ...[
              for (var i = 0; i < _rows.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: qTheme.elevatedSurface,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: qTheme.cardBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _rows[i].nameCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'اسم المنتج / الخدمة...',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: TextField(
                            controller: _rows[i].priceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'السعر',
                              suffixText: 'ج.م',
                              isDense: true,
                            ),
                          ),
                        ),
                        if (_rows.length > 1)
                          IconButton(
                            tooltip: 'حذف',
                            color: AppColors.error,
                            onPressed: () {
                              late final _EditableQuoteRow removed;
                              setState(() {
                                removed = _rows.removeAt(i);
                              });
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                removed.dispose();
                              });
                            },
                            icon: const Icon(LucideIcons.trash2, size: 18),
                          ),
                      ],
                    ),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _rows.add(_EditableQuoteRow())),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('إضافة منتج آخر'),
              ),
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
                      '${_computedTotal == _computedTotal.roundToDouble() ? _computedTotal.toInt() : _computedTotal.toStringAsFixed(2)} ج.م',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.successDarkText,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 12,
                    ),
                  ),
                  onPressed: _canSubmit ? _submit : null,
                  icon: const Icon(LucideIcons.send, size: 18),
                  label: const Text(
                    'إرسال العرض',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
