import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_states.dart';
import '../../explore/domain/category_utils.dart';
import '../../explore/domain/discovery_models.dart';
import '../../explore/presentation/discovery_providers.dart';
import '../../explore/presentation/widgets/provider_card.dart';
import '../../notifications/presentation/widgets/notification_bell_button.dart';
import 'widgets/add_to_order_banner.dart';
import 'widgets/extra_services_section.dart';

/// Customer Home screen matching `src/components/home/HomeClient.tsx`.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.addToOrderId});

  final String? addToOrderId;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncAddToOrderId();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.addToOrderId != widget.addToOrderId) {
      _syncAddToOrderId();
    }
  }

  void _syncAddToOrderId() {
    final incoming = widget.addToOrderId;
    if (incoming != null && incoming.trim().isNotEmpty) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(activeAddToOrderIdProvider.notifier).setOrderId(incoming);
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _navigateToExplore({String? query, String? category}) {
    final activeOrderId =
        widget.addToOrderId ?? ref.read(activeAddToOrderIdProvider);
    ref.read(exploreFilterProvider.notifier).applyFromNavigation(
          query: query,
          category: category,
        );

    final params = <String, String>{};
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }
    if (category != null && category.trim().isNotEmpty) {
      params['category'] = category.trim();
    }
    if (activeOrderId != null && activeOrderId.isNotEmpty) {
      params['addToOrderId'] = activeOrderId;
    }

    final uri = Uri(
      path: AppRoutes.explore,
      queryParameters: params.isEmpty ? null : params,
    );
    context.go(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(
      authSessionProvider.select((s) => (s.isAuthenticated, s.name, s.role)),
    );
    final providersAsync = ref.watch(providersListProvider);
    final activeOrderId =
        widget.addToOrderId ?? ref.watch(activeAddToOrderIdProvider);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 28,
              errorBuilder: (_, _, _) => Icon(
                LucideIcons.sparkles,
                color: theme.colorScheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            const Flexible(
              child: Text(
                'قريبلك',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          const NotificationBellButton(),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: themeMode == ThemeMode.dark
                ? 'التبديل إلى الوضع النهاري'
                : 'التبديل إلى الوضع الليلي',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleTheme(),
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? LucideIcons.sun
                  : LucideIcons.moon,
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: () => context.go(
                auth.$1 ? AppRoutes.profile : AppRoutes.login,
              ),
              icon: Icon(
                auth.$1 ? LucideIcons.circleUser : LucideIcons.logIn,
                size: 18,
              ),
              label: Text(
                auth.$1 ? (auth.$2?.split(' ').first ?? 'حسابي') : 'دخول',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(providersListProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (activeOrderId != null && activeOrderId.isNotEmpty)
              SliverToBoxAdapter(
                child: AddToOrderBanner(orderId: activeOrderId),
              ),

            // 1. Mobile-First Hero Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [
                        theme.colorScheme.primary.withValues(alpha: 0.14),
                        AppColors.violet.withValues(alpha: 0.08),
                        theme.cardColor,
                      ],
                    ),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Live Indicator Pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: theme.cardColor.withValues(alpha: 0.9),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                          border: Border.all(color: qTheme.cardBorder),
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(
                              'المنصة الأكبر في أسيوط الجديدة',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(
                                5,
                                (_) => const Icon(
                                  LucideIcons.star,
                                  size: 12,
                                  color: AppColors.warning,
                                ),
                              ),
                            ),
                            Text(
                              '+1000 مستخدم',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: qTheme.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'كل خدمات مدينتك.. بضغطة زر واحدة 🚀',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'مش محتاج تسأل حد تاني! ابحث، قارن، واطلب أفضل الفنيين، المطاعم، والمحلات الموثوقة في أسيوط الجديدة فوراً.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Search Bar
                      AppSearchField(
                        controller: _searchCtrl,
                        hintText: 'بتدور على إيه؟ (مثال: سباك، بيتزا...)',
                        onSubmitted: (value) =>
                            _navigateToExplore(query: value),
                        onClear: _searchCtrl.text.isEmpty
                            ? null
                            : () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppPrimaryButton(
                        label: 'ابحث الآن',
                        icon: LucideIcons.search,
                        onPressed: () =>
                            _navigateToExplore(query: _searchCtrl.text),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Popular Searches
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'شائع الآن:',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: qTheme.textSecondary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          for (final term in kPopularSearches)
                            ActionChip(
                              label: Text(
                                term,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () => _navigateToExplore(query: term),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 2. 9-Category Quick Grid
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'استكشف الخدمات والتصنيفات',
                                style: theme.textTheme.titleLarge,
                              ),
                              Text(
                                'كل ما تحتاجه من خدمات في مكان واحد',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _navigateToExplore(),
                          icon: const Icon(LucideIcons.chevronLeft, size: 16),
                          label: const Text('تصفح الكل'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: kHomeCategories.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount:
                            MediaQuery.sizeOf(context).width < 300 ? 2 : 3,
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        mainAxisExtent: 120 + (textScale - 1.0) * 44,
                      ),
                      itemBuilder: (context, index) {
                        final cat = kHomeCategories[index];
                        return Card(
                          margin: EdgeInsets.zero,
                          child: InkWell(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg),
                            onTap: () {
                              if (cat.name == 'صنايعية ومهنيين') {
                                context.push(AppRoutes.craftsmen);
                              } else if (cat.name == 'سكن الطلاب والعقارات') {
                                context.push(AppRoutes.housing);
                              } else {
                                _navigateToExplore(
                                  category: cat.exploreCategoryId,
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.xs),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: cat.accentColor
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                    ),
                                    child: Icon(
                                      cat.icon,
                                      color: cat.accentColor,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    cat.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            // 3. Featured Providers Carousel / List
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'مقدمو الخدمات المميزون',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _navigateToExplore(),
                          child: const Text('عرض المزيد'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _FeaturedProvidersCarousel(
                      providersAsync: providersAsync,
                      addToOrderId: activeOrderId,
                      onRetry: () =>
                          ref.read(providersListProvider.notifier).refresh(),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Extra Services Quick Request Section
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.md,
                ),
                child: ExtraServicesSection(),
              ),
            ),

            // 5. Wheel of Fortune Mini Banner
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    gradient: AppColors.activeNavGradient,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'جرب حظك واكسب خصومات! 🎁',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'لف العجلة كل يوم واكسب جوائز فورية على طلباتك.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.highlightDark,
                          foregroundColor: AppColors.highlightForegroundDark,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                          ),
                        ),
                        onPressed: () => context.go(AppRoutes.wheel),
                        child: const Text(
                          'العب الآن 🎡',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 6. CTA Banner to /join
            if (!auth.$1 || auth.$3 == UserRole.customer)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(AppSpacing.xs),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                ),
                                child: Icon(
                                  LucideIcons.store,
                                  color: theme.colorScheme.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'هل لديك نشاط تجاري أو حرفة؟',
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'انضم إلى آلاف العملاء في أسيوط الجديدة وسجّل متجرك أو خدمتك على منصة قريبلك الآن.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: qTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppOutlineButton(
                            label: 'سجّل كمقدم خدمة الآن',
                            icon: LucideIcons.arrowLeft,
                            onPressed: () => context.push(AppRoutes.join),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
    );
  }
}

class _FeaturedProvidersCarousel extends StatelessWidget {
  const _FeaturedProvidersCarousel({
    required this.providersAsync,
    required this.addToOrderId,
    required this.onRetry,
  });

  final AsyncValue<List<ProviderModel>> providersAsync;
  final String? addToOrderId;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final qTheme = context.qTheme;

    return providersAsync.when(
      loading: () => SizedBox(
        height: 220,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: 3,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
          itemBuilder: (_, _) => Container(
            width: 240,
            decoration: BoxDecoration(
              color: qTheme.shimmerBase,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 96,
                  decoration: BoxDecoration(
                    color: qTheme.shimmerHighlight,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  height: 16,
                  width: 140,
                  color: qTheme.shimmerHighlight,
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  height: 12,
                  width: 90,
                  color: qTheme.shimmerHighlight,
                ),
              ],
            ),
          ),
        ),
      ),
      error: (error, _) => AppErrorState(
        message: 'تعذر تحميل مقدمي الخدمات حالياً',
        onRetry: onRetry,
      ),
      data: (providers) {
        if (providers.isEmpty) {
          return const AppEmptyState(
            title: 'لا يوجد مقدمو خدمات متاحون حالياً',
            message: 'اسحب للأسفل لتحديث القائمة',
            icon: LucideIcons.store,
          );
        }

        final sorted = List<ProviderModel>.from(providers)
          ..sort((a, b) => b.rating.compareTo(a.rating));
        final featured = sorted.take(8).toList();
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);

        return SizedBox(
          height: 284 + (textScale - 1.0) * 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: featured.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (_, index) => SizedBox(
              width: 248,
              child: ProviderCard(
                provider: featured[index],
                addToOrderId: addToOrderId,
              ),
            ),
          ),
        );
      },
    );
  }
}
