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

/// Doctor / Nurse medical appointment modal matching
/// `src/components/features/doctor-booking-modal.tsx`.
class DoctorBookingModal extends ConsumerStatefulWidget {
  const DoctorBookingModal({
    super.key,
    required this.provider,
    this.serviceName,
  });

  final ProviderModel provider;
  final String? serviceName;

  static Future<void> show(
    BuildContext context, {
    required ProviderModel provider,
    String? serviceName,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DoctorBookingModal(
        provider: provider,
        serviceName: serviceName,
      ),
    );
  }

  @override
  ConsumerState<DoctorBookingModal> createState() => _DoctorBookingModalState();
}

class _DoctorBookingModalState extends ConsumerState<DoctorBookingModal> {
  final _patientNameCtrl = TextEditingController();
  final _customServiceCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late ParsedAvailability _availability;
  String _selectedDate = '';
  String _selectedTime = '';
  int _step = 1;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _availability = parseProviderAvailability(widget.provider.services);
    final session = ref.read(authSessionProvider);
    if (session.name != null && session.name!.trim().isNotEmpty) {
      _patientNameCtrl.text = session.name!.trim();
    }
    if (session.phone != null && session.phone!.trim().isNotEmpty) {
      _phoneCtrl.text = session.phone!.trim();
    }
  }

  @override
  void dispose() {
    _patientNameCtrl.dispose();
    _customServiceCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      setState(() => _selectedTime = '$hh:$mm');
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

    final isCustom =
        widget.serviceName == null || widget.serviceName!.trim().isEmpty;
    if (isCustom && _customServiceCtrl.text.trim().isEmpty) {
      AppToast.error('يرجى تحديد نوع الخدمة الطبية المطلوبة');
      return;
    }
    if (_patientNameCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().length < 10 ||
        _selectedDate.isEmpty ||
        _selectedTime.isEmpty) {
      AppToast.error('يرجى ملء اسم المريض ورقم الهاتف والتاريخ والوقت');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final finalServiceName = isCustom
          ? 'حجز مخصص: ${_customServiceCtrl.text.trim()}'
          : widget.serviceName!;
      final normalizedTime =
          _selectedTime.length == 5 ? '$_selectedTime:00' : _selectedTime;
      final fullDate = DateTime.tryParse('${_selectedDate}T$normalizedTime')
              ?.toUtc()
              .toIso8601String() ??
          '${_selectedDate}T${normalizedTime}Z';
      final notes = _notesCtrl.text.trim();
      final detailsStr =
          'المريض: ${_patientNameCtrl.text.trim()} | الهاتف: ${_phoneCtrl.text.trim()} | الموعد: $_selectedDate $_selectedTime${notes.isNotEmpty ? ' | تفاصيل: $notes' : ''}';

      await ref.read(cartBookingsRepositoryProvider).createBooking({
        'userId': session.userId,
        'providerId': widget.provider.id,
        'serviceId': null,
        'userName': _patientNameCtrl.text.trim(),
        'serviceName': finalServiceName,
        'providerName': widget.provider.name,
        'price': 0,
        'details': detailsStr,
        'items': const [],
        'appointmentDate': fullDate,
        'appointmentType': 'medical',
      });

      if (!mounted) return;
      setState(() => _step = 2);
      AppToast.success('تم إرسال طلب الحجز الطبي بنجاح ✅');
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('حدث خطأ في إنشاء الحجز');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final availableDates = _availability.availableDates;
    final timesForDate = _selectedDate.isNotEmpty
        ? _availability.availableTimesForDate(_selectedDate)
        : const <String>[];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
                  Text('تم إرسال طلب الحجز!', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'سيتم تأكيد الموعد من عيادة ${widget.provider.name} وإشعارك فوراً.',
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
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: const Icon(
                          LucideIcons.stethoscope,
                          color: Color(0xFF0891B2),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'حجز موعد طبي - ${widget.provider.name}',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (widget.serviceName != null &&
                      widget.serviceName!.trim().isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        '👨‍⚕️ الخدمة المطلوبة: ${widget.serviceName}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: const Color(0xFF0E7490),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else
                    AppTextField(
                      controller: _customServiceCtrl,
                      label: 'الخدمة المطلوبة *',
                      hintText: 'مثال: كشف، استشارة، تمريض منزلي...',
                      prefixIcon: LucideIcons.fileText,
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _patientNameCtrl,
                    label: 'اسم المريض *',
                    hintText: 'الاسم الثلاثي',
                    prefixIcon: LucideIcons.user,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _phoneCtrl,
                    label: 'رقم الهاتف *',
                    hintText: '01xxxxxxxxx',
                    prefixIcon: LucideIcons.phone,
                    keyboardType: TextInputType.phone,
                    forceLtr: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (availableDates.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue:
                          _selectedDate.isEmpty ? null : _selectedDate,
                      decoration: const InputDecoration(
                        labelText: 'تاريخ الموعد (المتاح) *',
                        prefixIcon: Icon(LucideIcons.calendar),
                      ),
                      hint: const Text('اختر اليوم'),
                      items: availableDates
                          .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedDate = val;
                            _selectedTime = '';
                          });
                        }
                      },
                    ),
                    if (_selectedDate.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        initialValue:
                            _selectedTime.isEmpty ? null : _selectedTime,
                        decoration: const InputDecoration(
                          labelText: 'وقت الموعد *',
                          prefixIcon: Icon(LucideIcons.clock),
                        ),
                        hint: const Text('اختر الوقت'),
                        items: timesForDate
                            .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedTime = val);
                        },
                      ),
                    ],
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(LucideIcons.calendar, size: 17),
                            label: Text(
                              _selectedDate.isEmpty
                                  ? 'تاريخ الموعد *'
                                  : _selectedDate,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickTime,
                            icon: const Icon(LucideIcons.clock, size: 17),
                            label: Text(
                              _selectedTime.isEmpty
                                  ? 'الوقت المقترح *'
                                  : _selectedTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'الدكتور لم يحدد مواعيد مسبقة، سيتم تأكيد الموعد معه.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textMuted,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _notesCtrl,
                    label: 'ملاحظات للطبيب (اختياري)',
                    hintText: 'وصف الحالة، أدوية يتم تناولها...',
                    maxLines: 2,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    label: 'تأكيد الحجز الطبي',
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
