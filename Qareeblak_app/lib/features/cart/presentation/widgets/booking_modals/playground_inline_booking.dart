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
import '../../../../explore/domain/discovery_models.dart';
import '../../../data/cart_bookings_repository.dart';
import '../../../domain/availability_parser.dart';

/// Inline playground booking card rendered inside `ProviderDetailsScreen`
/// when `isPlaygroundProvider(provider.category)` is true, matching
/// `src/components/features/playground-inline-booking.tsx`.
class PlaygroundInlineBooking extends ConsumerStatefulWidget {
  const PlaygroundInlineBooking({
    super.key,
    required this.provider,
    this.onBookingComplete,
  });

  final ProviderModel provider;
  final VoidCallback? onBookingComplete;

  @override
  ConsumerState<PlaygroundInlineBooking> createState() =>
      _PlaygroundInlineBookingState();
}

class _PlaygroundInlineBookingState
    extends ConsumerState<PlaygroundInlineBooking> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  late String _selectedDate;
  late List<String> _allDaySlots;
  final List<String> _selectedTimes = [];
  final Map<String, Set<String>> _localBooked = {};
  int _step = 1;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    _allDaySlots = generate24HourSlots();
    final session = ref.read(authSessionProvider);
    if (session.name != null && session.name!.trim().isNotEmpty) {
      _nameCtrl.text = session.name!.trim();
    }
    if (session.phone != null && session.phone!.trim().isNotEmpty) {
      _phoneCtrl.text = session.phone!.trim();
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

  Future<void> _submit(ParsedAvailability availability) async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _selectedTimes.isEmpty) {
      AppToast.error('يرجى ملء الاسم واختيار وقت واحد على الأقل');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final totalPrice = availability.pricing.calculateTotal(_selectedTimes);
      final serviceName = 'حجز ملعب (${_selectedTimes.length} ساعات)';
      final details =
          'الاسم: $name | الموعد: $_selectedDate | الساعات: ${_selectedTimes.join(' و ')}';

      await ref.read(cartBookingsRepositoryProvider).createBooking({
        'userId': session.userId,
        'providerId': widget.provider.id,
        'providerName': widget.provider.name,
        'serviceId': null,
        'userName': name,
        'phone': _phoneCtrl.text.trim().isNotEmpty
            ? _phoneCtrl.text.trim()
            : '0000000000',
        'address': 'حجز ملعب',
        'location': 'ملاعب',
        'serviceName': serviceName,
        'details': details,
        'price': totalPrice,
        'appointmentDate': '${_selectedDate}T00:00:00.000Z',
        'appointmentType': 'playground',
      });

      if (!mounted) return;
      _localBooked.putIfAbsent(_selectedDate, () => <String>{}).addAll(_selectedTimes);
      widget.onBookingComplete?.call();
      setState(() => _step = 2);
      AppToast.success('تم تأكيد حجز الملعب بنجاح ⚽');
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
    final availability = parseProviderAvailability(widget.provider.services);
    final totalPrice = availability.pricing.calculateTotal(_selectedTimes);

    final statusBySlot = <String, String>{};
    for (final slot in availability.slots) {
      if (slot.date == _selectedDate) statusBySlot[slot.time] = slot.status;
    }
    for (final local in (_localBooked[_selectedDate] ?? const <String>{})) {
      statusBySlot[local] = 'booked';
    }

    final todayStr = DateFormat('yyyy-MM-dd', 'en').format(DateTime.now());
    final currentHour = DateTime.now().hour;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: AppColors.success,
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: const Icon(
                    LucideIcons.trophy,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'حجز موعد بملعب',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${widget.provider.name} - ${widget.provider.location}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: _step == 2
                ? Column(
                    children: [
                      const SizedBox(height: AppSpacing.sm),
                      const Icon(
                        LucideIcons.circleCheck,
                        color: AppColors.success,
                        size: 48,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'تم إرسال الحجز بنجاح!',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'الساعات المحجوزة (${_selectedTimes.length}) ليوم $_selectedDate',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppOutlineButton(
                        label: 'حجز موعد آخر',
                        onPressed: () {
                          setState(() {
                            _selectedTimes.clear();
                            _step = 1;
                          });
                        },
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(LucideIcons.calendar, size: 18),
                        label: Text('التاريخ المحدد: $_selectedDate'),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _LegendDot(color: AppColors.success, label: 'متاح'),
                          _LegendDot(color: qTheme.textMuted, label: 'غير متوفر'),
                          _LegendDot(color: AppColors.error, label: 'محجوز'),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _allDaySlots.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          childAspectRatio: 1.9,
                        ),
                        itemBuilder: (_, idx) {
                          final timeRange = _allDaySlots[idx];
                          final rawStatus = statusBySlot[timeRange];
                          final isBooked = rawStatus == 'booked';
                          final isUnavailable = rawStatus == 'unavailable';
                          final startPart = timeRange.split(' - ').first;
                          final slotHour =
                              PlaygroundPricing.parseHour24(startPart);
                          final isPast =
                              _selectedDate == todayStr && slotHour <= currentHour;
                          final isDisabled = isBooked || isUnavailable || isPast;
                          final isSelected = _selectedTimes.contains(timeRange);

                          final Color bg;
                          final Color fg;
                          if (isSelected) {
                            bg = AppColors.success;
                            fg = Colors.white;
                          } else if (isBooked) {
                            bg = AppColors.error.withValues(alpha: 0.12);
                            fg = AppColors.error;
                          } else if (isUnavailable || isPast) {
                            bg = qTheme.elevatedSurface;
                            fg = qTheme.textMuted;
                          } else {
                            bg = AppColors.success.withValues(alpha: 0.1);
                            fg = AppColors.successDarkText;
                          }

                          return InkWell(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                            onTap: isDisabled
                                ? null
                                : () {
                                    setState(() {
                                      if (isSelected) {
                                        _selectedTimes.remove(timeRange);
                                      } else {
                                        _selectedTimes.add(timeRange);
                                        _selectedTimes.sort(
                                          (a, b) => _allDaySlots
                                              .indexOf(a)
                                              .compareTo(_allDaySlots.indexOf(b)),
                                        );
                                      }
                                    });
                                  },
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusSm),
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.success
                                      : qTheme.cardBorder,
                                ),
                              ),
                              child: Text(
                                timeRange,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: fg,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (totalPrice > 0) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.1),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'التكلفة التقديرية (${_selectedTimes.length} ساعة)',
                                style: theme.textTheme.labelLarge,
                              ),
                              Text(
                                '${totalPrice.toStringAsFixed(0)} ج.م',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.successDarkText,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
                      const SizedBox(height: AppSpacing.md),
                      AppPrimaryButton(
                        label: 'تأكيد حجز الملعب',
                        icon: LucideIcons.circleCheck,
                        isLoading: _isSubmitting,
                        onPressed: () => _submit(availability),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}
