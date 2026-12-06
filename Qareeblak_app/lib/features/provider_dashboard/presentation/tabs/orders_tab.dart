import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/domain/category_utils.dart';
import '../../domain/provider_dashboard_models.dart';
import '../provider_dashboard_provider.dart';
import '../widgets/halan_items_list.dart';
import '../widgets/maintenance_modals.dart';
import '../widgets/order_detail_modal.dart';
import '../widgets/provider_order_modal.dart';

/// Filter options in the provider Orders tab.
enum ProviderOrdersFilter { all, pending, confirmed, completed, cancelled }

/// Provider orders feed featuring filter chips, optimistic accept/reject/complete
/// transitions, Provider-Initiated Halan delivery order creation & editing,
/// `preparing`/`ready` toggles, `HalanItemsList`, and server pagination.
class OrdersTab extends ConsumerStatefulWidget {
  const OrdersTab({
    super.key,
    this.initialFilter = ProviderOrdersFilter.all,
    this.onOpenConsultationForBooking,
  });

  final ProviderOrdersFilter initialFilter;
  final void Function(ProviderBookingModel booking)?
      onOpenConsultationForBooking;

  @override
  ConsumerState<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends ConsumerState<OrdersTab> {
  late ProviderOrdersFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void didUpdateWidget(covariant OrdersTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      _filter = widget.initialFilter;
    }
  }

  List<ProviderBookingModel> _applyFilter(
    List<ProviderBookingModel> all,
    ProviderDashboardState st,
  ) {
    return all.where((b) {
      final eff = st.effectiveStatusFor(b);
      return switch (_filter) {
        ProviderOrdersFilter.all => true,
        ProviderOrdersFilter.pending =>
          eff == 'pending' ||
              eff == 'pending_appointment' ||
              eff == 'customer_rescheduled',
        ProviderOrdersFilter.confirmed =>
          eff == 'confirmed' || eff == 'provider_rescheduled',
        ProviderOrdersFilter.completed => eff == 'completed',
        ProviderOrdersFilter.cancelled =>
          eff == 'cancelled' || eff == 'rejected',
      };
    }).toList();
  }

  Future<void> _handleAccept(
    ProviderBookingModel booking,
    bool isMaintenance,
  ) async {
    final notifier = ref.read(providerDashboardProvider.notifier);
    if (isMaintenance && booking.effectivePrice <= 0) {
      final estimate = await PriceEstimationModal.show(context);
      if (estimate == null || !mounted) return;
      await notifier.updateBookingStatus(
        booking.id,
        'confirmed',
        price: estimate,
      );
      return;
    }
    await notifier.updateBookingStatus(booking.id, 'confirmed');
  }

  Future<void> _handleReschedule(ProviderBookingModel booking) async {
    final newDate = await RescheduleBookingModal.show(
      context,
      currentDate: booking.appointmentDate,
    );
    if (newDate == null || !mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .rescheduleBooking(booking.id, newDate);
  }

  Future<void> _openCreateOrder() async {
    final payloads = await ProviderOrderModal.showBatch(context);
    if (payloads == null || payloads.isEmpty || !mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .createProviderOrdersBatch(payloads);
  }

  Future<void> _openEditOrder(ProviderBookingModel booking) async {
    final payload = await ProviderOrderModal.show(
      context,
      existingOrder: booking,
    );
    if (payload == null || !mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .updateProviderOrder(booking.id, payload);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);

    final providerCategory = state.provider?.category;
    final isPharmacy = isPharmacyProvider(providerCategory);
    final isMaintenance = isMaintenanceProvider(providerCategory);
    final filtered = _applyFilter(state.bookings, state);

    return Column(
      children: [
        // Top action bar + filters
        Container(
          color: theme.cardColor,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 44),
                ),
                onPressed: _openCreateOrder,
                icon: const Icon(LucideIcons.packagePlus, size: 18),
                label: const Text('إنشاء طلب توصيل جديد'),
              ),
              const SizedBox(height: AppSpacing.xs),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      (ProviderOrdersFilter.all, 'الكل'),
                      (ProviderOrdersFilter.pending, 'جديد'),
                      (ProviderOrdersFilter.confirmed, 'قيد التنفيذ'),
                      (ProviderOrdersFilter.completed, 'مكتمل'),
                      (ProviderOrdersFilter.cancelled, 'ملغي / مرفوض'),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(entry.$2),
                          selected: _filter == entry.$1,
                          onSelected: (_) => setState(() => _filter = entry.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: qTheme.cardBorder),

        // Bookings list
        Expanded(
          child: RefreshIndicator(
            onRefresh: notifier.refreshBookings,
            child: state.bookingsLoading && state.bookings.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 64),
                            child: Column(
                              children: [
                                Icon(
                                  LucideIcons.inbox,
                                  size: 46,
                                  color: qTheme.textMuted,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'لا توجد طلبات مطابقة حالياً',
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
                        itemCount:
                            filtered.length + (state.bookingsHasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= filtered.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.sm,
                              ),
                              child: Center(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(180, 44),
                                  ),
                                  onPressed: state.bookingsLoadingMore
                                      ? null
                                      : notifier.loadMoreBookings,
                                  icon: state.bookingsLoadingMore
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          LucideIcons.chevronDown,
                                          size: 16,
                                        ),
                                  label: const Text('تحميل المزيد'),
                                ),
                              ),
                            );
                          }

                          final b = filtered[index];
                          final effStatus = state.effectiveStatusFor(b);
                          final (label, color) =
                              providerStatusVisual(effStatus);
                          final price = b.effectivePrice;
                          final priceText = price == price.roundToDouble()
                              ? '${price.toInt()} ج.م'
                              : '${price.toStringAsFixed(2)} ج.م';

                          return Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: InkWell(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusLg),
                              onTap: () => OrderDetailModal.show(
                                context,
                                booking: b,
                                effectiveStatus: effStatus,
                                providerCategory: providerCategory,
                                isPharmacy: isPharmacy,
                                onAccept: () => _handleAccept(b, isMaintenance),
                                onReject: () => notifier.updateBookingStatus(
                                  b.id,
                                  'rejected',
                                ),
                                onComplete: () => notifier.updateBookingStatus(
                                  b.id,
                                  'completed',
                                ),
                                onReschedule: () => _handleReschedule(b),
                                onAcceptAppointment: () =>
                                    notifier.acceptAppointment(b.id),
                                onOpenChat: widget.onOpenConsultationForBooking ==
                                        null
                                    ? null
                                    : () => widget
                                        .onOpenConsultationForBooking!(b),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '#${b.id} • ${b.userName}',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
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
                                    Text(
                                      b.serviceName,
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    HalanItemsList(
                                      halanOrderId: b.halanOrderId,
                                      bookingId: b.id,
                                      fallbackItems: b.items,
                                      fallbackText: b.details ?? '',
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          priceText,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            color: AppColors.successDarkText,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          'اضغط للتفاصيل',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: qTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    _buildInlineActions(
                                      b,
                                      effStatus,
                                      isMaintenance,
                                      notifier,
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
      ],
    );
  }

  Widget _buildInlineActions(
    ProviderBookingModel b,
    String effStatus,
    bool isMaintenance,
    ProviderDashboardNotifier notifier,
  ) {
    final isPending = effStatus == 'pending' ||
        effStatus == 'pending_appointment' ||
        effStatus == 'customer_rescheduled';

    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        if (isPending) ...[
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successDarkText,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => _handleAccept(b, isMaintenance),
            child: const Text('قبول'),
          ),
          if (!b.isManualOrder)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.errorDarkText,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => notifier.updateBookingStatus(b.id, 'rejected'),
              child: const Text('رفض'),
            ),
        ],
        if (effStatus == 'confirmed' && !b.isProviderInitiated)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => notifier.updateBookingStatus(b.id, 'completed'),
            child: const Text('إتمام'),
          ),
        if (b.isProviderInitiated && !b.isArchived) ...[
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => notifier.updateProviderOrderStatus(
              b.id,
              'preparing',
            ),
            child: const Text('جاري التجهيز'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successDarkText,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => notifier.updateProviderOrderStatus(b.id, 'ready'),
            child: const Text('تم التجهيز'),
          ),
          if (b.canEditProviderOrder)
            IconButton(
              tooltip: 'تعديل الطلب',
              onPressed: () => _openEditOrder(b),
              icon: const Icon(LucideIcons.pencil, size: 18),
            ),
        ],
      ],
    );
  }
}
