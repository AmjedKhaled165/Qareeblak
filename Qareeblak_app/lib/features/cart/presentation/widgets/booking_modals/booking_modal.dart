import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../../../explore/domain/category_utils.dart';
import '../../../../explore/domain/discovery_models.dart';
import '../../../data/cart_bookings_repository.dart';
import '../../../domain/availability_parser.dart';
import '../../../domain/cart_models.dart';
import '../../../presentation/cart_provider.dart';

/// General / Restaurant / Grocery direct booking modal matching
/// `src/components/features/booking-modal.tsx`.
class BookingModal extends ConsumerStatefulWidget {
  const BookingModal({
    super.key,
    required this.provider,
    this.initialService,
  });

  final ProviderModel provider;
  final ServiceItemModel? initialService;

  static Future<void> show(
    BuildContext context, {
    required ProviderModel provider,
    ServiceItemModel? service,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => BookingModal(
        provider: provider,
        initialService: service,
      ),
    );
  }

  @override
  ConsumerState<BookingModal> createState() => _BookingModalState();
}

class _BookingModalState extends ConsumerState<BookingModal> {
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _customTypeCtrl = TextEditingController();

  final Map<String, int> _quantities = <String, int>{};
  String _selectedArea = kNewAssiutAreas.first;
  String? _selectedServiceType;
  int _step = 1;
  bool _isSubmitting = false;

  bool get _isOrderCategory =>
      isRestaurantProvider(widget.provider.category) ||
      isGroceryProvider(widget.provider.category) ||
      isPharmacyProvider(widget.provider.category);

  List<ServiceItemModel> get _visibleServices => widget.provider.services
      .where((s) => s.name != '__AVAILABILITY__')
      .toList();

  @override
  void initState() {
    super.initState();
    final phone = ref.read(authSessionProvider).phone;
    if (phone != null && phone.trim().isNotEmpty) {
      _phoneCtrl.text = phone.trim();
    }
    if (widget.initialService != null) {
      _quantities[widget.initialService!.id] = 1;
      _selectedServiceType = widget.initialService!.name;
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    _customTypeCtrl.dispose();
    super.dispose();
  }

  void _addSelectedItemsToCartAndClose() {
    final notifier = ref.read(cartProvider.notifier);
    var addedCount = 0;

    if (_isOrderCategory) {
      for (final service in _visibleServices) {
        final qty = _quantities[service.id] ?? 0;
        if (qty > 0) {
          notifier.addItem(
            CartItemModel(
              id: service.id,
              providerId: widget.provider.id,
              providerName: widget.provider.name,
              name: service.name,
              price: service.price,
              quantity: qty,
              image: service.image,
              offer: service.offer,
            ),
          );
          addedCount++;
        }
      }
      if (addedCount == 0) {
        AppToast.error('يرجى اختيار صنف واحد على الأقل');
        return;
      }
      AppToast.success('تمت إضافة الأصناف إلى السلة');
      Navigator.of(context).pop();
    } else {
      _submitDirectBooking();
    }
  }

  Future<void> _submitDirectBooking() async {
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

    final serviceTitle = (_selectedServiceType?.trim().isNotEmpty == true)
        ? _selectedServiceType!.trim()
        : (_customTypeCtrl.text.trim().isNotEmpty
            ? _customTypeCtrl.text.trim()
            : 'طلب خدمة من ${widget.provider.name}');

    final address = _addressCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (address.isEmpty || phone.length < 10) {
      AppToast.error('يرجى إدخال العنوان ورقم الهاتف الصحيح');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(cartBookingsRepositoryProvider).createBooking({
        'userId': session.userId,
        'providerId': widget.provider.id,
        'serviceId': widget.initialService != null
            ? int.tryParse(widget.initialService!.id)
            : null,
        'userName': session.name ?? 'عميل قريبلك',
        'serviceName': serviceTitle,
        'providerName': widget.provider.name,
        'price': widget.initialService?.effectivePrice ?? 0,
        'details':
            'المنطقة: $_selectedArea | العنوان: $address | الهاتف: $phone${_notesCtrl.text.trim().isNotEmpty ? ' | ملاحظات: ${_notesCtrl.text.trim()}' : ''}',
        'items': const [],
        'appointmentType': 'immediate',
      });
      if (!mounted) return;
      setState(() => _step = 2);
      AppToast.success('تم إرسال الطلب بنجاح ✅');
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('حدث خطأ أثناء إرسال الطلب');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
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
                  Text('تم إرسال طلبك بنجاح!', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'تم استلام طلبك لدى ${widget.provider.name} وسيتم التواصل معك قريباً.',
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
                      Icon(
                        _isOrderCategory
                            ? LucideIcons.utensils
                            : LucideIcons.shoppingBag,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          _isOrderCategory
                              ? 'قائمة ${widget.provider.name}'
                              : 'طلب خدمة من ${widget.provider.name}',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_isOrderCategory) ...[
                    if (_visibleServices.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          'لا توجد أصناف متاحة حالياً',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      )
                    else
                      for (final service in _visibleServices) ...[
                        Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: ListTile(
                            title: Text(service.name),
                            subtitle: Text(
                              '${service.effectivePrice.toStringAsFixed(0)} ج.م',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.secondary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    final current = _quantities[service.id] ?? 0;
                                    if (current > 0) {
                                      setState(
                                        () =>
                                            _quantities[service.id] = current - 1,
                                      );
                                    }
                                  },
                                  icon: const Icon(LucideIcons.minus, size: 16),
                                ),
                                Text(
                                  '${_quantities[service.id] ?? 0}',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    final current = _quantities[service.id] ?? 0;
                                    setState(
                                      () => _quantities[service.id] = current + 1,
                                    );
                                  },
                                  icon: const Icon(LucideIcons.plus, size: 16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: 'إضافة المختار إلى السلة',
                      icon: LucideIcons.shoppingCart,
                      onPressed: _addSelectedItemsToCartAndClose,
                    ),
                  ] else ...[
                    Text(
                      'اختر نوع الخدمة',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final label in (_visibleServices.isNotEmpty
                            ? _visibleServices.map((s) => s.name).toList()
                            : const [
                                'طلب خدمة سريعة',
                                'معاينة وتنفيذ',
                                'خدمة مخصصة',
                              ]))
                          ChoiceChip(
                            label: Text(label),
                            selected: _selectedServiceType == label,
                            onSelected: (_) =>
                                setState(() => _selectedServiceType = label),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedArea,
                      decoration: const InputDecoration(
                        labelText: 'المنطقة',
                        prefixIcon: Icon(LucideIcons.mapPin),
                      ),
                      items: kNewAssiutAreas
                          .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedArea = v);
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _addressCtrl,
                      label: 'العنوان بالتفصيل',
                      hintText: 'اسم الشارع، رقم العمارة، الشقة...',
                      prefixIcon: LucideIcons.mapPin,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _phoneCtrl,
                      label: 'رقم الهاتف',
                      hintText: '01xxxxxxxxx',
                      prefixIcon: LucideIcons.phone,
                      keyboardType: TextInputType.phone,
                      forceLtr: true,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _notesCtrl,
                      label: 'ملاحظات إضافية (اختياري)',
                      hintText: 'أي تفاصيل أخرى...',
                      maxLines: 2,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: 'تأكيد وإرسال الطلب',
                      icon: LucideIcons.send,
                      isLoading: _isSubmitting,
                      onPressed: _submitDirectBooking,
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
