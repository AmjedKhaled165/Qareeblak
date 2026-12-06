import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/domain/category_utils.dart';
import '../../../partner/presentation/widgets/contact_actions_helper.dart';
import '../../domain/provider_dashboard_models.dart';
import 'halan_items_list.dart';

/// Resolves localized Arabic status label & accent color for provider bookings.
(String label, Color color) providerStatusVisual(String status) {
  return switch (status) {
    'pending' => ('جديد', AppColors.warningDarkText),
    'pending_appointment' => ('بانتظار الموعد', AppColors.warningDarkText),
    'provider_rescheduled' => ('بانتظار رد العميل', AppColors.infoDarkText),
    'customer_rescheduled' => ('العميل اقترح موعداً', AppColors.violetDeep),
    'confirmed' => ('جاري التنفيذ', AppColors.primaryLight),
    'completed' => ('مكتمل', AppColors.successDarkText),
    'cancelled' => ('ملغي من العميل', AppColors.errorDarkText),
    'rejected' => ('مرفوض', AppColors.errorDarkText),
    _ => (status, AppColors.lightTextSecondary),
  };
}

/// Detailed bottom sheet / dialog for reviewing and acting on a provider booking
/// matching `src/components/providers/OrderDetailModal.tsx`.
class OrderDetailModal extends StatelessWidget {
  const OrderDetailModal({
    super.key,
    required this.booking,
    required this.effectiveStatus,
    this.providerCategory,
    required this.isPharmacy,
    this.onAccept,
    this.onReject,
    this.onComplete,
    this.onReschedule,
    this.onAcceptAppointment,
    this.onOpenChat,
  });

  final ProviderBookingModel booking;
  final String effectiveStatus;
  final String? providerCategory;
  final bool isPharmacy;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onComplete;
  final VoidCallback? onReschedule;
  final VoidCallback? onAcceptAppointment;
  final VoidCallback? onOpenChat;

  static Future<void> show(
    BuildContext context, {
    required ProviderBookingModel booking,
    required String effectiveStatus,
    String? providerCategory,
    required bool isPharmacy,
    VoidCallback? onAccept,
    VoidCallback? onReject,
    VoidCallback? onComplete,
    VoidCallback? onReschedule,
    VoidCallback? onAcceptAppointment,
    VoidCallback? onOpenChat,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: OrderDetailModal(
          booking: booking,
          effectiveStatus: effectiveStatus,
          providerCategory: providerCategory,
          isPharmacy: isPharmacy,
          onAccept: onAccept,
          onReject: onReject,
          onComplete: onComplete,
          onReschedule: onReschedule,
          onAcceptAppointment: onAcceptAppointment,
          onOpenChat: onOpenChat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final (statusLabel, statusColor) = providerStatusVisual(effectiveStatus);

    final isMaintenanceCat = isMaintenanceProvider(providerCategory);
    final isPlaygroundCat = isPlaygroundProvider(providerCategory);
    final phone = booking.extractedPhone;
    final address = booking.extractedAddress;
    final showPhone = isMaintenanceCat && phone != null;
    final hiddenPhoneHint = isPlaygroundCat
        ? '****** (مخفي للخصوصية)'
        : '****** (يظهر للمندوب فقط)';

    final isPending = effectiveStatus == 'pending' ||
        effectiveStatus == 'pending_appointment' ||
        effectiveStatus == 'customer_rescheduled';
    final isConfirmed = effectiveStatus == 'confirmed';
    final isArchived = effectiveStatus == 'completed' ||
        effectiveStatus == 'cancelled' ||
        effectiveStatus == 'rejected';

    final price = booking.effectivePrice;
    final priceText = price == price.roundToDouble()
        ? '${price.toInt()} ج.م'
        : '${price.toStringAsFixed(2)} ج.م';

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      theme.colorScheme.primary.withValues(alpha: 0.12),
                  child: Icon(
                    booking.isAppointment
                        ? LucideIcons.wrench
                        : LucideIcons.package,
                    color: theme.colorScheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'طلب #${booking.id.length > 8 ? booking.id.substring(0, 8) : booking.id}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        booking.serviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),

          // Scrollable Details
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Customer Info Section (privacy-aware)
                  _SectionBox(
                    title: 'بيانات العميل',
                    icon: LucideIcons.user,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.userName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              LucideIcons.phone,
                              size: 14,
                              color: showPhone
                                  ? AppColors.successDarkText
                                  : qTheme.textMuted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                showPhone ? phone : hiddenPhoneHint,
                                textDirection:
                                    showPhone ? TextDirection.ltr : null,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: showPhone
                                      ? AppColors.successDarkText
                                      : qTheme.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (showPhone)
                              IconButton(
                                tooltip: 'اتصال بالعميل',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    launchCustomerCall(context, phone),
                                icon: const Icon(
                                  LucideIcons.phoneCall,
                                  size: 16,
                                  color: AppColors.successDarkText,
                                ),
                              ),
                          ],
                        ),
                        if (isMaintenanceCat && address != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                LucideIcons.mapPin,
                                size: 14,
                                color: qTheme.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  address,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Courier Section for delivery orders
                  if (!booking.isAppointment) ...[
                    _SectionBox(
                      title: 'بيانات المندوب (دليفري)',
                      icon: LucideIcons.truck,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            booking.courierName?.isNotEmpty == true
                                ? booking.courierName!
                                : 'غير معين',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (booking.courierPhone?.isNotEmpty == true)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  booking.courierPhone!,
                                  textDirection: TextDirection.ltr,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.violetDeep,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'اتصال بالمندوب',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => launchCustomerCall(
                                    context,
                                    booking.courierPhone!,
                                  ),
                                  icon: const Icon(
                                    LucideIcons.phoneCall,
                                    size: 16,
                                    color: AppColors.violetDeep,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Appointment Date Banner
                  if (booking.appointmentDate != null) ...[
                    _SectionBox(
                      title: 'الموعد المحدد',
                      icon: LucideIcons.calendarClock,
                      child: Text(
                        DateFormat('yyyy-MM-dd • HH:mm')
                            .format(booking.appointmentDate!.toLocal()),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.infoDarkText,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Order Items & Total
                  _SectionBox(
                    title: 'الأصناف والتفاصيل',
                    icon: LucideIcons.listChecks,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HalanItemsList(
                          halanOrderId: booking.halanOrderId,
                          bookingId: booking.id,
                          fallbackItems: booking.items,
                          fallbackText: booking.details ?? booking.serviceName,
                        ),
                        const Divider(height: AppSpacing.lg),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'الإجمالي',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              priceText,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: AppColors.successDarkText,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (isPharmacy && onOpenChat != null && !isArchived) ...[
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 46),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        onOpenChat!();
                      },
                      icon: const Icon(LucideIcons.messageSquare, size: 18),
                      label: const Text('فتح المحادثة مع العميل'),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Action Footer
          if (!isArchived)
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  border: Border(top: BorderSide(color: qTheme.cardBorder)),
                ),
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (isPending && onAccept != null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.successDarkText,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(120, 44),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onAccept!();
                        },
                        icon: const Icon(LucideIcons.check, size: 18),
                        label: const Text('قبول الطلب'),
                      ),
                    if (effectiveStatus == 'customer_rescheduled' &&
                        onAcceptAppointment != null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.infoDarkText,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(120, 44),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onAcceptAppointment!();
                        },
                        icon: const Icon(LucideIcons.calendarCheck, size: 18),
                        label: const Text('تأكيد الموعد'),
                      ),
                    if ((isPending || isConfirmed) &&
                        booking.isAppointment &&
                        onReschedule != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(120, 44),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onReschedule!();
                        },
                        icon: const Icon(LucideIcons.calendarClock, size: 18),
                        label: const Text('تغيير الموعد'),
                      ),
                    if (isConfirmed && onComplete != null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(120, 44),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onComplete!();
                        },
                        icon: const Icon(LucideIcons.circleCheckBig, size: 18),
                        label: const Text('إتمام الطلب'),
                      ),
                    if (isPending && !booking.isManualOrder && onReject != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.errorDarkText,
                          minimumSize: const Size(100, 44),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onReject!();
                        },
                        icon: const Icon(LucideIcons.x, size: 18),
                        label: const Text('رفض'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  const _SectionBox({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: qTheme.elevatedSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: qTheme.textSecondary),
              const SizedBox(width: 6),
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: qTheme.textSecondary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          child,
        ],
      ),
    );
  }
}
