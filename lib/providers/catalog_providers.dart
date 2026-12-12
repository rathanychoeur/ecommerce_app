import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/admin_extras.dart';
import '../models/category.dart';
import '../models/product.dart';
import '../models/review.dart';
import '../models/store_content.dart';
import '../repositories/catalog_repository.dart';
import 'auth_providers.dart';
import 'supabase_providers.dart';

final shippingMethodsProvider =
    FutureProvider<List<ShippingMethodModel>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchShippingMethods();
});

final shippingRatesProvider = FutureProvider<List<ShippingRateModel>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchShippingRates();
});

final activeCouponsProvider = FutureProvider<List<CouponModel>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchActiveCoupons();
});

final storeBannersProvider = FutureProvider<List<StoreBanner>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchBanners();
});

final storeServicesProvider = FutureProvider<List<StoreServiceItem>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchStoreServices();
});

final faqsProvider = FutureProvider<List<FaqItem>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchFaqs();
});

final countriesProvider = FutureProvider<List<CountryItem>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchCountries();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchCategories();
});

class CatalogFilterNotifier extends Notifier<CatalogFilter> {
  @override
  CatalogFilter build() => const CatalogFilter();

  void update(CatalogFilter Function(CatalogFilter current) cb) {
    state = cb(state);
  }

  void reset() {
    state = const CatalogFilter();
  }
}

final catalogFilterProvider =
    NotifierProvider<CatalogFilterNotifier, CatalogFilter>(
  CatalogFilterNotifier.new,
);

final filteredProductsProvider = FutureProvider<List<Product>>((ref) {
  final filter = ref.watch(catalogFilterProvider);
  return ref.watch(catalogRepositoryProvider).fetchProducts(filter);
});

final featuredProductsProvider = FutureProvider<List<Product>>((ref) {
  return ref.watch(catalogRepositoryProvider).fetchProducts(
        const CatalogFilter(onlyFeatured: true, sort: ProductSort.popular),
      );
});

final productsByCategoryProvider =
    FutureProvider.family<List<Product>, String>((ref, categoryId) {
  return ref.watch(catalogRepositoryProvider).fetchProducts(
        CatalogFilter(categoryId: categoryId),
      );
});

final productDetailProvider =
    FutureProvider.family<Product, String>((ref, productId) {
  return ref.watch(catalogRepositoryProvider).fetchProductById(productId);
});

final productReviewsProvider =
    FutureProvider.family<List<Review>, String>((ref, productId) {
  return ref.watch(catalogRepositoryProvider).fetchReviewsForProduct(productId);
});

final canReviewProductProvider =
    FutureProvider.family<bool, String>((ref, productId) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return false;
  return ref.watch(catalogRepositoryProvider).canReviewProduct(productId);
});

final myHelpfulReviewVotesProvider = FutureProvider<Set<String>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const {};
  return ref.watch(catalogRepositoryProvider).fetchMyHelpfulReviewIds();
});

class PaginatedProductsState {
  const PaginatedProductsState({
    this.items = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  final List<Product> items;
  final bool hasMore;
  final bool isLoadingMore;

  PaginatedProductsState copyWith({
    List<Product>? items,
    bool? hasMore,
    bool? isLoadingMore,
  }) =>
      PaginatedProductsState(
        items: items ?? this.items,
        hasMore: hasMore ?? this.hasMore,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      );
}

class PaginatedCatalogNotifier extends AsyncNotifier<PaginatedProductsState> {
  static const int pageSize = 20;

  @override
  Future<PaginatedProductsState> build() async {
    final filter = ref.watch(catalogFilterProvider);
    final firstPage = await ref
        .watch(catalogRepositoryProvider)
        .fetchProducts(filter, pageSize, 0);
    return PaginatedProductsState(
      items: firstPage,
      hasMore: firstPage.length >= pageSize,
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final filter = ref.read(catalogFilterProvider);
      final next = await ref
          .read(catalogRepositoryProvider)
          .fetchProducts(filter, pageSize, current.items.length);
      state = AsyncData(
        PaginatedProductsState(
          items: [...current.items, ...next],
          hasMore: next.length >= pageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
    }
  }
}

final paginatedCatalogProvider =
    AsyncNotifierProvider<PaginatedCatalogNotifier, PaginatedProductsState>(
  PaginatedCatalogNotifier.new,
);
