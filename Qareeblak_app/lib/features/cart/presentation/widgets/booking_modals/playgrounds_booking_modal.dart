import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/auth/auth_session_provider.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/network/api_exceptions.dart';
import '../../../../../core/router/app_routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/app_buttons.dart';
import '../../../../../core/widgets/app_inputs.dart';
import '../../../../../core/widgets/app_toast.dart';
import '../../../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../../../explore/data/providers_repository.dart';
import '../../../../explore/domain/discovery_models.dart';
import '../../../data/cart_bookings_repository.dart';
import '../../../domain/availability_parser.dart';

/// Returns `true` when [slotTime] refers to a past hour on today's [selectedDate].
bool isPlaygroundSlotPastForDate(
  String selectedDate,
  String slotTime, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final todayStr = DateFormat('yyyy-MM-dd').format(current);
  if (selectedDate.trim() != todayStr) return false;

  final startStr = slotTime.split(' - ').first.trim();
  final slotStartHour = PlaygroundPricing.parseHour24(startStr);
  return slotStartHour <= current.hour;
}

/// Playgrounds slot-based booking modal matching
/// `src/components/features/playgrounds-booking-modal.tsx`.
class PlaygroundsBookingModal extends ConsumerStatefulWidget {
  const PlaygroundsBookingModal({
    super.key,
    required this.provider,
    this.serviceName,
    this.onBookingComplete,
  });

  final ProviderModel provider;
  final String? serviceName;
  final VoidCallback? onBookingComplete;

  static Future<void> show(
    BuildContext context, {
    required ProviderModel provider,
    String? serviceName,
    VoidCallback? onBookingComplete,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => PlaygroundsBookingModal(
        provider: provider,
        serviceName: serviceName,
        onBookingComplete: onBookingComplete,
      ),
    );
  }

  @override
  ConsumerState<PlaygroundsBookingModal> createState() =>
      _PlaygroundsBookingModalState();
}

class _PlaygroundsBookingModalState
    extends ConsumerState<PlaygroundsBookingModal> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  late String _selectedDate;
  late List<String> _allSlots;
  late ParsedAvailability _availability;
  final List<String> _selectedTimes = [];
  final Map<String, Set<String>> _localBooked = {};
  int _step = 1;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    _allSlots = generate24HourSlots();
    _availability = parseProviderAvailability(widget.provider.services);
    final session = ref.read(authSessionProvider);
    if (session.name != null && session.name!.trim().isNotEmpty) {
      _nameCtrl.text = session.name!.trim();
    }
    if (session.phone != null && session.phone!.trim().isNotEmpty) {
      _phoneCtrl.text = session.phone!.trim();
    }
    Future.microtask(_refreshLatestAvailability);
  }

  Future<void> _refreshLatestAvailability() async {
    try {
      final fresh = await ref
          .read(providersRepositoryProvider)
          .getProviderById(widget.provider.id);
      if (!mounted) return;
      setState(() {
        _availability = parseProviderAvailability(fresh.services);
      });
    } catch (_) {
      // Keep initial widget.provider availability if offline or in tests.
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_selectedDate) ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
        _selectedTimes.clear();
      });
    }
  }

  Future<void> _submit() async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () {
          final router = GoRouter.of(context);
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
          router.push(AppRoutes.loginUser);
        },
      );
      return;
    }

    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _selectedTimes.isEmpty) {
      AppToast.error('يرجى إدخال الاسم واختيار ساعة واحدة على الأقل');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final totalPrice = _availability.pricing.calculateTotal(_selectedTimes);
      final serviceTitle = widget.serviceName ?? 'حجز ملعب (${_selectedTimes.length} ساعات)';
      final detailsStr =
          'الاسم: $name | الموعد: $_selectedDate | الساعات: ${_selectedTimes.join(' و ')}';

      await ref.read(cartBookingsRepositoryProvider).createBooking({
        'userId': session.userId,
        'providerId': widget.provider.id,
        'serviceId': null,
        'userName': name,
        'phone': _phoneCtrl.text.trim().isNotEmpty
            ? _phoneCtrl.text.trim()
            : '0000000000',
        'address': 'حجز ملعب',
        'location': 'ملاعب',
        'serviceName': serviceTitle,
        'providerName': widget.provider.name,
        'details': detailsStr,
        'price': totalPrice,
        'appointmentDate': '${_selectedDate}T00:00:00.000Z',
        'appointmentType': 'playground',
      });

      if (!mounted) return;
      _localBooked.putIfAbsent(_selectedDate, () => <String>{}).addAll(_selectedTimes);
      widget.onBookingComplete?.call();
      setState(() => _step = 2);
      AppToast.success('تم حجز الملعب بنجاح ⚽');
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('حدث خطأ أثناء الحجز، يرجى المحاولة مرة أخرى');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final savedByTime = <String, AvailabilitySlot>{};
    for (final slot in _availability.slots) {
      if (slot.date == _selectedDate) savedByTime[slot.time] = slot;
    }
    final currentUserId = ref.watch(
      authSessionProvider.select((s) => s.userId),
    );
    final localSet = _localBooked[_selectedDate] ?? const <String>{};
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);
    final isNarrow = MediaQuery.sizeOf(context).width < 340;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: _step == 2
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.circleCheck,
                      color: AppColors.success,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('تم تأكيد حجز الملعب!', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'تم حجز ${_selectedTimes.length} ساعة يوم $_selectedDate في ${widget.provider.name}.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppOutlineButton(
                    label: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: const Icon(
                          LucideIcons.trophy,
                          color: AppColors.success,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'حجز موعد بملعب',
                              style: theme.textTheme.titleLarge,
                            ),
                            Text(
                              widget.provider.name,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: qTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(LucideIcons.calendar, size: 17),
                    label: Text('التاريخ المحدد: $_selectedDate'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'اختر الساعات المتاحة (${_selectedTimes.length} مختارة)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _allSlots.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: isNarrow ? 2 : 3,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      mainAxisExtent: 54 + (textScale - 1.0) * 26,
                    ),
                    itemBuilder: (_, idx) {
                      final slotTime = _allSlots[idx];
                      final slotObj = savedByTime[slotTime];
                      final status = slotObj?.status ?? 'available';
                      final isPast = isPlaygroundSlotPastForDate(
                        _selectedDate,
                        slotTime,
                      );
                      final isMine = localSet.contains(slotTime) ||
                          (slotObj?.bookedBy != null &&
                              currentUserId != null &&
                              slotObj!.bookedBy == currentUserId);
                      final isBooked =
                          status == 'booked' ||
                          status == 'unavailable' ||
                          localSet.contains(slotTime);
                      final isDisabled = isBooked || isPast;
                      final isSelected = _selectedTimes.contains(slotTime);

                      final bgColor = isMine
                          ? AppColors.violet.withValues(alpha: 0.14)
                          : isBooked
                              ? AppColors.error.withValues(alpha: 0.12)
                              : isPast
                                  ? qTheme.elevatedSurface
                                  : (isSelected
                                      ? AppColors.success
                                      : qTheme.elevatedSurface);
                      final borderColor = isMine
                          ? AppColors.violet.withValues(alpha: 0.45)
                          : isBooked
                              ? AppColors.error.withValues(alpha: 0.35)
                              : isPast
                                  ? qTheme.cardBorder
                                  : (isSelected
                                      ? AppColors.success
                                      : qTheme.cardBorder);
                      final textColor = isMine
                          ? AppColors.violetDeep
                          : isBooked
                              ? AppColors.error
                              : isPast
                                  ? qTheme.textMuted
                                  : (isSelected
                                      ? Colors.white
                                      : theme.colorScheme.onSurface);

                      return InkWell(
                        onTap: isDisabled
                            ? null
                            : () {
                                setState(() {
                                  if (isSelected) {
                                    _selectedTimes.remove(slotTime);
                                  } else {
                                    _selectedTimes.add(slotTime);
                                  }
                                });
                              },
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                slotTime,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                ),
                              ),
                              if (isMine)
                                Text(
                                  'محجوز من قبلك',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.violetDeep,
                                  ),
                                )
                              else if (isPast && !isBooked)
                                Text(
                                  'منتهي',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w700,
                                    color: qTheme.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _nameCtrl,
                    label: 'الاسم بالكامل *',
                    hintText: 'أدخل اسمك',
                    prefixIcon: LucideIcons.user,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _phoneCtrl,
                    label: 'رقم الهاتف (اختياري)',
                    hintText: '01xxxxxxxxx',
                    prefixIcon: LucideIcons.phone,
                    keyboardType: TextInputType.phone,
                    forceLtr: true,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    label: 'تأكيد الحجز',
                    icon: LucideIcons.circleCheck,
                    isLoading: _isSubmitting,
                    onPressed: _submit,
                  ),
                ],
              ),
      ),
    );
  }
}
