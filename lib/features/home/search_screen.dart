import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../models/product.dart';
import '../../providers/auth_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../repositories/catalog_repository.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/smart_back_button.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  List<Product> _results = const [];
  bool _loading = false;
  String? _error;
  bool _hasSearched = false;

  static const _hotKeywords = [
    'Headphones',
    'Watch',
    'Sunglasses',
    'Shoes',
    'Jacket',
    'Monitor',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const [];
        _hasSearched = false;
        _error = null;
      });
      return;
    }

    await ref.read(recentSearchesProvider.notifier).add(trimmed);

    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
    });

    try {
      final items = await ref.read(catalogRepositoryProvider).fetchProducts(
            CatalogFilter(searchQuery: trimmed),
          );
      await ref
          .read(catalogRepositoryProvider)
          .recordSearchQuery(trimmed, resultsCount: items.length);
      ref.invalidate(recommendedProductsProvider);
      if (mounted) setState(() => _results = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentSearchesProvider);
    final allProducts =
        ref.watch(filteredProductsProvider).asData?.value ?? const <Product>[];
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final q = _searchController.text.trim().toLowerCase();

    final liveSuggestions = (q.isEmpty
            ? allProducts.where((p) => p.hasDiscount || p.isFeatured)
            : allProducts.where(
                (p) =>
                    p.name.toLowerCase().contains(q) ||
                    (p.brand ?? '').toLowerCase().contains(q),
              ))
        .take(6)
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: TextField(
          controller: _searchController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          decoration: InputDecoration(
            hintText: 'Search products, brands...',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      _search('');
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          IconButton(
            onPressed: () => _search(_searchController.text),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView(message: 'Searching catalog...')
          : _error != null
              ? ErrorStateView(
                  message: _error!,
                  onRetry: () => _search(_searchController.text),
                )
              : !_hasSearched
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (recent.isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Recent Searches',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              TextButton(
                                onPressed: () => ref
                                    .read(recentSearchesProvider.notifier)
                                    .clear(),
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: recent
                                .map(
                                  (r) => ActionChip(
                                    avatar: const Icon(Icons.history, size: 16),
                                    label: Text(r),
                                    onPressed: () {
                                      _searchController.text = r;
                                      _search(r);
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 16),
                        ],
                        const Text(
                          'Trending Keywords',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _hotKeywords
                              .map(
                                (kw) => ActionChip(
                                  avatar: const Icon(
                                    Icons.local_fire_department_rounded,
                                    size: 16,
                                    color: AppTheme.accentColor,
                                  ),
                                  label: Text(kw),
                                  onPressed: () {
                                    _searchController.text = kw;
                                    _search(kw);
                                  },
                                ),
                              )
                              .toList(),
                        ),
                        if (liveSuggestions.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const Text(
                            'Search Suggestions — Products',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...liveSuggestions.map(
                            (p) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                onTap: () => context.push('/products/${p.id}'),
                                leading: AppNetworkImage(
                                  imageUrl: p.primaryImageUrl,
                                  width: 52,
                                  height: 52,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                title: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  AppFormatters.displayMoney(
                                    p.price,
                                    currencyCode: currencyCode,
                                    khrRate: settings.usdToKhrRate,
                                  ),
                                  style: const TextStyle(
                                    color: AppTheme.accentColor,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : _results.isEmpty
                      ? EmptyStateView(
                          icon: Icons.search_off,
                          title: 'No Matching Products',
                          subtitle:
                              'No active products matched "${_searchController.text.trim()}".',
                        )
                      : ResponsiveProductGrid(products: _results),
    );
  }
}
