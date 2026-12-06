import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/socket_service.dart';
import '../data/providers_repository.dart';
import '../domain/category_utils.dart';
import '../domain/discovery_models.dart';

/// Holds active `/?addToOrderId=...` context while the customer browses stores.
class ActiveAddToOrderIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setOrderId(String? orderId) {
    final normalized = orderId?.trim();
    state = (normalized == null || normalized.isEmpty) ? null : normalized;
  }

  void clear() => state = null;
}

final activeAddToOrderIdProvider =
    NotifierProvider<ActiveAddToOrderIdNotifier, String?>(
  ActiveAddToOrderIdNotifier.new,
);

/// Preserves an extra-service category intent across `/login/user` redirect.
class PendingExtraServiceNotifier extends Notifier<PendingExtraServiceIntent?> {
  @override
  PendingExtraServiceIntent? build() => null;

  void setPending(ExtraServiceType category) {
    state = PendingExtraServiceIntent(
      category: category,
      timestamp: DateTime.now(),
    );
  }

  PendingExtraServiceIntent? consumeIfFresh() {
    final current = state;
    if (current == null) return null;
    state = null;
    return current.isFresh ? current : null;
  }

  void clear() => state = null;
}

final pendingExtraServiceProvider =
    NotifierProvider<PendingExtraServiceNotifier, PendingExtraServiceIntent?>(
  PendingExtraServiceNotifier.new,
);

enum ExploreSortOption {
  defaultSort('⚡ الترتيب الافتراضي'),
  topRated('⭐ الأعلى تقييماً'),
  mostOrdered('🔥 الأكثر طلباً'),
  mostOffers('🎁 الأكثر عروضاً');

  const ExploreSortOption(this.label);

  final String label;
}

enum ExploreViewMode { grid, list }

@immutable
class ExploreFilterState {
  const ExploreFilterState({
    this.activeCategory = 'all',
    this.searchQuery = '',
    this.sortBy = ExploreSortOption.defaultSort,
    this.viewMode = ExploreViewMode.grid,
  });

  final String activeCategory;
  final String searchQuery;
  final ExploreSortOption sortBy;
  final ExploreViewMode viewMode;

  bool get isFiltered =>
      activeCategory != 'all' ||
      searchQuery.trim().isNotEmpty ||
      sortBy != ExploreSortOption.defaultSort;

  ExploreFilterState copyWith({
    String? activeCategory,
    String? searchQuery,
    ExploreSortOption? sortBy,
    ExploreViewMode? viewMode,
  }) {
    return ExploreFilterState(
      activeCategory: activeCategory ?? this.activeCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      viewMode: viewMode ?? this.viewMode,
    );
  }
}

class ExploreFilterNotifier extends Notifier<ExploreFilterState> {
  @override
  ExploreFilterState build() => const ExploreFilterState();

  void applyFromNavigation({String? query, String? category}) {
    final trimmedQuery = query?.trim() ?? '';
    String nextCategory = state.activeCategory;

    if (category != null && category.trim().isNotEmpty) {
      final rawCat = category.trim();
      final matched = kExploreCategories.where(
        (c) => c.id == rawCat || c.label == rawCat,
      );
      nextCategory = matched.isNotEmpty ? matched.first.id : rawCat;
    } else if (trimmedQuery.isNotEmpty) {
      final inferred = inferCategoryFromQuery(trimmedQuery);
      nextCategory = inferred ?? 'all';
    }

    state = state.copyWith(
      activeCategory: nextCategory,
      searchQuery: trimmedQuery,
    );
  }

  void setCategory(String categoryId) {
    state = state.copyWith(activeCategory: categoryId);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setSortBy(ExploreSortOption sort) {
    state = state.copyWith(sortBy: sort);
  }

  void setViewMode(ExploreViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void reset() {
    state = ExploreFilterState(viewMode: state.viewMode);
  }
}

final exploreFilterProvider =
    NotifierProvider<ExploreFilterNotifier, ExploreFilterState>(
  ExploreFilterNotifier.new,
);

/// Main public providers feed shared by Home, Explore, Craftsmen, Housing & Storefront.
class ProvidersListNotifier extends AsyncNotifier<List<ProviderModel>> {
  String? _nextLastId;
  double? _nextLastRating;
  bool _hasMore = false;
  bool _isLoadingMore = false;

  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;

  @override
  Future<List<ProviderModel>> build() async {
    final socket = ref.read(socketServiceProvider);
    void onServicesUpdated(dynamic _) {
      Future.microtask(refresh);
    }

    socket.on('services_updated', onServicesUpdated);
    ref.onDispose(() => socket.off('services_updated', onServicesUpdated));

    final page =
        await ref.read(providersRepositoryProvider).getProviders(limit: 50);
    _nextLastId = page.nextLastId;
    _nextLastRating = page.nextLastRating;
    _hasMore = page.hasMore;
    return page.providers;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page =
          await ref.read(providersRepositoryProvider).getProviders(limit: 50);
      _nextLastId = page.nextLastId;
      _nextLastRating = page.nextLastRating;
      _hasMore = page.hasMore;
      return page.providers;
    });
  }

  Future<void> loadMore() async {
    if (!_hasMore || _isLoadingMore || state.value == null) return;
    _isLoadingMore = true;
    try {
      final page = await ref.read(providersRepositoryProvider).getProviders(
            lastId: _nextLastId,
            lastRating: _nextLastRating,
            limit: 30,
          );
      _nextLastId = page.nextLastId;
      _nextLastRating = page.nextLastRating;
      _hasMore = page.hasMore;

      final existing = state.value ?? const <ProviderModel>[];
      final existingIds = existing.map((p) => p.id).toSet();
      final merged = [
        ...existing,
        ...page.providers.where((p) => !existingIds.contains(p.id)),
      ];
      state = AsyncData(merged);
    } catch (_) {
      // Preserve loaded list on pagination failure.
    } finally {
      _isLoadingMore = false;
    }
  }
}

final providersListProvider =
    AsyncNotifierProvider<ProvidersListNotifier, List<ProviderModel>>(
  ProvidersListNotifier.new,
);

/// Full provider storefront detail including `services` and `reviewsList`.
final providerDetailProvider =
    FutureProvider.autoDispose.family<ProviderModel, String>((ref, id) async {
  return ref.read(providersRepositoryProvider).getProviderById(id);
});

/// Pre-indexed provider entry with normalized Arabic search text & category mapping.
@immutable
class IndexedProvider {
  const IndexedProvider({
    required this.provider,
    required this.mappedCategoryId,
    required this.searchIndex,
  });

  final ProviderModel provider;
  final String mappedCategoryId;
  final String searchIndex;
}

/// Memoized catalog index for ExploreScreen so filtering/scrolling never rebuilds
/// normalized search strings on every frame.
@immutable
class ExploreIndexedCatalog {
  const ExploreIndexedCatalog({
    required this.displayCategories,
    required this.indexedProviders,
    required this.categoryCounts,
  });

  final List<ExploreCategoryItem> displayCategories;
  final List<IndexedProvider> indexedProviders;
  final Map<String, int> categoryCounts;
}

ExploreIndexedCatalog buildExploreIndexedCatalog(List<ProviderModel> raw) {
  final displayCategories = buildDisplayCategories(raw);
  final categoryLabelById = {
    for (final c in displayCategories) c.id: c.label,
  };
  final counts = <String, int>{'all': raw.length};

  final indexed = raw.map((provider) {
    final mappedCategory = mapProviderToCategoryId(provider.category);
    counts[mappedCategory] = (counts[mappedCategory] ?? 0) + 1;
    final catLabel = categoryLabelById[mappedCategory] ?? provider.category;
    final catKeywords = kCategoryKeywords[mappedCategory]?.join(' ') ?? '';
    final servicesText = provider.services.map((s) => s.name).join(' ');
    final searchIndex = normalizeArabicText(
      '${provider.name} ${provider.location} $servicesText ${provider.category} $catLabel $catKeywords',
    );
    return IndexedProvider(
      provider: provider,
      mappedCategoryId: mappedCategory,
      searchIndex: searchIndex,
    );
  }).toList(growable: false);

  return ExploreIndexedCatalog(
    displayCategories: displayCategories,
    indexedProviders: indexed,
    categoryCounts: counts,
  );
}

final exploreIndexedCatalogProvider = Provider<ExploreIndexedCatalog>((ref) {
  final rawProviders = ref.watch(
    providersListProvider.select(
      (asyncVal) => asyncVal.value ?? const <ProviderModel>[],
    ),
  );
  return buildExploreIndexedCatalog(rawProviders);
});
