import 'dart:async';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/services.dart';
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
import '../../../../core/widgets/app_smart_image.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../../explore/presentation/discovery_providers.dart';
import '../../../wheel/domain/wheel_models.dart';
import '../../../wheel/presentation/wheel_providers.dart';
import '../../domain/availability_parser.dart';
import '../../domain/cart_models.dart';
import '../cart_provider.dart';

/// Global Cart & InfoCart bottom sheet matching `src/components/features/cart-modal.tsx`:
/// - Standard 2-step checkout (Review grouped items -> Address + Wheel Prize selector -> Success)
/// - InfoCart mode when appending items to an active delivery order (`activeAddToOrderIdProvider`)
class CartModal extends ConsumerStatefulWidget {
  const CartModal({
    super.key,
    this.autoRedirectDelay = const Duration(seconds: 3),
  });

  final Duration autoRedirectDelay;

  static Future<void> show(
    BuildContext context, {
    Duration autoRedirectDelay = const Duration(seconds: 3),
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CartModal(autoRedirectDelay: autoRedirectDelay),
    );
  }

  @override
  ConsumerState<CartModal> createState() => _CartModalState();
}

class _CartModalState extends ConsumerState<CartModal> {
  final _detailsCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _confettiCtrl = ConfettiController(duration: const Duration(seconds: 3));

  Timer? _redirectTimer;
  int _redirectSecondsLeft = 0;
  bool _autoRedirectCancelled = false;

  String _selectedArea = kNewAssiutAreas.first;
  int _step = 1; // 1 = Review, 2 = Address & Prizes, 3 = Success
  WheelPrizeModel? _selectedPrize;
  CheckoutResult? _checkoutResult;

  @override
  void initState() {
    super.initState();
    final phone = ref.read(authSessionProvider).phone;
    if (phone != null && phone.trim().isNotEmpty) {
      _phoneCtrl.text = phone.trim();
    }
  }

  @override
  void dispose() {
    _redirectTimer?.cancel();
    _detailsCtrl.dispose();
    _phoneCtrl.dispose();
    _confettiCtrl.dispose();
    super.dispose();
  }

  void _startAutoRedirect(CheckoutResult result) {
    _redirectTimer?.cancel();
    final secs = widget.autoRedirectDelay.inSeconds;
    if (secs <= 0) return;

    _autoRedirectCancelled = false;
    _redirectSecondsLeft = secs;
    _redirectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_redirectSecondsLeft <= 1) {
        timer.cancel();
        _redirectTimer = null;
        _navigateToTrack(result.primaryTrackId);
      } else {
        setState(() => _redirectSecondsLeft -= 1);
      }
    });
  }

  void _cancelAutoRedirect() {
    _redirectTimer?.cancel();
    _redirectTimer = null;
    if (mounted) {
      setState(() => _autoRedirectCancelled = true);
    }
  }

  void _navigateToTrack(String? trackId) {
    _redirectTimer?.cancel();
    _redirectTimer = null;
    if (!mounted) return;
    final router = GoRouter.of(context);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    if (trackId != null && trackId.isNotEmpty) {
      router.push('/track/${Uri.encodeComponent(trackId)}');
    } else {
      router.go(AppRoutes.track);
    }
  }

  Future<void> _submitInfoCart(String orderId) async {
    try {
      final ok = await ref.read(cartProvider.notifier).submitInfoCart(orderId);
      if (!mounted) return;
      if (ok) {
        ref.read(activeAddToOrderIdProvider.notifier).clear();
        AppToast.success('تم إرسال المنتجات المضافة للطلب #$orderId بنجاح');
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.push('/track/${Uri.encodeComponent(orderId)}');
      } else {
        AppToast.error('تعذر إرسال المنتجات الإضافية للطلب');
      }
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('فشل في رفع الطلبات الإضافية');
    }
  }

  Future<void> _submitCheckout() async {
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

    final details = _detailsCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (details.isEmpty || phone.length < 10) {
      AppToast.error('يرجى إكمال بيانات العنوان التفصيلي ورقم الهاتف الصحيح');
      return;
    }

    try {
      final result = await ref.read(cartProvider.notifier).checkout(
            area: _selectedArea,
            details: details,
            phone: phone,
            userPrizeId: _selectedPrize?.userPrizeId,
          );
      if (!mounted) return;
      setState(() {
        _checkoutResult = result;
        _step = 3;
      });
      _confettiCtrl.play();
      _startAutoRedirect(result);
      AppToast.success('تم تسجيل طلبك بنجاح! 🎉');
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) {
        AppToast.error('حدث خطأ أثناء إتمام الطلب، يرجى المحاولة مرة أخرى');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeOrderId = ref.watch(activeAddToOrderIdProvider);
    final cartState = ref.watch(cartProvider);

    if (activeOrderId != null &&
        activeOrderId.isNotEmpty &&
        cartState.infoCartItemsFor(activeOrderId).isNotEmpty &&
        _step != 3) {
      return _buildInfoCartView(context, activeOrderId, cartState);
    }

    if (_step == 3 && _checkoutResult != null) {
      return _buildSuccessView(context, _checkoutResult!);
    }

    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.shoppingCart,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('سلة المشتريات', style: theme.textTheme.titleLarge),
                        Text(
                          'لديك ${cartState.totalItemCount} منتج في السلة',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_step == 2)
                    TextButton.icon(
                      onPressed: () => setState(() => _step = 1),
                      icon: const Icon(LucideIcons.arrowRight, size: 16),
                      label: const Text('السلة'),
                    ),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: qTheme.cardBorder),

            if (cartState.items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: AppEmptyState(
                  title: 'السلة فارغة',
                  message: 'لم تقم بإضافة أي منتجات للسلة بعد.',
                  icon: LucideIcons.shoppingCart,
                  actionLabel: 'تصفح الخدمات',
                  onAction: () => Navigator.of(context).pop(),
                ),
              )
            else ...[
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: _step == 1
                      ? _buildStep1Review(context, cartState)
                      : _buildStep2AddressAndPrizes(context, cartState),
                ),
              ),
              _buildFooter(context, cartState),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStep1Review(BuildContext context, CartState cartState) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final notifier = ref.read(cartProvider.notifier);
    final grouped = cartState.groupedByProvider;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Icon(LucideIcons.package, size: 16, color: qTheme.textMuted),
                const SizedBox(width: 6),
                Text(
                  entry.value.first.providerName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: qTheme.textSecondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          for (final item in entry.value)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    AppSmartImage(
                      imageUrl: item.image,
                      width: 60,
                      height: 60,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      fallback: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: qTheme.elevatedSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: Icon(
                          LucideIcons.package,
                          color: qTheme.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${item.effectiveUnitPrice.toStringAsFixed(0)} ج.م',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (item.hasActiveDiscount)
                                Text(
                                  '${item.price.toStringAsFixed(0)} ج.م',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: qTheme.textMuted,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                            ],
                          ),
                          if (item.freeQuantity > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.success
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                ),
                                child: Text(
                                  '+ ${item.freeQuantity} هدية مجاناً',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.successDarkText,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: qTheme.elevatedSurface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(color: qTheme.cardBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    notifier.decrement(item.providerId, item.id),
                                icon: const Icon(LucideIcons.minus, size: 15),
                              ),
                              Text(
                                '${item.quantity}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    notifier.increment(item.providerId, item.id),
                                icon: const Icon(LucideIcons.plus, size: 15),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'حذف',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              notifier.removeItem(item.providerId, item.id),
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: 16,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildStep2AddressAndPrizes(
    BuildContext context,
    CartState cartState,
  ) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final prizesAsync = ref.watch(myPrizesProvider);
    final allPrizes = prizesAsync.value ?? const <WheelPrizeModel>[];
    final applicablePrizes = allPrizes
        .where((p) => !p.isUsed && p.isApplicableTo(cartState.providerIds))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'أين تريد استلام الطلبات؟',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'حدد موقعك بدقة لضمان سرعة التوصيل داخل أسيوط الجديدة',
          style: theme.textTheme.bodySmall?.copyWith(color: qTheme.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'المنطقة',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        DropdownButtonFormField<String>(
          initialValue: _selectedArea,
          decoration: const InputDecoration(prefixIcon: Icon(LucideIcons.mapPin)),
          items: kNewAssiutAreas
              .map((area) => DropdownMenuItem(value: area, child: Text(area)))
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedArea = val);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _detailsCtrl,
          label: 'العنوان بالتفصيل',
          hintText: 'اسم الشارع، رقم العمارة، رقم الشقة...',
          prefixIcon: LucideIcons.mapPin,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _phoneCtrl,
          label: 'رقم الهاتف للتواصل',
          hintText: '01xxxxxxxxx',
          prefixIcon: LucideIcons.phone,
          keyboardType: TextInputType.phone,
          forceLtr: true,
        ),
        if (applicablePrizes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              const Icon(LucideIcons.gift, color: AppColors.secondary, size: 18),
              const SizedBox(width: 6),
              Text(
                'لديك جوائز متوافقة مع طلبك!',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final prize in applicablePrizes)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                side: BorderSide(
                  color: _selectedPrize?.userPrizeId == prize.userPrizeId
                      ? AppColors.secondary
                      : qTheme.cardBorder,
                  width: _selectedPrize?.userPrizeId == prize.userPrizeId
                      ? 1.8
                      : 1.0,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                onTap: () {
                  setState(() {
                    if (_selectedPrize?.userPrizeId == prize.userPrizeId) {
                      _selectedPrize = null;
                    } else {
                      _selectedPrize = prize;
                    }
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: prize.color,
                        child: const Icon(
                          LucideIcons.gift,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prize.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              prize.providerId != null
                                  ? 'خاص بمتجر محدد • ${prize.arabicDescription}'
                                  : prize.arabicDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: qTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _selectedPrize?.userPrizeId == prize.userPrizeId
                            ? LucideIcons.circleCheck
                            : LucideIcons.circle,
                        color: _selectedPrize?.userPrizeId == prize.userPrizeId
                            ? AppColors.secondary
                            : qTheme.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildFooter(BuildContext context, CartState cartState) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    double discount = 0.0;
    if (_selectedPrize != null &&
        _selectedPrize!.isApplicableTo(cartState.providerIds)) {
      final providerSubtotal = _selectedPrize!.providerId != null
          ? cartState.totalPriceForProvider(_selectedPrize!.providerId!)
          : cartState.totalAmount;
      discount = _selectedPrize!.computeDiscount(
        totalAmount: cartState.totalAmount,
        providerAmount: providerSubtotal,
      );
    }
    final netTotal = math.max(0.0, cartState.totalAmount - discount);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.cardColor,
        border: Border(top: BorderSide(color: qTheme.cardBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  discount > 0 ? 'الإجمالي بعد الخصم' : 'الإجمالي',
                  style: theme.textTheme.titleMedium,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${netTotal.toStringAsFixed(0)} ج.م',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (discount > 0)
                      Text(
                        'خصم العجلة: -${discount.toStringAsFixed(0)} ج.م',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.successDarkText,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_step == 1)
              AppPrimaryButton(
                label: 'متابعة للتوصيل',
                icon: LucideIcons.arrowLeft,
                onPressed: () => setState(() => _step = 2),
              )
            else
              AppPrimaryButton(
                label: 'تأكيد وإرسال الطلب',
                icon: LucideIcons.circleCheck,
                isLoading: cartState.isSubmitting,
                onPressed: _submitCheckout,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCartView(
    BuildContext context,
    String orderId,
    CartState cartState,
  ) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final items = cartState.infoCartItemsFor(orderId);
    final notifier = ref.read(cartProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.shoppingBag, color: AppColors.success),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'إضافة عناصر للطلب #$orderId',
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
          for (var i = 0; i < items.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: ListTile(
                title: Text(items[i].name),
                subtitle: Text(
                  '${items[i].quantity} × ${items[i].price.toStringAsFixed(0)} ج.م',
                ),
                trailing: IconButton(
                  icon: const Icon(LucideIcons.trash2, color: AppColors.error),
                  onPressed: () => notifier.removeFromInfoCart(orderId, i),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('إجمالي الإضافة', style: theme.textTheme.titleMedium),
              Text(
                '${cartState.infoCartTotalFor(orderId).toStringAsFixed(0)} ج.م',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: AppColors.success,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppPrimaryButton(
            label: 'تأكيد وإضافة للطلب #$orderId',
            icon: LucideIcons.circleCheck,
            isLoading: cartState.isSubmitting,
            onPressed: () => _submitInfoCart(orderId),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'سيتم تحديث الطلب الحالي مباشرة وإرسال إشعار للمتجر والمندوب.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: qTheme.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(BuildContext context, CheckoutResult result) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final trackId = result.primaryTrackId;

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.circleCheck,
                  color: AppColors.success,
                  size: 40,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'تم إرسال طلبك بنجاح! 🎉',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'يمكنك الآن متابعة حالة التحضير والمندوب لحظة بلحظة.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: qTheme.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              if (result.trackingCode != null &&
                  result.trackingCode!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: qTheme.elevatedSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('كود التتبع: ', style: theme.textTheme.bodySmall),
                      Text(
                        result.trackingCode!,
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        tooltip: 'نسخ الكود',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: result.trackingCode!),
                          );
                          AppToast.success('تم نسخ كود التتبع');
                        },
                        icon: const Icon(LucideIcons.copy, size: 16),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: 'تتبع الطلب الآن',
                icon: LucideIcons.package,
                onPressed: () => _navigateToTrack(trackId),
              ),
              if (!_autoRedirectCancelled && _redirectSecondsLeft > 0) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'سيتم تحويلك لصفحة التتبع خلال $_redirectSecondsLeft ثوانٍ...',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: qTheme.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton(
                  onPressed: _cancelAutoRedirect,
                  child: const Text('إلغاء التحويل التلقائي'),
                ),
              ],
            ],
          ),
        ),
        ConfettiWidget(
          confettiController: _confettiCtrl,
          blastDirectionality: BlastDirectionality.explosive,
          shouldLoop: false,
          colors: const [
            AppColors.primaryLight,
            AppColors.violet,
            AppColors.highlightDark,
            AppColors.success,
          ],
        ),
      ],
    );
  }
}
