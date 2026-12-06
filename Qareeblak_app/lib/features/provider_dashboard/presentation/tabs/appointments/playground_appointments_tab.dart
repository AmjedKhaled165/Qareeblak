import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../cart/domain/availability_parser.dart';
import '../../provider_dashboard_provider.dart';
import '../../widgets/order_detail_modal.dart';

/// Playground / Pitch Schedule & Day/Night Pricing tab matching
/// `src/components/features/playground-appointments-tab.tsx`.
class PlaygroundAppointmentsTab extends ConsumerStatefulWidget {
  const PlaygroundAppointmentsTab({super.key});

  @override
  ConsumerState<PlaygroundAppointmentsTab> createState() =>
      _PlaygroundAppointmentsTabState();
}

class _PlaygroundAppointmentsTabState
    extends ConsumerState<PlaygroundAppointmentsTab> {
  static final List<String> _allDaySlots = generate24HourSlots();

  late String _selectedDate;
  late List<AvailabilitySlot> _allSavedSlots;
  late Map<String, String> _currentDayStatuses;

  final _morningPriceCtrl = TextEditingController();
  final _nightPriceCtrl = TextEditingController();
  String _nightStartHour = '06:00 م';
  String _nightEndHour = '06:00 ص';

  String? _lastSyncedRaw;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    _allSavedSlots = const [];
    _currentDayStatuses = {};
  }

  @override
  void dispose() {
    _morningPriceCtrl.dispose();
    _nightPriceCtrl.dispose();
    super.dispose();
  }

  void _syncFromServicesIfNeeded(ProviderDashboardState state) {
    final avail = findAvailabilityService(state.services);
    final raw = avail?.description ?? '';
    if (_lastSyncedRaw == raw) return;
    _lastSyncedRaw = raw;

    final parsed = parseProviderAvailability(state.services);
    _allSavedSlots = parsed.slots;
    _morningPriceCtrl.text = parsed.pricing.morning > 0
        ? parsed.pricing.morning.toInt().toString()
        : '';
    _nightPriceCtrl.text = parsed.pricing.night > 0
        ? parsed.pricing.night.toInt().toString()
        : '';
    _nightStartHour = parsed.pricing.nightStartHour;
    _nightEndHour = parsed.pricing.nightEndHour;
    _rebuildDayStatuses();
  }

  void _rebuildDayStatuses() {
    final map = <String, String>{};
    for (final s in _allSavedSlots) {
      if (s.date == _selectedDate) {
        map[s.time] = s.status;
      }
    }
    _currentDayStatuses = map;
  }

  void _toggleSlot(String slotTime) {
    setState(() {
      final current = _currentDayStatuses[slotTime];
      if (current == null || current == 'available') {
        _currentDayStatuses[slotTime] = 'unavailable';
      } else if (current == 'unavailable') {
        _currentDayStatuses[slotTime] = 'booked';
      } else {
        _currentDayStatuses.remove(slotTime);
      }
    });
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
        _rebuildDayStatuses();
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final otherDates =
          _allSavedSlots.where((s) => s.date != _selectedDate).toList();
      final daySlots = _currentDayStatuses.entries
          .map(
            (e) => AvailabilitySlot(
              date: _selectedDate,
              time: e.key,
              status: e.value,
            ),
          )
          .toList();
      final mergedSlots = [...otherDates, ...daySlots];

      final morning = double.tryParse(_morningPriceCtrl.text.trim()) ?? 0;
      final night = double.tryParse(_nightPriceCtrl.text.trim()) ?? 0;
      final pricing = PlaygroundPricing(
        morning: morning,
        night: night,
        nightStartHour: _nightStartHour,
        nightEndHour: _nightEndHour,
      );

      final encoded = serializePlaygroundAvailability(
        slots: mergedSlots,
        pricing: pricing,
      );

      final ok = await ref
          .read(providerDashboardProvider.notifier)
          .saveAvailability(
            descriptionJson: encoded,
            basePrice: morning > night ? morning : night,
          );
      if (ok && mounted) {
        setState(() => _allSavedSlots = mergedSlots);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);

    _syncFromServicesIfNeeded(state);

    final startHours =
        _allDaySlots.map((s) => s.split(' - ').first).toList();
    final endHours = _allDaySlots.map((s) => s.split(' - ').last).toList();
    final playgroundBookings =
        state.bookings.where((b) => !b.isProviderInitiated).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          notifier.refreshBookings(),
          notifier.refreshServices(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Pricing Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.trophy, color: AppColors.successDarkText),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'تسعيرة الملعب',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _morningPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'سعر الساعة (صباحاً)',
                            suffixText: 'ج.م',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          controller: _nightPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'سعر الساعة (مساءً)',
                            suffixText: 'ج.م',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: startHours.contains(_nightStartHour)
                              ? _nightStartHour
                              : startHours.first,
                          decoration: const InputDecoration(
                            labelText: 'يبدأ المساء من:',
                            isDense: true,
                          ),
                          items: startHours
                              .map(
                                (h) =>
                                    DropdownMenuItem(value: h, child: Text(h)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _nightStartHour = v);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: endHours.contains(_nightEndHour)
                              ? _nightEndHour
                              : endHours.first,
                          decoration: const InputDecoration(
                            labelText: 'ينتهي المساء عند:',
                            isDense: true,
                          ),
                          items: endHours
                              .map(
                                (h) =>
                                    DropdownMenuItem(value: h, child: Text(h)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _nightEndHour = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Date Picker & Save Bar
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: _pickDate,
                          icon: const Icon(LucideIcons.calendar, size: 17),
                          label: Text('التاريخ: $_selectedDate'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.successDarkText,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        onPressed: _saving ? null : _save,
                        icon: const Icon(LucideIcons.save, size: 17),
                        label: Text(_saving ? 'جاري الحفظ...' : 'حفظ التغييرات'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'جدول الـ 24 ساعة — اضغط على الساعة للتبديل (متاح / غير متاح / محجوز)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _allDaySlots.map((slot) {
                      final st = _currentDayStatuses[slot];
                      final (bg, fg, label) = switch (st) {
                        'unavailable' => (
                            qTheme.elevatedSurface,
                            qTheme.textSecondary,
                            'غير متاح',
                          ),
                        'booked' => (
                            AppColors.error,
                            Colors.white,
                            'محجوز',
                          ),
                        _ => (
                            AppColors.successSoft,
                            AppColors.successDarkText,
                            'متاح',
                          ),
                      };
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _toggleSlot(slot),
                        child: Container(
                          width: 150,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: fg.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                slot,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                label,
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.85),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Playground Bookings Queue
          Text(
            'حجوزات الملاعب (${playgroundBookings.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final b in playgroundBookings)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: ListTile(
                title: Text('${b.userName} • ${b.serviceName}'),
                subtitle: Text(b.details ?? b.status),
                trailing: Text(
                  providerStatusVisual(state.effectiveStatusFor(b)).$1,
                  style: TextStyle(
                    color: providerStatusVisual(state.effectiveStatusFor(b)).$2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
