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

/// Maintenance & craftsman appointment modal matching
/// `src/components/features/maintenance-booking-modal.tsx`.
class MaintenanceBookingModal extends ConsumerStatefulWidget {
  const MaintenanceBookingModal({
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
      builder: (_) => MaintenanceBookingModal(
        provider: provider,
        serviceName: serviceName,
      ),
    );
  }

  @override
  ConsumerState<MaintenanceBookingModal> createState() =>
      _MaintenanceBookingModalState();
}

class _MaintenanceBookingModalState
    extends ConsumerState<MaintenanceBookingModal> {
  final _customServiceCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late ParsedAvailability _availability;
  String _area = kNewAssiutAreas.first;
  String _selectedDate = '';
  String _selectedTime = '';
  int _step = 1;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _availability = parseProviderAvailability(widget.provider.services);
    final phone = ref.read(authSessionProvider).phone;
    if (phone != null && phone.trim().isNotEmpty) {
      _phoneCtrl.text = phone.trim();
    }
  }

  @override
  void dispose() {
    _customServiceCtrl.dispose();
    _addressCtrl.dispose();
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
      AppToast.error('يرجى تحديد نوع الخدمة المطلوبة');
      return;
    }
    if (_addressCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().length < 10 ||
        _selectedDate.isEmpty ||
        _selectedTime.isEmpty) {
      AppToast.error('يرجى ملء جميع الحقول المطلوبة وتحديد التاريخ والوقت');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final finalServiceName = isCustom
          ? 'طلب صيانة مخصص: ${_customServiceCtrl.text.trim()}'
          : widget.serviceName!;
      final normalizedTime =
          _selectedTime.length == 5 ? '$_selectedTime:00' : _selectedTime;
      final fullDate = DateTime.tryParse('${_selectedDate}T$normalizedTime')
              ?.toUtc()
              .toIso8601String() ??
          '${_selectedDate}T${normalizedTime}Z';
      final notes = _notesCtrl.text.trim();
      final detailsStr =
          'المنطقة: $_area | العنوان: ${_addressCtrl.text.trim()} | الهاتف: ${_phoneCtrl.text.trim()} | الموعد: $_selectedDate $_selectedTime${notes.isNotEmpty ? ' | ملاحظات: $notes' : ''}';

      await ref.read(cartBookingsRepositoryProvider).createBooking({
        'userId': session.userId,
        'providerId': widget.provider.id,
        'serviceId': null,
        'userName': session.name ?? 'عميل قريبلك',
        'serviceName': finalServiceName,
        'providerName': widget.provider.name,
        'price': 0,
        'details': detailsStr,
        'items': const [],
        'appointmentDate': fullDate,
        'appointmentType': 'maintenance',
      });

      if (!mounted) return;
      setState(() => _step = 2);
      AppToast.success('تم إرسال طلب الصيانة بنجاح ✅');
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
                  Text('تم إرسال طلبك!', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'سيقوم ${widget.provider.name} بمراجعة طلبك وتأكيد أو تعديل الموعد خلال دقائق.',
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
                          color: AppColors.info.withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: const Icon(
                          LucideIcons.wrench,
                          color: AppColors.info,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'حجز موعد - ${widget.provider.name}',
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
                        color: AppColors.info.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(
                          color: AppColors.info.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        '🔧 الخدمة المطلوبة: ${widget.serviceName}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppColors.infoDarkText,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else
                    AppTextField(
                      controller: _customServiceCtrl,
                      label: 'نوع الخدمة المطلوبة *',
                      hintText: 'مثال: تصليح تكييف، صيانة غسالة...',
                      prefixIcon: LucideIcons.fileText,
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: _area,
                    decoration: const InputDecoration(
                      labelText: 'المنطقة',
                      prefixIcon: Icon(LucideIcons.mapPin),
                    ),
                    items: kNewAssiutAreas
                        .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _area = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _addressCtrl,
                    label: 'العنوان بالتفصيل *',
                    hintText: 'اسم الشارع، رقم العمارة، الشقة...',
                    prefixIcon: LucideIcons.mapPin,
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
                          .map(
                            (d) => DropdownMenuItem(value: d, child: Text(d)),
                          )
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
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedTime = val);
                        },
                      ),
                    ],
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(LucideIcons.calendar, size: 17),
                            label: Text(
                              _selectedDate.isEmpty
                                  ? 'اختر التاريخ *'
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
                                  ? 'اختر الوقت *'
                                  : _selectedTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _notesCtrl,
                    label: 'ملاحظات إضافية (اختياري)',
                    hintText: 'وصف المشكلة أو أي ملاحظات خاصة...',
                    maxLines: 2,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    label: 'تأكيد الموعد',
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
