import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../cart/domain/availability_parser.dart';
import '../../provider_dashboard_provider.dart';
import '../../widgets/maintenance_modals.dart';
import '../../widgets/order_detail_modal.dart';
import 'availability_slots_editor.dart';

/// Medical Clinic / Doctor Appointments tab matching
/// `src/components/features/doctor-appointments-tab.tsx` plus live appointment queue.
class DoctorAppointmentsTab extends ConsumerWidget {
  const DoctorAppointmentsTab({super.key});

  Future<void> _reschedule(
    BuildContext context,
    WidgetRef ref,
    String bookingId,
    DateTime? currentDate,
  ) async {
    final newDate = await RescheduleBookingModal.show(
      context,
      currentDate: currentDate,
    );
    if (newDate == null || !context.mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .rescheduleBooking(bookingId, newDate);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);

    final parsed = parseProviderAvailability(state.services);
    final medicalBookings = state.bookings.where((b) {
      final eff = state.effectiveStatusFor(b);
      return !b.isProviderInitiated && eff != 'rejected';
    }).toList();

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
          Row(
            children: [
              const Icon(LucideIcons.stethoscope, color: Color(0xFF0891B2)),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'جدول مواعيد العيادة (${medicalBookings.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          if (medicalBookings.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'لا توجد حجوزات مواعيد طبية حالياً',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (final b in medicalBookings) ...[
              Builder(
                builder: (context) {
                  final eff = state.effectiveStatusFor(b);
                  final (label, color) = providerStatusVisual(eff);
                  final isPending = eff == 'pending' ||
                      eff == 'pending_appointment' ||
                      eff == 'customer_rescheduled';

                  return Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.userName,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(b.serviceName, style: theme.textTheme.bodySmall),
                          if (b.appointmentDate != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'الموعد: ${DateFormat('yyyy-MM-dd • HH:mm').format(b.appointmentDate!.toLocal())}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: const Color(0xFF0891B2),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              if (isPending)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0891B2),
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () => notifier.updateBookingStatus(
                                    b.id,
                                    'confirmed',
                                  ),
                                  child: const Text('تأكيد الكشف'),
                                ),
                              if (eff == 'confirmed')
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.successDarkText,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () => notifier.updateBookingStatus(
                                    b.id,
                                    'completed',
                                  ),
                                  child: const Text('إتمام الكشف'),
                                ),
                              if (isPending || eff == 'confirmed') ...[
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () => _reschedule(
                                    context,
                                    ref,
                                    b.id,
                                    b.appointmentDate,
                                  ),
                                  child: const Text('تغيير الموعد'),
                                ),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.errorDarkText,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () => notifier.updateBookingStatus(
                                    b.id,
                                    'cancelled',
                                  ),
                                  child: const Text('إلغاء'),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],

          const SizedBox(height: AppSpacing.md),
          AvailabilitySlotsEditor(
            initialSlots: parsed.slots,
            accentColor: const Color(0xFF0891B2),
            onSave: (slots) => notifier.saveAvailability(
              descriptionJson: serializeAvailabilitySlots(slots),
            ),
          ),
        ],
      ),
    );
  }
}
