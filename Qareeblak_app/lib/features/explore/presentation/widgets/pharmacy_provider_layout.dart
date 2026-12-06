import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_smart_image.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../cart/presentation/cart_provider.dart';
import '../../../cart/presentation/widgets/cart_modal.dart';
import '../../domain/category_utils.dart';
import '../../domain/discovery_models.dart';
import '../phase3b_hooks.dart';

/// Specialized Pharmacy & Medical/Car Service storefront matching
/// `src/components/providers/PharmacyProviderLayout.tsx`.
class PharmacyProviderLayout extends ConsumerStatefulWidget {
  const PharmacyProviderLayout({
    super.key,
    required this.provider,
    this.addToOrderId,
  });

  final ProviderModel provider;
  final String? addToOrderId;

  @override
  ConsumerState<PharmacyProviderLayout> createState() =>
      _PharmacyProviderLayoutState();
}

class _PharmacyProviderLayoutState
    extends ConsumerState<PharmacyProviderLayout> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final cartState = ref.watch(cartProvider);
    final cartNotifier = ref.read(cartProvider.notifier);
    final actions = ref.read(storefrontActionsProvider);

    final provider = widget.provider;
    final isCar = isCarServiceProvider(provider.category);
    final normalizedQuery = normalizeArabicText(_searchQuery.trim());
    final filteredServices = provider.services.where((s) {
      if (s.name == '__AVAILABILITY__') return false;
      if (normalizedQuery.isEmpty) return true;
      return normalizeArabicText(s.name).contains(normalizedQuery) ||
          normalizeArabicText(s.description).contains(normalizedQuery);
    }).toList();

    final totalCartItems = cartState.totalCountForProvider(provider.id);
    final totalCartPrice = cartState.totalPriceForProvider(provider.id);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 210,
            pinned: true,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: Colors.black.withValues(alpha: 0.35),
                child: IconButton(
                  tooltip: 'رجوع',
                  icon: const Icon(LucideIcons.chevronRight, color: Colors.white),
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/');
                    }
                  },
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [
                          Color(0xFF059669),
                          Color(0xFF0D9488),
                          Color(0xFF0891B2),
                        ],
                      ),
                    ),
                  ),
                  if (provider.coverImage != null || provider.image != null)
                    Opacity(
                      opacity: 0.25,
                      child: AppSmartImage(
                        imageUrl: provider.coverImage ?? provider.image,
                        fit: BoxFit.cover,
                      ),
                    ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: AppSpacing.md,
                    end: AppSpacing.md,
                    bottom: AppSpacing.md,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: theme.cardColor,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg),
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: AppSmartImage(
                            imageUrl: provider.image,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg - 2),
                            fallback: Icon(
                              isCar ? LucideIcons.car : LucideIcons.pill,
                              color: AppColors.success,
                              size: 32,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                provider.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 10,
                                runSpacing: 4,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.star,
                                        size: 14,
                                        color: AppColors.highlightDark,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        provider.rating > 0
                                            ? provider.rating.toStringAsFixed(1)
                                            : 'جديد',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(color: Colors.white),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.mapPin,
                                        size: 14,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          provider.location,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Contact & Prescription Upload Hub Card
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.success.withValues(alpha: 0.12),
                      const Color(0xFF0D9488).withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.success, Color(0xFF0D9488)],
                            ),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                          ),
                          child: Icon(
                            isCar
                                ? LucideIcons.car
                                : LucideIcons.messageSquare,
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
                                isCar
                                    ? 'تواصل مع خدمة السيارات'
                                    : 'تواصل مع الصيدلية',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                isCar
                                    ? 'احجز ونش أو صيانة سيارتك أو استفسر عن التكلفة فوراً'
                                    : 'أرسل صورة الروشتة أو استفسر عن الأدوية والبدائل',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: provider.isOnline
                                    ? AppColors.success
                                    : qTheme.textMuted,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                provider.isOnline
                                    ? (isCar ? 'متاح الآن' : 'الصيدلي متصل الآن')
                                    : 'غير متصل حالياً',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: provider.isOnline
                                      ? AppColors.successDarkText
                                      : qTheme.textMuted,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (provider.phone != null &&
                            provider.phone!.trim().isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.phone,
                                size: 14,
                                color: qTheme.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  provider.phone!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.ltr,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: qTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.success,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 44),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                              ),
                            ),
                            onPressed: () => actions.openConsultationChat(
                              context,
                              provider,
                              isPharmacy: !isCar,
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.messageSquare, size: 17),
                                  SizedBox(width: 6),
                                  Text(
                                    'ابدأ المحادثة',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (!isCar) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.successDarkText,
                                side: const BorderSide(color: AppColors.success),
                                minimumSize: const Size(0, 44),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusMd,
                                  ),
                                ),
                              ),
                              onPressed: () => actions.openConsultationChat(
                                context,
                                provider,
                                isPharmacy: true,
                                openPrescriptionPicker: true,
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.camera, size: 17),
                                    SizedBox(width: 6),
                                    Text(
                                      'أرسل صورة الروشتة',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Product Search Input
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: AppSearchField(
                controller: _searchCtrl,
                hintText: isCar
                    ? 'ابحث عن خدمة صيانة أو ونش...'
                    : 'ابحث عن دواء أو منتج...',
                onChanged: (v) => setState(() => _searchQuery = v),
                onClear: _searchQuery.isEmpty
                    ? null
                    : () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),

          // Products Grid
          if (filteredServices.isEmpty)
            const SliverToBoxAdapter(
              child: AppEmptyState(
                title: 'لا توجد منتجات متاحة',
                message: 'تواصل مباشرة عبر الشات أو أرسل صورة الروشتة',
                icon: LucideIcons.pill,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              sliver: SliverGrid.builder(
                itemCount: filteredServices.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppSpacing.sm,
                  crossAxisSpacing: AppSpacing.sm,
                  mainAxisExtent: 280 +
                      (MediaQuery.textScalerOf(context)
                                  .scale(1.0)
                                  .clamp(1.0, 1.6) -
                              1.0) *
                          145,
                ),
                itemBuilder: (_, index) {
                  final service = filteredServices[index];
                  final qty = cartState.quantityFor(provider.id, service.id);

                  return Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 112,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              AppSmartImage(
                                imageUrl: service.image,
                                fit: BoxFit.cover,
                                fallback: Container(
                                  color: qTheme.elevatedSurface,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isCar ? LucideIcons.car : LucideIcons.pill,
                                    color: qTheme.textMuted,
                                    size: 32,
                                  ),
                                ),
                              ),
                              if (service.offer?.badgeLabel != null)
                                PositionedDirectional(
                                  top: 8,
                                  start: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: service.hasActiveDiscount
                                          ? AppColors.error
                                          : AppColors.success,
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      service.offer!.badgeLabel!,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  service.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Spacer(),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${service.effectivePrice.toStringAsFixed(0)} ج.م',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        color: AppColors.success,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    if (service.hasActiveDiscount)
                                      Text(
                                        '${service.price.toStringAsFixed(0)} ج.م',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: qTheme.textMuted,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                if (qty == 0)
                                  SizedBox(
                                    width: double.infinity,
                                    height: 36,
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.success,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusSm,
                                          ),
                                        ),
                                      ),
                                      onPressed: () {
                                        if (widget.addToOrderId != null) {
                                          actions.addToExistingOrder(
                                            context,
                                            widget.addToOrderId!,
                                            provider,
                                            service,
                                          );
                                        } else {
                                          actions.addToCart(
                                            context,
                                            provider,
                                            service,
                                          );
                                        }
                                      },
                                      icon: const Icon(LucideIcons.plus, size: 15),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'أضف للسلة',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: AppColors.success
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusSm,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => cartNotifier
                                              .decrement(provider.id, service.id),
                                          icon: const Icon(
                                            LucideIcons.minus,
                                            size: 16,
                                            color: AppColors.error,
                                          ),
                                        ),
                                        Text(
                                          '$qty',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            color: AppColors.successDarkText,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => cartNotifier
                                              .increment(provider.id, service.id),
                                          icon: const Icon(
                                            LucideIcons.plus,
                                            size: 16,
                                            color: AppColors.success,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
      bottomNavigationBar: totalCartItems > 0
          ? SafeArea(
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.md),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.success.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.shoppingCart, color: Colors.white),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '$totalCartItems منتج • الإجمالي: ${totalCartPrice.toStringAsFixed(0)} ج.م',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.successDarkText,
                      ),
                      onPressed: () => CartModal.show(context),
                      child: const Text(
                        'عرض السلة',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
