import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/app_toast.dart';
import '../../../../cart/domain/availability_parser.dart';

/// Shared `__AVAILABILITY__` date + time slot editor used by
/// `DoctorAppointmentsTab` and `MaintenanceAppointmentsTab`.
class AvailabilitySlotsEditor extends StatefulWidget {
  const AvailabilitySlotsEditor({
    super.key,
    required this.initialSlots,
    required this.accentColor,
    required this.onSave,
    this.isSaving = false,
  });

  final List<AvailabilitySlot> initialSlots;
  final Color accentColor;
  final Future<void> Function(List<AvailabilitySlot> slots) onSave;
  final bool isSaving;

  @override
  State<AvailabilitySlotsEditor> createState() =>
      _AvailabilitySlotsEditorState();
}

class _AvailabilitySlotsEditorState extends State<AvailabilitySlotsEditor> {
  late List<AvailabilitySlot> _slots;
  DateTime? _pickedDate;
  TimeOfDay? _pickedTime;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _slots = List<AvailabilitySlot>.from(widget.initialSlots);
  }

  @override
  void didUpdateWidget(covariant AvailabilitySlotsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSlots != widget.initialSlots) {
      _slots = List<AvailabilitySlot>.from(widget.initialSlots);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _pickedDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _pickedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _pickedTime ?? const TimeOfDay(hour: 12, minute: 0),
    );
    if (picked != null && mounted) {
      setState(() => _pickedTime = picked);
    }
  }

  void _addSlot() {
    if (_pickedDate == null || _pickedTime == null) {
      AppToast.error('يرجى تحديد التاريخ والوقت');
      return;
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(_pickedDate!);
    final timeStr =
        '${_pickedTime!.hour.toString().padLeft(2, '0')}:${_pickedTime!.minute.toString().padLeft(2, '0')}';

    final exists = _slots.any((s) => s.date == dateStr && s.time == timeStr);
    if (exists) {
      AppToast.error('هذا الموعد موجود بالفعل');
      return;
    }

    setState(() {
      _slots = [
        ..._slots,
        AvailabilitySlot(date: dateStr, time: timeStr, status: 'available'),
      ];
      _pickedDate = null;
      _pickedTime = null;
    });
  }

  Future<void> _handleSave() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(_slots);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final sorted = List<AvailabilitySlot>.from(_slots)
      ..sort((a, b) {
        final dc = a.date.compareTo(b.date);
        return dc != 0 ? dc : a.time.compareTo(b.time);
      });

    final busy = _saving || widget.isSaving;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Add Slot Bar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'إضافة مواعيد متاحة جديدة',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _pickDate,
                        icon: Icon(
                          LucideIcons.calendar,
                          size: 16,
                          color: widget.accentColor,
                        ),
                        label: Text(
                          _pickedDate != null
                              ? DateFormat('yyyy-MM-dd').format(_pickedDate!)
                              : 'التاريخ',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _pickTime,
                        icon: Icon(
                          LucideIcons.clock,
                          size: 16,
                          color: widget.accentColor,
                        ),
                        label: Text(
                          _pickedTime != null
                              ? '${_pickedTime!.hour.toString().padLeft(2, '0')}:${_pickedTime!.minute.toString().padLeft(2, '0')}'
                              : 'الوقت',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.accentColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 44),
                  ),
                  onPressed: _addSlot,
                  icon: const Icon(LucideIcons.plus, size: 17),
                  label: const Text('إضافة موعد'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Saved Slots List + Save Button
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
                        'المواعيد المضافة (${sorted.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.successDarkText,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: busy ? null : _handleSave,
                      icon: const Icon(LucideIcons.save, size: 16),
                      label: Text(busy ? 'جاري الحفظ...' : 'حفظ التغييرات'),
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.lg),
                if (sorted.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'لم يتم إضافة أي مواعيد متاحة بعد.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textMuted,
                      ),
                    ),
                  )
                else
                  for (final slot in sorted)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              slot.date,
                              style: TextStyle(
                                color: widget.accentColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: qTheme.elevatedSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              slot.time,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (slot.isBooked) ...[
                            const SizedBox(width: AppSpacing.xs),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.errorSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'محجوز',
                                style: TextStyle(
                                  color: AppColors.errorDarkText,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: IconButton(
                        tooltip: 'حذف الموعد',
                        color: AppColors.error,
                        onPressed: () {
                          setState(() {
                            _slots = _slots
                                .where(
                                  (s) =>
                                      !(s.date == slot.date &&
                                          s.time == slot.time),
                                )
                                .toList();
                          });
                        },
                        icon: const Icon(LucideIcons.trash2, size: 17),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
