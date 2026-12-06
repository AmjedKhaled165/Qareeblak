import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_shimmer.dart';
import '../../../core/widgets/app_states.dart';
import '../../home/presentation/widgets/add_to_order_banner.dart';
import '../../home/presentation/widgets/extra_services_section.dart';
import '../domain/category_utils.dart';
import 'craftsmen_screen.dart';
import 'discovery_providers.dart';
import 'housing_screen.dart';
import 'widgets/provider_card.dart';

/// Explore & Smart Search screen matching `src/app/explore/page.tsx`.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({
    super.key,
    this.initialQuery,
    this.initialCategory,
    this.addToOrderId,
  });

  final String? initialQuery;
  final String? initialCategory;
  final String? addToOrderId;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounceTimer;
  int _visibleCount = 12;
  bool _loadingMoreFromServer = false;

  @override
  void initState() {
    super.initState();
    _syncFromRoute();
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery ||
        oldWidget.initialCategory != widget.initialCategory ||
        oldWidget.addToOrderId != widget.addToOrderId) {
      _syncFromRoute();
    }
  }

  void _syncFromRoute() {
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchCtrl.text = widget.initialQuery!;
    }
    Future.microtask(() {
      if (!mounted) return;
      if (widget.addToOrderId != null && widget.addToOrderId!.isNotEmpty) {
        ref
            .read(activeAddToOrderIdProvider.notifier)
            .setOrderId(widget.addToOrderId);
      }
      if ((widget.initialQuery != null && widget.initialQuery!.isNotEmpty) ||
          (widget.initialCategory != null &&
              widget.initialCategory!.isNotEmpty)) {
        ref.read(exploreFilterProvider.notifier).applyFromNavigation(
              query: widget.initialQuery,
              category: widget.initialCategory,
            );
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String rawValue) {
    setState(() {});
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final filterNotifier = ref.read(exploreFilterProvider.notifier);
      filterNotifier.setSearchQuery(rawValue);
      final inferred = inferCategoryFromQuery(rawValue);
      if (inferred != null &&
          ref.read(exploreFilterProvider).activeCategory == 'all') {
        filterNotifier.setCategory(inferred);
      }
      setState(() => _visibleCount = 12);
    });
  }

  void _applyQuickTag(String query) {
    _debounceTimer?.cancel();
    _searchCtrl.text = query;
    final inferred = inferCategoryFromQuery(query);
    final notifier = ref.read(exploreFilterProvider.notifier);
    notifier.setSearchQuery(query);
    if (inferred != null) {
      notifier.setCategory(inferred);
    }
    setState(() => _visibleCount = 12);
  }

  void _resetFilters() {
    _debounceTimer?.cancel();
    _searchCtrl.clear();
    ref.read(exploreFilterProvider.notifier).reset();
    setState(() => _visibleCount = 12);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final filter = ref.watch(exploreFilterProvider);
    final providersAsync = ref.watch(providersListProvider);
    final activeOrderId =
        widget.addToOrderId ?? ref.watch(activeAddToOrderIdProvider);

    final catalog = ref.watch(exploreIndexedCatalogProvider);
    final providersNotifier = ref.read(providersListProvider.notifier);
    final displayCategories = catalog.displayCategories;
    final indexed = catalog.indexedProviders;
    final categoryCounts = catalog.categoryCounts;
    final filteredProviders = _filterAndSort(indexed, filter);
    final displayed = filteredProviders.take(_visibleCount).toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);

    final isInlineVertical = filter.activeCategory == 'extra' ||
        filter.activeCategory == 'صنايعية' ||
        filter.activeCategory == 'سكن';

    return Scaffold(
      appBar: AppBar(
        title: const Text('استكشف الخدمات'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(providersListProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (activeOrderId != null && activeOrderId.isNotEmpty)
              SliverToBoxAdapter(
                child: AddToOrderBanner(
                  orderId: activeOrderId,
                  subtitle: 'تصفح الخدمات واختر ما تحتاجه لإضافته فوراً',
                  actionLabel: 'العودة للطلب',
                ),
              ),

            // Explore Header Banner + Smart Search + Categories + Quick Tags
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    gradient: AppColors.partnerHeaderGradient,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusPill,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.zap,
                                    size: 14,
                                    color: AppColors.highlightDark,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      'دليل خدمات أسيوط الجديدة المباشر',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'استكشف أفضل الخدمات والأنشطة 🌟',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusLg,
                          ),
                        ),
                        child: AppSearchField(
                          controller: _searchCtrl,
                          hintText: 'ابحث عن سباك، مطعم، صيدلية، تكييف...',
                          onChanged: _onSearchChanged,
                          onClear: _searchCtrl.text.isEmpty
                              ? null
                              : () {
                                  _debounceTimer?.cancel();
                                  _searchCtrl.clear();
                                  ref
                                      .read(exploreFilterProvider.notifier)
                                      .setSearchQuery('');
                                  setState(() => _visibleCount = 12);
                                },
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      // Quick Tags
                      SizedBox(
                        height: 36 + (textScale - 1.0) * 14,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: kExploreQuickTags.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: AppSpacing.xs),
                          itemBuilder: (_, index) {
                            final tag = kExploreQuickTags[index];
                            return ActionChip(
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.12),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                              label: Text(
                                tag.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () => _applyQuickTag(tag.query),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Horizontal Scrollable Category Chips (Built-in + Dynamic Backend)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 46 + (textScale - 1.0) * 18,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  itemCount: displayCategories.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.xs),
                  itemBuilder: (_, index) {
                    final cat = displayCategories[index];
                    final isSelected = filter.activeCategory == cat.id;
                    final count = categoryCounts[cat.id] ?? 0;

                    return ChoiceChip(
                      avatar: Icon(
                        cat.icon,
                        size: 15,
                        color: isSelected ? Colors.white : cat.accentColor,
                      ),
                      label: Text(
                        count > 0 ? '${cat.label} ($count)' : cat.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: theme.colorScheme.primary,
                      onSelected: (_) {
                        ref
                            .read(exploreFilterProvider.notifier)
                            .setCategory(cat.id);
                        setState(() => _visibleCount = 12);
                      },
                    );
                  },
                ),
              ),
            ),

            // Toolbar (Sort + Grid/List Toggle + Results Count)
            if (!isInlineVertical)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'النتائج: ${filteredProviders.length}',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (filter.isFiltered)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      minimumSize: Size.zero,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                    ),
                                    onPressed: _resetFilters,
                                    icon: const Icon(
                                      LucideIcons.rotateCcw,
                                      size: 14,
                                      color: AppColors.errorRose,
                                    ),
                                    label: Text(
                                      'إعادة ضبط',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        color: AppColors.errorRose,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                LayoutBuilder(
                                  builder: (context, constraints) =>
                                      ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: constraints.maxWidth,
                                    ),
                                    child: DropdownButton<ExploreSortOption>(
                                      value: filter.sortBy,
                                      isDense: true,
                                      isExpanded: true,
                                      underline: const SizedBox.shrink(),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                      onChanged: (next) {
                                        if (next != null) {
                                          ref
                                              .read(
                                                exploreFilterProvider.notifier,
                                              )
                                              .setSortBy(next);
                                        }
                                      },
                                      items: ExploreSortOption.values
                                          .map(
                                            (opt) => DropdownMenuItem(
                                              value: opt,
                                              child: Text(
                                                opt.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            decoration: BoxDecoration(
                              color: qTheme.elevatedSurface,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'عرض شبكي',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => ref
                                      .read(exploreFilterProvider.notifier)
                                      .setViewMode(ExploreViewMode.grid),
                                  icon: Icon(
                                    LucideIcons.layoutGrid,
                                    size: 18,
                                    color: filter.viewMode == ExploreViewMode.grid
                                        ? theme.colorScheme.primary
                                        : qTheme.textMuted,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'عرض كقائمة',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => ref
                                      .read(exploreFilterProvider.notifier)
                                      .setViewMode(ExploreViewMode.list),
                                  icon: Icon(
                                    LucideIcons.list,
                                    size: 18,
                                    color: filter.viewMode == ExploreViewMode.list
                                        ? theme.colorScheme.primary
                                        : qTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Inline Special Sections or Filtered Providers Grid/List
            if (filter.activeCategory == 'extra')
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: ExtraServicesSection(),
                ),
              )
            else if (filter.activeCategory == 'صنايعية')
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: CraftsmenContent(embedded: true),
                ),
              )
            else if (filter.activeCategory == 'سكن')
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: HousingContent(embedded: true),
                ),
              )
            else
              providersAsync.when(
                loading: () => const SliverToBoxAdapter(
                  child: AppListSkeleton(itemCount: 3),
                ),
                error: (_, _) => SliverToBoxAdapter(
                  child: AppErrorState(
                    message: 'تعذر تحميل الخدمات. حاول مرة أخرى.',
                    onRetry: () =>
                        ref.read(providersListProvider.notifier).refresh(),
                  ),
                ),
                data: (_) {
                  if (displayed.isEmpty) {
                    return SliverToBoxAdapter(
                      child: AppEmptyState(
                        title: 'لم نجد خدمات مطابقة',
                        message:
                            'جرب تغيير كلمة البحث أو اختيار قسم آخر لاستعراض المزودين',
                        icon: LucideIcons.searchX,
                        actionLabel: 'عرض كل الخدمات',
                        onAction: _resetFilters,
                      ),
                    );
                  }

                  if (filter.viewMode == ExploreViewMode.list) {
                    return SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverList.separated(
                        itemCount: displayed.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, index) => ProviderCard(
                          provider: displayed[index].provider,
                          addToOrderId: activeOrderId,
                          isListMode: true,
                        ),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverGrid.builder(
                      itemCount: displayed.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        mainAxisExtent: 284 + (textScale - 1.0) * 96,
                      ),
                      itemBuilder: (_, index) => ProviderCard(
                        provider: displayed[index].provider,
                        addToOrderId: activeOrderId,
                      ),
                    ),
                  );
                },
              ),

            if (!isInlineVertical &&
                (filteredProviders.length > _visibleCount ||
                    providersNotifier.hasMore))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: OutlinedButton(
                    onPressed: _loadingMoreFromServer
                        ? null
                        : () async {
                            final nextVisible = _visibleCount + 12;
                            setState(() => _visibleCount = nextVisible);
                            if (filteredProviders.length <= nextVisible &&
                                providersNotifier.hasMore) {
                              setState(() => _loadingMoreFromServer = true);
                              try {
                                await providersNotifier.loadMore();
                              } finally {
                                if (mounted) {
                                  setState(
                                    () => _loadingMoreFromServer = false,
                                  );
                                }
                              }
                            }
                          },
                    child: Text(
                      _loadingMoreFromServer ? 'جاري التحميل...' : 'عرض المزيد',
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

  List<IndexedProvider> _filterAndSort(
    List<IndexedProvider> items,
    ExploreFilterState filter,
  ) {
    final result = items.where((item) {
      final matchesCat = filter.activeCategory == 'all' ||
          item.mappedCategoryId == filter.activeCategory;
      final matchesSearch = providerMatchesNormalizedQuery(
        item.searchIndex,
        filter.searchQuery,
      );
      return matchesCat && matchesSearch;
    }).toList();

    switch (filter.sortBy) {
      case ExploreSortOption.topRated:
        result.sort((a, b) => b.provider.rating.compareTo(a.provider.rating));
      case ExploreSortOption.mostOrdered:
        result.sort(
          (a, b) => b.provider.ordersCount.compareTo(a.provider.ordersCount),
        );
      case ExploreSortOption.mostOffers:
        result.sort(
          (a, b) => b.provider.offersCount.compareTo(a.provider.offersCount),
        );
      case ExploreSortOption.defaultSort:
        break;
    }

    return result;
  }
}
