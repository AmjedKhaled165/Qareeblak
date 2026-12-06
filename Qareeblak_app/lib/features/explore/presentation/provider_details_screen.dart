import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_shimmer.dart';
import '../../../core/widgets/app_smart_image.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../cart/presentation/cart_provider.dart';
import '../../cart/presentation/widgets/booking_modals/playground_inline_booking.dart';
import '../../cart/presentation/widgets/cart_modal.dart';
import '../../home/presentation/widgets/add_to_order_banner.dart';
import '../data/providers_repository.dart';
import '../domain/category_utils.dart';
import '../domain/discovery_models.dart';
import 'discovery_providers.dart';
import 'phase3b_hooks.dart';
import 'widgets/pharmacy_provider_layout.dart';

enum _StorefrontTab { services, reviews }

/// Provider Details & Storefront screen (`/provider/:id`) matching
/// `src/app/provider/[id]/page.tsx`.
class ProviderDetailsScreen extends ConsumerStatefulWidget {
  const ProviderDetailsScreen({
    super.key,
    required this.providerId,
    this.addToOrderId,
  });

  final String providerId;
  final String? addToOrderId;

  @override
  ConsumerState<ProviderDetailsScreen> createState() =>
      _ProviderDetailsScreenState();
}

class _ProviderDetailsScreenState extends ConsumerState<ProviderDetailsScreen> {
  final _commentCtrl = TextEditingController();
  Timer? _refreshTimer;
  SocketService? _socket;
  _StorefrontTab _activeTab = _StorefrontTab.services;
  int _selectedRating = 5;
  bool _isSubmittingReview = false;

  @override
  void initState() {
    super.initState();
    _syncOrderParam();
    _attachLiveSync();
  }

  @override
  void didUpdateWidget(covariant ProviderDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.addToOrderId != widget.addToOrderId) {
      _syncOrderParam();
    }
  }

  void _syncOrderParam() {
    final incoming = widget.addToOrderId;
    if (incoming != null && incoming.trim().isNotEmpty) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(activeAddToOrderIdProvider.notifier).setOrderId(incoming);
      });
    }
  }

  void _attachLiveSync() {
    _socket = ref.read(socketServiceProvider);
    _socket?.on('services_updated', _onServicesUpdated);
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      ref.invalidate(providerDetailProvider(widget.providerId));
    });
  }

  void _onServicesUpdated(dynamic _) {
    if (!mounted) return;
    ref.invalidate(providerDetailProvider(widget.providerId));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _socket?.off('services_updated', _onServicesUpdated);
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitReview(ProviderModel provider) async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    final comment = _commentCtrl.text.trim();
    if (comment.isEmpty) {
      AppToast.error('يرجى كتابة تعليقك قبل النشر');
      return;
    }

    setState(() => _isSubmittingReview = true);
    try {
      final msg = await ref.read(providersRepositoryProvider).addReview(
            providerId: provider.id,
            rating: _selectedRating,
            comment: comment,
            userName: session.name,
          );
      if (!mounted) return;
      AppToast.success(msg);
      _commentCtrl.clear();
      setState(() => _selectedRating = 5);
      ref.invalidate(providerDetailProvider(widget.providerId));
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('تعذر نشر التقييم، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _isSubmittingReview = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(providerDetailProvider(widget.providerId));
    final listProviders = ref.watch(providersListProvider).value ?? const [];
    final fallbackMatch = listProviders.where(
      (p) => p.id == widget.providerId,
    );
    final activeOrderId =
        widget.addToOrderId ?? ref.watch(activeAddToOrderIdProvider);

    final resolvedProvider = detailAsync.value ??
        (fallbackMatch.isNotEmpty ? fallbackMatch.first : null);

    if (resolvedProvider == null) {
      return detailAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('تفاصيل مقدم الخدمة')),
          body: const AppListSkeleton(itemCount: 3),
        ),
        error: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('تفاصيل مقدم الخدمة')),
          body: AppErrorState(
            message: 'تعذر تحميل بيانات مقدم الخدمة',
            onRetry: () =>
                ref.invalidate(providerDetailProvider(widget.providerId)),
          ),
        ),
        data: (p) => _buildScaffoldForProvider(p, activeOrderId),
      );
    }

    return _buildScaffoldForProvider(resolvedProvider, activeOrderId);
  }

  Widget _buildScaffoldForProvider(
    ProviderModel provider,
    String? activeOrderId,
  ) {
    if (isPharmacyProvider(provider.category) ||
        isCarServiceProvider(provider.category)) {
      return PharmacyProviderLayout(
        provider: provider,
        addToOrderId: activeOrderId,
      );
    }

    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final actions = ref.read(storefrontActionsProvider);
    final cartState = ref.watch(cartProvider);

    final isRestaurant = isRestaurantProvider(provider.category);
    final isDoctor = isDoctorProvider(provider.category);
    final isPlayground = isPlaygroundProvider(provider.category);
    final isMaintenance =
        isMaintenanceProvider(provider.category) || isCraftsmanProvider(provider.category);
    final isBookingType = isMaintenance || isDoctor || isPlayground;
    final visibleServices = provider.services
        .where((s) => s.name != '__AVAILABILITY__')
        .toList();

    final infoCartCount = activeOrderId != null
        ? cartState.infoCartItemsFor(activeOrderId).length
        : 0;
    final showBottomCartBar =
        (activeOrderId != null && infoCartCount > 0) ||
        (activeOrderId == null && cartState.totalItemCount > 0);

    final servicesTabLabel = isRestaurant
        ? 'المنيو'
        : isPlayground
            ? 'جدول المواعيد'
            : 'الخدمات';

    return Scaffold(
      appBar: AppBar(
        title: Text(provider.name),
      ),
      bottomNavigationBar: showBottomCartBar
          ? _StorefrontCartBottomBar(
              isInfoCart: activeOrderId != null,
              orderId: activeOrderId,
              itemCount:
                  activeOrderId != null ? infoCartCount : cartState.totalItemCount,
              totalAmount: activeOrderId != null
                  ? cartState.infoCartTotalFor(activeOrderId)
                  : cartState.totalAmount,
              onOpenCart: () => CartModal.show(context),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(providerDetailProvider(widget.providerId));
          await ref.read(providerDetailProvider(widget.providerId).future);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (activeOrderId != null && activeOrderId.isNotEmpty)
              SliverToBoxAdapter(
                child: AddToOrderBanner(
                  orderId: activeOrderId,
                  subtitle: 'اختر أي صنف من المنيو وسيتم إضافته لطلبك.',
                  actionLabel: 'تم التعديل؟ ارجع للطلب',
                ),
              ),

            // Storefront Hero Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 155,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              bottom: 32,
                              child: AppSmartImage(
                                imageUrl: provider.coverImage ?? provider.image,
                                fit: BoxFit.cover,
                                fallback: Container(
                                  decoration: BoxDecoration(
                                    gradient: isRestaurant
                                        ? const LinearGradient(
                                            colors: [
                                              Color(0xFFFB923C),
                                              Color(0xFFF43F5E),
                                            ],
                                          )
                                        : AppColors.activeNavGradient,
                                  ),
                                ),
                              ),
                            ),
                            PositionedDirectional(
                              bottom: 0,
                              start: AppSpacing.md,
                              child: Container(
                                width: 84,
                                height: 84,
                                decoration: BoxDecoration(
                                  color: theme.cardColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.cardColor,
                                    width: 4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.16),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: AppSmartImage(
                                    imageUrl: provider.image,
                                    fallback: Container(
                                      alignment: Alignment.center,
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.12),
                                      child: Text(
                                        provider.name.isNotEmpty
                                            ? provider.name[0]
                                            : 'ق',
                                        style: theme.textTheme.headlineMedium
                                            ?.copyWith(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.xs,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        provider.name,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        provider.category,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  onTap: () => setState(
                                    () => _activeTab = _StorefrontTab.reviews,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              LucideIcons.star,
                                              size: 16,
                                              color: AppColors.warning,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              provider.reviewsCount > 0 ||
                                                      provider.rating > 0
                                                  ? provider.rating
                                                      .toStringAsFixed(1)
                                                  : 'جديد',
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (provider.reviewsCount > 0)
                                          Text(
                                            '${provider.reviewsCount} تقييم',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: qTheme.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                _MetaChip(
                                  icon: LucideIcons.mapPin,
                                  label: provider.location,
                                ),
                                if (provider.phone != null)
                                  _MetaChip(
                                    icon: LucideIcons.phone,
                                    label: provider.phone!,
                                    forceLtr: true,
                                  ),
                                _MetaChip(
                                  icon: LucideIcons.circleDot,
                                  label: provider.isOnline
                                      ? 'متاح الآن'
                                      : 'غير متصل',
                                  accent: provider.isOnline
                                      ? AppColors.success
                                      : qTheme.textMuted,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.success,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(0, 44),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusMd,
                                        ),
                                      ),
                                    ),
                                    onPressed: () => actions
                                        .openConsultationChat(context, provider),
                                    icon: const Icon(
                                      LucideIcons.messageSquare,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'شات مباشر',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                if (isBookingType) ...[
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: AppPrimaryButton(
                                      height: 44,
                                      label: 'احجز موعد',
                                      icon: LucideIcons.calendar,
                                      onPressed: () => actions.openBookingModal(
                                        context,
                                        provider,
                                        kind: isDoctor
                                            ? BookingModalKind.doctor
                                            : isPlayground
                                                ? BookingModalKind.playground
                                                : BookingModalKind.maintenance,
                                        onBookingComplete: () => ref.invalidate(
                                          providerDetailProvider(widget.providerId),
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
                    ],
                  ),
                ),
              ),
            ),

            // Segmented Tabs: Services/Menu & Reviews
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: qTheme.elevatedSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _StoreTabButton(
                          selected: _activeTab == _StorefrontTab.services,
                          icon: isRestaurant
                              ? LucideIcons.utensils
                              : isPlayground
                                  ? LucideIcons.calendar
                                  : LucideIcons.shoppingBag,
                          label: isPlayground
                              ? servicesTabLabel
                              : '$servicesTabLabel (${visibleServices.length})',
                          onTap: () => setState(
                            () => _activeTab = _StorefrontTab.services,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _StoreTabButton(
                          selected: _activeTab == _StorefrontTab.reviews,
                          icon: LucideIcons.messageSquare,
                          label: 'التقييمات (${provider.reviewsList.length})',
                          onTap: () => setState(
                            () => _activeTab = _StorefrontTab.reviews,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),

            // Tab Body
            if (_activeTab == _StorefrontTab.services)
              _buildServicesTab(
                provider: provider,
                visibleServices: visibleServices,
                activeOrderId: activeOrderId,
                isRestaurant: isRestaurant,
                isDoctor: isDoctor,
                isPlayground: isPlayground,
                isMaintenance: isMaintenance,
              )
            else
              _buildReviewsTab(provider),

            const SliverToBoxAdapter(child: SizedBox(height: 60)),
          ],
        ),
      ),
    );
  }

  Widget _buildServicesTab({
    required ProviderModel provider,
    required List<ServiceItemModel> visibleServices,
    required String? activeOrderId,
    required bool isRestaurant,
    required bool isDoctor,
    required bool isPlayground,
    required bool isMaintenance,
  }) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final actions = ref.read(storefrontActionsProvider);

    if (isPlayground) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: PlaygroundInlineBooking(
            provider: provider,
            onBookingComplete: () =>
                ref.invalidate(providerDetailProvider(widget.providerId)),
          ),
        ),
      );
    }

    if (visibleServices.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: AppEmptyState(
            title: 'لا توجد خدمات متاحة حالياً',
            message: 'يمكنك التواصل مع مقدم الخدمة مباشرة عبر الشات المباشر',
            icon: LucideIcons.shoppingBag,
          ),
        ),
      );
    }

    final isBookingService = isMaintenance || isDoctor || isPlayground;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      sliver: SliverList.separated(
        itemCount: visibleServices.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (_, index) {
          final service = visibleServices[index];
          final buttonLabel = isBookingService
              ? 'احجز موعد'
              : (activeOrderId != null ? 'إضافة للطلب' : 'إضافة للسلة');

          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (service.image != null || service.offer?.badgeLabel != null)
                  SizedBox(
                    height: 140,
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
                              isRestaurant
                                  ? LucideIcons.utensils
                                  : LucideIcons.shoppingBag,
                              color: qTheme.textMuted,
                              size: 36,
                            ),
                          ),
                        ),
                        if (service.offer?.badgeLabel != null)
                          PositionedDirectional(
                            top: 10,
                            start: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: service.hasActiveDiscount
                                    ? AppColors.error
                                    : AppColors.success,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusPill,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.tag,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    service.offer!.badgeLabel!,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (service.description != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          service.description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Text(
                                  '${service.effectivePrice.toStringAsFixed(0)} ج.م',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: service.hasActiveDiscount
                                        ? AppColors.success
                                        : theme.colorScheme.primary,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (service.hasActiveDiscount)
                                  Text(
                                    '${service.price.toStringAsFixed(0)} ج.م',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: qTheme.textMuted,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: () {
                              if (isMaintenance) {
                                actions.openBookingModal(
                                  context,
                                  provider,
                                  service: service,
                                  kind: BookingModalKind.maintenance,
                                );
                              } else if (isDoctor) {
                                actions.openBookingModal(
                                  context,
                                  provider,
                                  service: service,
                                  kind: BookingModalKind.doctor,
                                );
                              } else if (isPlayground) {
                                actions.openBookingModal(
                                  context,
                                  provider,
                                  service: service,
                                  kind: BookingModalKind.playground,
                                );
                              } else if (activeOrderId != null) {
                                actions.addToExistingOrder(
                                  context,
                                  activeOrderId,
                                  provider,
                                  service,
                                );
                              } else {
                                actions.addToCart(context, provider, service);
                              }
                            },
                            child: Text(
                              buttonLabel,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildReviewsTab(ProviderModel provider) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Add Review Card
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('قيم تجربتك', style: theme.textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (i) {
                        final starValue = i + 1;
                        final active = starValue <= _selectedRating;
                        return IconButton(
                          tooltip: 'تقييم $starValue نجوم',
                          onPressed: () =>
                              setState(() => _selectedRating = starValue),
                          icon: Icon(
                            LucideIcons.star,
                            size: 28,
                            color:
                                active ? AppColors.warning : qTheme.textMuted,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    AppTextField(
                      controller: _commentCtrl,
                      label: 'رأيك يهمنا',
                      hintText: 'احكِ لنا عن تجربتك مع مقدم الخدمة...',
                      maxLines: 3,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: 'نشر التقييم',
                      icon: LucideIcons.send,
                      isLoading: _isSubmittingReview,
                      onPressed: () => _submitReview(provider),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (provider.reviewsList.isEmpty)
              const AppEmptyState(
                title: 'لا توجد تقييمات بعد',
                message: 'كن أول من يقيم هذا المتجر بعد إتمام طلبك!',
                icon: LucideIcons.star,
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: provider.reviewsList.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (_, index) {
                  final review = provider.reviewsList[index];
                  return Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: qTheme.elevatedSurface,
                                child: Icon(
                                  LucideIcons.user,
                                  size: 16,
                                  color: qTheme.textMuted,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  review.userName,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(
                                  5,
                                  (i) => Icon(
                                    LucideIcons.star,
                                    size: 13,
                                    color: i < review.rating
                                        ? AppColors.warning
                                        : qTheme.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (review.comment.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              review.comment,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: qTheme.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _StorefrontCartBottomBar extends StatelessWidget {
  const _StorefrontCartBottomBar({
    required this.isInfoCart,
    required this.orderId,
    required this.itemCount,
    required this.totalAmount,
    required this.onOpenCart,
  });

  final bool isInfoCart;
  final String? orderId;
  final int itemCount;
  final double totalAmount;
  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = isInfoCart ? AppColors.success : theme.colorScheme.primary;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(AppSpacing.md),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.35),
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
                isInfoCart
                    ? 'إضافات الطلب #$orderId ($itemCount) • ${totalAmount.toStringAsFixed(0)} ج.م'
                    : '$itemCount منتج • الإجمالي: ${totalAmount.toStringAsFixed(0)} ج.م',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: accent,
              ),
              onPressed: onOpenCart,
              child: Text(
                isInfoCart ? 'تأكيد الإضافة' : 'عرض السلة',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    this.accent,
    this.forceLtr = false,
  });

  final IconData icon;
  final String label;
  final Color? accent;
  final bool forceLtr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final resolvedAccent = accent ?? qTheme.textSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: qTheme.elevatedSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: resolvedAccent),
          const SizedBox(width: 5),
          Text(
            label,
            textDirection: forceLtr ? TextDirection.ltr : null,
            style: theme.textTheme.labelSmall?.copyWith(
              color: resolvedAccent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreTabButton extends StatelessWidget {
  const _StoreTabButton({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? theme.cardColor : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? theme.colorScheme.primary : qTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected
                      ? theme.colorScheme.onSurface
                      : qTheme.textSecondary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
