import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../../explore/data/providers_repository.dart';
import '../../../explore/domain/discovery_models.dart';
import '../../../explore/presentation/discovery_providers.dart';

/// Bottom sheet modal for requesting extra courier services:
/// Utility card recharge (electricity/water/gas), passenger ride, or parcel delivery.
/// Matches `src/components/services/ExtraServiceModal.tsx`.
class ExtraServiceModal extends ConsumerStatefulWidget {
  const ExtraServiceModal({
    super.key,
    this.initialCategory = ExtraServiceType.utility,
  });

  final ExtraServiceType initialCategory;

  static Future<void> show(
    BuildContext context, {
    ExtraServiceType initialCategory = ExtraServiceType.utility,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ExtraServiceModal(initialCategory: initialCategory),
    );
  }

  @override
  ConsumerState<ExtraServiceModal> createState() => _ExtraServiceModalState();
}

class _ExtraServiceModalState extends ConsumerState<ExtraServiceModal> {
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _customAmountCtrl = TextEditingController();

  late ExtraServiceType _serviceType;
  UtilityType _utilityType = UtilityType.electricity;
  bool _amountSpecified = true;
  int? _presetAmount = 100; // null means custom amount
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _serviceType = widget.initialCategory;
    final phone = ref.read(authSessionProvider).phone;
    if (phone != null && phone.trim().isNotEmpty) {
      _phoneCtrl.text = phone.trim();
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    _customAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      ref.read(pendingExtraServiceProvider.notifier).setPending(_serviceType);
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

    final address = _addressCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (address.isEmpty) {
      AppToast.error('يرجى إدخال عنوان الخدمة بالتفصيل');
      return;
    }
    if (phone.length < 10) {
      AppToast.error('يرجى إدخال رقم تليفون صحيح للتواصل');
      return;
    }

    double? chargeAmount;
    if (_serviceType == ExtraServiceType.utility && _amountSpecified) {
      if (_presetAmount != null) {
        chargeAmount = _presetAmount!.toDouble();
      } else {
        final parsed = double.tryParse(_customAmountCtrl.text.trim());
        if (parsed == null || parsed <= 0) {
          AppToast.error('يرجى إدخال مبلغ شحن صحيح');
          return;
        }
        chargeAmount = parsed;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final payload = ExtraServiceOrderPayload(
        customerName: session.name ?? 'عميل قريبلك',
        customerPhone: phone,
        customerId: session.userId,
        deliveryAddress: address,
        serviceType: _serviceType,
        utilityType: _utilityType,
        amountSpecified: _amountSpecified,
        chargeAmount: chargeAmount,
        notes: _notesCtrl.text.trim(),
      );

      final message = await ref
          .read(providersRepositoryProvider)
          .submitExtraServiceOrder(payload);

      if (!mounted) return;
      AppToast.success(message);
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) {
        AppToast.error('حدث خطأ أثناء إرسال الطلب، يرجى المحاولة مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);
    final needsLogin = !session.isAuthenticated || session.isGuest;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xl + bottomInset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  'خدمات إضافية',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.x, size: 20),
              ),
            ],
          ),
          Text('طلب مندوب خدمة', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'حدد نوع الخدمة والعنوان ليصلك مندوب قريبلك في أسرع وقت',
            style: theme.textTheme.bodySmall?.copyWith(
              color: qTheme.textSecondary,
            ),
          ),
          if (needsLogin) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: AppColors.info.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.shieldCheck,
                    color: AppColors.info,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'سجّل دخولك أولاً لتأكيد إرسال الطلب ومتابعة المندوب لحظة بلحظة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),

          // 3 Service Type Selector Cards
          Row(
            children: [
              Expanded(
                child: _ServiceTypeTile(
                  icon: LucideIcons.zap,
                  label: 'شحن كروت',
                  accent: AppColors.warning,
                  selected: _serviceType == ExtraServiceType.utility,
                  onTap: () =>
                      setState(() => _serviceType = ExtraServiceType.utility),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _ServiceTypeTile(
                  icon: LucideIcons.car,
                  label: 'توصيلة مشوار',
                  accent: AppColors.info,
                  selected: _serviceType == ExtraServiceType.ride,
                  onTap: () =>
                      setState(() => _serviceType = ExtraServiceType.ride),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _ServiceTypeTile(
                  icon: LucideIcons.package,
                  label: 'توصيل طرد',
                  accent: AppColors.success,
                  selected: _serviceType == ExtraServiceType.parcel,
                  onTap: () =>
                      setState(() => _serviceType = ExtraServiceType.parcel),
                ),
              ),
            ],
          ),

          // Utility Sub-Options
          if (_serviceType == ExtraServiceType.utility) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: qTheme.elevatedSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: qTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'نوع الكارت المراد شحنه',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: UtilityType.values.map((u) {
                      final isSelected = _utilityType == u;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusSm,
                            ),
                            onTap: () => setState(() => _utilityType = u),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.cardColor,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                                border: Border.all(
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : qTheme.cardBorder,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                u.chipLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isSelected
                                      ? Colors.white
                                      : theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.coins,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'مبلغ الشحن',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _ModeToggleChip(
                            label: 'تحديد مبلغ',
                            selected: _amountSpecified,
                            onTap: () =>
                                setState(() => _amountSpecified = true),
                          ),
                          const SizedBox(width: 6),
                          _ModeToggleChip(
                            label: 'بدون مبلغ محدد',
                            selected: !_amountSpecified,
                            onTap: () =>
                                setState(() => _amountSpecified = false),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_amountSpecified) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final amt in const [50, 100, 200])
                          ChoiceChip(
                            label: Text('$amt ج.م'),
                            selected: _presetAmount == amt,
                            onSelected: (_) =>
                                setState(() => _presetAmount = amt),
                          ),
                        ChoiceChip(
                          label: const Text('مبلغ آخر'),
                          selected: _presetAmount == null,
                          onSelected: (_) =>
                              setState(() => _presetAmount = null),
                        ),
                      ],
                    ),
                    if (_presetAmount == null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      AppTextField(
                        controller: _customAmountCtrl,
                        hintText: 'أدخل المبلغ (ج.م)',
                        keyboardType: TextInputType.number,
                        forceLtr: true,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.md),
          AppTextField(
            controller: _addressCtrl,
            label: 'العنوان بالتفصيل',
            hintText: 'مثال: الحي الثاني - مجاورة 3 - عمارة 12 - شقة 4',
            prefixIcon: LucideIcons.mapPin,
            maxLines: 2,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _phoneCtrl,
            label: 'رقم التليفون للتواصل',
            hintText: '01012345678',
            prefixIcon: LucideIcons.phone,
            keyboardType: TextInputType.phone,
            forceLtr: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _notesCtrl,
            label: 'ملاحظات إضافية (اختياري)',
            hintText: 'أوقات التواجد أو أي تعليمات للمندوب...',
            prefixIcon: LucideIcons.fileText,
            maxLines: 2,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(
            label: needsLogin ? 'تسجيل الدخول لإتمام الطلب' : 'إرسال الطلب الآن',
            icon: needsLogin ? LucideIcons.logIn : LucideIcons.send,
            isLoading: _isSubmitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _ServiceTypeTile extends StatelessWidget {
  const _ServiceTypeTile({
    required this.icon,
    required this.label,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.sm,
          horizontal: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : theme.cardColor,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: selected ? accent : qTheme.cardBorder,
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: accent, size: 22),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: selected ? accent : theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  const _ModeToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: selected ? theme.colorScheme.primary : qTheme.textMuted,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
