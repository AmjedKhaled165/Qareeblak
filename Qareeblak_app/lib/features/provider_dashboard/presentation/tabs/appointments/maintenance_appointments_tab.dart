import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../cart/domain/availability_parser.dart';
import '../../../domain/provider_dashboard_models.dart';
import '../../provider_dashboard_provider.dart';
import '../../widgets/maintenance_modals.dart';
import '../../widgets/order_detail_modal.dart';
import 'availability_slots_editor.dart';

/// Maintenance & Craftsman Appointments tab supporting reschedule negotiation,
/// price estimation before acceptance, and `__AVAILABILITY__` slot management
/// matching `src/components/features/maintenance-appointments-tab.tsx`.
class MaintenanceAppointmentsTab extends ConsumerWidget {
  const MaintenanceAppointmentsTab({super.key});

  Future<void> _proposeReschedule(
    BuildContext context,
    WidgetRef ref,
    ProviderBookingModel booking,
  ) async {
    final newDate = await RescheduleBookingModal.show(
      context,
      currentDate: booking.appointmentDate,
    );
    if (newDate == null || !context.mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .rescheduleBooking(booking.id, newDate);
  }

  Future<void> _estimateAndAccept(
    BuildContext context,
    WidgetRef ref,
    ProviderBookingModel booking,
  ) async {
    final notifier = ref.read(providerDashboardProvider.notifier);
    if (booking.effectivePrice > 0) {
      await notifier.updateBookingStatus(booking.id, 'confirmed');
      return;
    }

    final estimate = await PriceEstimationModal.show(context);
    if (estimate == null || !context.mounted) return;
    await notifier.updateBookingStatus(
      booking.id,
      'confirmed',
      price: estimate,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);

    final parsed = parseProviderAvailability(state.services);
    final maintenanceQueue = state.bookings.where((b) {
      final eff = state.effectiveStatusFor(b);
      return !b.isProviderInitiated &&
          (b.isAppointment ||
              eff == 'pending_appointment' ||
              eff == 'customer_rescheduled' ||
              eff == 'provider_rescheduled' ||
              eff == 'pending');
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
              const Icon(LucideIcons.wrench, color: AppColors.infoDarkText),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'مواعيد الصيانة والتفاوض (${maintenanceQueue.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          if (maintenanceQueue.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'لا توجد مواعيد صيانة معلقة حالياً',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (final b in maintenanceQueue) ...[
              Builder(
                builder: (context) {
                  final eff = state.effectiveStatusFor(b);
                  final (label, color) = providerStatusVisual(eff);
                  final customerProposed = eff == 'customer_rescheduled';
                  final isPending = eff == 'pending' ||
                      eff == 'pending_appointment' ||
                      customerProposed;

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
                                color: AppColors.infoDarkText,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              if (customerProposed)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.successDarkText,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () =>
                                      notifier.acceptAppointment(b.id),
                                  child: const Text('قبول الموعد'),
                                )
                              else if (isPending)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.successDarkText,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _estimateAndAccept(context, ref, b),
                                  child: Text(
                                    b.effectivePrice > 0
                                        ? 'قبول الطلب'
                                        : 'تقدير السعر وقبول',
                                  ),
                                ),
                              if (isPending || eff == 'confirmed')
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _proposeReschedule(context, ref, b),
                                  child: const Text('اقتراح موعد آخر'),
                                ),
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
            accentColor: AppColors.infoDarkText,
            onSave: (slots) => notifier.saveAvailability(
              descriptionJson: serializeAvailabilitySlots(slots),
            ),
          ),
        ],
      ),
    );
  }
}
