import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/catalog_providers.dart';
import '../../repositories/catalog_repository.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/smart_back_button.dart';

class ProductListingScreen extends ConsumerWidget {
  const ProductListingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(catalogFilterProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final productsAsync = ref.watch(paginatedCatalogProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text('Catalog'),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          PopupMenuButton<ProductSort>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sort products',
            initialValue: filter.sort,
            onSelected: (sort) => ref
                .read(catalogFilterProvider.notifier)
                .update((f) => f.copyWith(sort: sort)),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: ProductSort.newest,
                child: Text('Newest'),
              ),
              PopupMenuItem(
                value: ProductSort.popular,
                child: Text('Most Popular'),
              ),
              PopupMenuItem(
                value: ProductSort.priceAsc,
                child: Text('Price: Low to High'),
              ),
              PopupMenuItem(
                value: ProductSort.priceDesc,
                child: Text('Price: High to Low'),
              ),
              PopupMenuItem(
                value: ProductSort.topRated,
                child: Text('Top Rated'),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Reset filters',
            onPressed: () => ref.read(catalogFilterProvider.notifier).reset(),
            icon: const Icon(Icons.filter_alt_off_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter bar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('In Stock Only'),
                  selected: filter.onlyInStock,
                  onSelected: (v) => ref
                      .read(catalogFilterProvider.notifier)
                      .update((f) => f.copyWith(onlyInStock: v)),
                ),
                const SizedBox(width: 8),
                ...categoriesAsync.when(
                  loading: () => const [],
                  error: (_, _) => const [],
                  data: (cats) {
                    final topCats =
                        cats.where((c) => c.parentId == null).toList();
                    final selectedExtra = cats
                        .where((c) =>
                            c.id == filter.categoryId && c.parentId != null)
                        .toList();
                    final chips = [...topCats, ...selectedExtra];
                    return chips.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c.name),
                          selected: filter.categoryId == c.id,
                          onSelected: (selected) {
                            ref.read(catalogFilterProvider.notifier).update(
                                  (f) => selected
                                      ? f.copyWith(categoryId: c.id)
                                      : f.copyWith(clearCategory: true),
                                );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: productsAsync.when(
              loading: () => const LoadingView(message: 'Loading products...'),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(paginatedCatalogProvider),
              ),
              data: (pageState) {
                final products = pageState.items;
                if (products.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'No Products Match Filters',
                    subtitle: 'Try clearing your category or stock filter.',
                    actionLabel: 'Reset Filters',
                    onAction: () =>
                        ref.read(catalogFilterProvider.notifier).reset(),
                  );
                }
                return NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.metrics.pixels >=
                        notification.metrics.maxScrollExtent - 280) {
                      ref.read(paginatedCatalogProvider.notifier).loadMore();
                    }
                    return false;
                  },
                  child: RefreshIndicator(
                    onRefresh: () async =>
                        ref.invalidate(paginatedCatalogProvider),
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: ResponsiveProductGrid(
                            products: products,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: pageState.isLoadingMore
                                  ? const CircularProgressIndicator()
                                  : pageState.hasMore
                                      ? OutlinedButton.icon(
                                          onPressed: () => ref
                                              .read(paginatedCatalogProvider
                                                  .notifier)
                                              .loadMore(),
                                          icon: const Icon(Icons.expand_more),
                                          label: Text(
                                            'Load More (${products.length} loaded)',
                                          ),
                                        )
                                      : Text(
                                          'Showing all ${products.length} products',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
