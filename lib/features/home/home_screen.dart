import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/env_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/coin_models.dart';
import '../../models/product.dart';
import '../../models/recommended_product.dart';
import '../../models/store_content.dart';
import '../../providers/auth_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/coin_wallet_sheet.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  bool _showSuggestions = false;
  bool _claimingWelcome = false;
  String? _claimingCampaignId;

  static const _trendingTags = [
    'Headphones',
    'Watch',
    'Shoes',
    'Jacket',
    'Monitor',
    'Bag',
  ];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (_searchFocus.hasFocus && !_showSuggestions) {
        setState(() => _showSuggestions = true);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearchPage(String query) {
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).add(trimmed);
      ref
          .read(catalogRepositoryProvider)
          .recordSearchQuery(trimmed);
      ref.invalidate(recommendedProductsProvider);
      ref.read(catalogFilterProvider.notifier).update(
            (f) => f.copyWith(searchQuery: trimmed),
          );
      setState(() => _showSuggestions = false);
      _searchFocus.unfocus();
      context.push('/products');
    } else {
      setState(() => _showSuggestions = false);
      _searchFocus.unfocus();
      context.push('/search');
    }
  }

  Future<void> _claimWelcome() async {
    setState(() => _claimingWelcome = true);
    try {
      final res = await ref.read(coinRepositoryProvider).claimWelcomeCoins();
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Claimed +${res.coinsAwarded} Free Coins! Balance: ${res.coinBalance}',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _claimingWelcome = false);
    }
  }

  Future<void> _claimCampaign(CoinCampaignModel campaign) async {
    setState(() => _claimingCampaignId = campaign.id);
    try {
      final res =
          await ref.read(coinRepositoryProvider).claimCampaign(campaign.id);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinClaimsProvider);
      ref.invalidate(activeCoinCampaignsProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Claimed +${res.coinsAwarded} Coins from "${campaign.title}"!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _claimingCampaignId = null);
    }
  }

  List<Product> _computeSuggestions(
    List<Product> allProducts,
    List<Product> featured,
  ) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final source = allProducts.isNotEmpty ? allProducts : featured;
    if (q.isEmpty) {
      final discounted = source.where((p) => p.hasDiscount).toList();
      final combined = <Product>{
        ...discounted,
        ...featured,
        ...source,
      }.toList();
      return combined.take(8).toList();
    }

    return source
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              (p.brand ?? '').toLowerCase().contains(q) ||
              (p.category?.name ?? '').toLowerCase().contains(q) ||
              p.tags.any((t) => t.toLowerCase().contains(q)),
        )
        .take(8)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final bannersAsync = ref.watch(storeBannersProvider);
    final servicesAsync = ref.watch(storeServicesProvider);
    final featuredAsync = ref.watch(featuredProductsProvider);
    final recommendedAsync = ref.watch(recommendedProductsProvider);
    final allProductsAsync = ref.watch(filteredProductsProvider);
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);
    final uid = ref.watch(currentUserIdProvider);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final campaigns =
        ref.watch(activeCoinCampaignsProvider).asData?.value ?? const [];
    final claimedIds = ref.watch(claimedCampaignIdsProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final recentSearches = ref.watch(recentSearchesProvider);
    final theme = Theme.of(context);

    final allProducts = allProductsAsync.asData?.value ?? const <Product>[];
    final featuredProducts = featuredAsync.asData?.value ?? const <Product>[];
    final suggestions = _computeSuggestions(allProducts, featuredProducts);
    final flashDeals = allProducts
        .where((p) => p.hasDiscount && p.isInStock)
        .take(8)
        .toList();

    final showWelcomeCard = settings.welcomeBonusEnabled &&
        settings.welcomeBonusCoins > 0 &&
        (uid == null || (profile != null && !profile.welcomeCoinClaimed));
    final unclaimedCampaigns =
        campaigns.where((c) => uid == null || !claimedIds.contains(c.id)).toList();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(categoriesProvider);
          ref.invalidate(storeBannersProvider);
          ref.invalidate(storeServicesProvider);
          ref.invalidate(featuredProductsProvider);
          ref.invalidate(recommendedProductsProvider);
          ref.invalidate(filteredProductsProvider);
          ref.invalidate(storeSettingsProvider);
          ref.invalidate(activeCoinCampaignsProvider);
          ref.invalidate(myCoinClaimsProvider);
        },
        child: CustomScrollView(
          slivers: [
            // Vibrant Shopee / Alibaba Sticky Top Header + Interactive Search Bar
            SliverAppBar(
              pinned: true,
              floating: false,
              expandedHeight: 118,
              collapsedHeight: 118,
              toolbarHeight: 54,
              backgroundColor: AppTheme.accentColor,
              foregroundColor: Colors.white,
              flexibleSpace: Container(
                decoration: const BoxDecoration(
                  gradient: AppTheme.commerceGradient,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 10, 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Top Branding + Currency + Coin Wallet + Actions
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.shopping_bag_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                EnvConfig.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17.5,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const CurrencyTogglePill(compact: true),
                            ),
                            const SizedBox(width: 6),
                            const CoinWalletPill(compact: true),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Notifications',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => context.push('/notifications'),
                              icon: Badge.count(
                                count: unreadNotifs,
                                isLabelVisible: unreadNotifs > 0,
                                child: const Icon(
                                  Icons.notifications_outlined,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                            ),
                            if (profile?.isStaffOrAdmin == true)
                              IconButton(
                                tooltip: 'Admin Console',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => context.go('/admin'),
                                icon: const Icon(
                                  Icons.admin_panel_settings_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                          ],
                        ),

                        // Interactive Home Search Bar
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _searchCtrl,
                                  focusNode: _searchFocus,
                                  onTap: () =>
                                      setState(() => _showSuggestions = true),
                                  onChanged: (_) =>
                                      setState(() => _showSuggestions = true),
                                  onSubmitted: _openSearchPage,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: Color(0xFF0F172A),
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Search products, brands, or deals...',
                                    hintStyle: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade500,
                                    ),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: AppTheme.accentColor,
                                      size: 20,
                                    ),
                                    suffixIcon: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_searchCtrl.text.isNotEmpty)
                                          IconButton(
                                            icon: const Icon(Icons.close,
                                                size: 18),
                                            onPressed: () {
                                              _searchCtrl.clear();
                                              setState(() {});
                                            },
                                          ),
                                        IconButton(
                                          tooltip: 'Advanced Search Page',
                                          icon: const Icon(
                                            Icons.tune_rounded,
                                            size: 18,
                                            color: AppTheme.primarySeed,
                                          ),
                                          onPressed: () =>
                                              context.push('/search'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (_showSuggestions) ...[
                              const SizedBox(width: 8),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                onPressed: () {
                                  _searchFocus.unfocus();
                                  setState(() => _showSuggestions = false);
                                },
                                child: const Text(
                                  'Close',
                                  style: TextStyle(fontWeight: FontWeight.w700),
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
            ),

            // Animated Search Suggestions Products Section (expands when clicking search bar!)
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: _showSuggestions
                    ? _SearchSuggestionsSection(
                        query: _searchCtrl.text,
                        recentSearches: recentSearches,
                        trendingTags: _trendingTags,
                        suggestions: suggestions,
                        currencyCode: currencyCode,
                        khrRate: settings.usdToKhrRate,
                        onTapTag: (tag) {
                          _searchCtrl.text = tag;
                          setState(() {});
                        },
                        onClearRecent: () =>
                            ref.read(recentSearchesProvider.notifier).clear(),
                        onSearchAll: () => _openSearchPage(_searchCtrl.text),
                        onTapProduct: (p) {
                          if (_searchCtrl.text.trim().isNotEmpty) {
                            ref
                                .read(recentSearchesProvider.notifier)
                                .add(_searchCtrl.text.trim());
                          }
                          _searchFocus.unfocus();
                          setState(() => _showSuggestions = false);
                          context.push('/products/${p.id}');
                        },
                        onAddToCart: (p) => handleAddToCart(context, ref, p),
                      )
                    : const SizedBox.shrink(),
              ),
            ),

            // Dynamic Banners / Hero Carousel
            SliverToBoxAdapter(
              child: AnimatedEntrance(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: bannersAsync.when(
                    loading: () => _HeroBanner(
                      userName: profile?.fullName,
                      onExplore: () => context.push('/products'),
                      onSearch: () => context.push('/search'),
                    ),
                    error: (_, _) => _HeroBanner(
                      userName: profile?.fullName,
                      onExplore: () => context.push('/products'),
                      onSearch: () => context.push('/search'),
                    ),
                    data: (banners) {
                      if (banners.isEmpty) {
                        return _HeroBanner(
                          userName: profile?.fullName,
                          onExplore: () => context.push('/products'),
                          onSearch: () => context.push('/search'),
                        );
                      }
                      return _BannerCarousel(
                        banners: banners,
                        userName: profile?.fullName,
                      );
                    },
                  ),
                ),
              ),
            ),

            // Welcome Bonus & Festival / Anniversary Free Coin Drops Strip
            if (showWelcomeCard || unclaimedCampaigns.isNotEmpty)
              SliverToBoxAdapter(
                child: AnimatedEntrance(
                  delayMs: 60,
                  child: _CoinDropsBannerStrip(
                    uid: uid,
                    settings: settings,
                    showWelcomeCard: showWelcomeCard,
                    claimingWelcome: _claimingWelcome,
                    onClaimWelcome: uid == null
                        ? () => context.push('/register')
                        : _claimWelcome,
                    campaigns: unclaimedCampaigns,
                    claimingCampaignId: _claimingCampaignId,
                    onClaimCampaign: (c) => uid == null
                        ? context.push('/login')
                        : _claimCampaign(c),
                    onOpenWallet: () => showCoinWalletSheet(context),
                  ),
                ),
              ),

            // Shopee / Alibaba Quick Action Shortcut Icons Row
            SliverToBoxAdapter(
              child: AnimatedEntrance(
                delayMs: 90,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _QuickFeatureIcon(
                            icon: Icons.bolt_rounded,
                            color: AppTheme.accentColor,
                            label: 'Flash Deals',
                            onTap: () => context.push('/deals'),
                          ),
                          _QuickFeatureIcon(
                            icon: Icons.monetization_on_rounded,
                            color: AppTheme.coinGoldDark,
                            label: 'Rewards',
                            badge: unclaimedCampaigns.isNotEmpty || showWelcomeCard
                                ? '!'
                                : null,
                            onTap: () => context.push('/rewards'),
                          ),
                          _QuickFeatureIcon(
                            icon: Icons.account_balance_wallet_rounded,
                            color: AppTheme.primarySeed,
                            label: 'Wallet',
                            onTap: () => context.push('/wallet'),
                          ),
                          _QuickFeatureIcon(
                            icon: Icons.grid_view_rounded,
                            color: const Color(0xFF2563EB),
                            label: 'Categories',
                            onTap: () => context.go('/categories'),
                          ),
                          _QuickFeatureIcon(
                            icon: Icons.receipt_long_rounded,
                            color: const Color(0xFF10B981),
                            label: 'Orders',
                            onTap: () => context.push('/orders'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Flash Deals Section with Admin-Controlled Global Countdown
            if (flashDeals.isNotEmpty && settings.flashSaleActive)
              SliverToBoxAdapter(
                child: AnimatedEntrance(
                  delayMs: 120,
                  child: _FlashDealsSection(
                    deals: flashDeals,
                    settings: settings,
                    currencyCode: currencyCode,
                    khrRate: settings.usdToKhrRate,
                    onViewAll: () => context.push('/deals'),
                  ),
                ),
              ),

            // Top-level Categories strip
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Shop by Category',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/categories'),
                      child: const Text('All Categories'),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 46,
                child: categoriesAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (categories) {
                    final topCats = categories
                        .where((c) => c.parentId == null)
                        .toList();
                    final displayCats =
                        topCats.isNotEmpty ? topCats : categories;
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: displayCats.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cat = displayCats[index];
                        return ActionChip(
                          avatar: const Icon(
                            Icons.category_outlined,
                            size: 16,
                            color: AppTheme.accentColor,
                          ),
                          label: Text(cat.name),
                          onPressed: () {
                            ref.read(catalogFilterProvider.notifier).update(
                                  (f) => f.copyWith(categoryId: cat.id),
                                );
                            context.push('/products');
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),

            // Smart Product Recommendations
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome,
                            size: 20, color: AppTheme.accentColor),
                        const SizedBox(width: 8),
                        Text(
                          'Recommended For You',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ranked by relevance score (0-100) from your views, wishlist, and popularity.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 266,
                child: recommendedAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Recommendations unavailable: $e',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                  data: (recs) {
                    if (recs.isEmpty) {
                      return const Center(
                        child: Text('Browse products to personalize picks.'),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      scrollDirection: Axis.horizontal,
                      itemCount: recs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, index) => AnimatedEntrance(
                        delayMs: index * 35,
                        child: _RecommendationTile(
                          item: recs[index],
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Featured Products
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Featured Mall Picks',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        ref.read(catalogFilterProvider.notifier).reset();
                        context.push('/products');
                      },
                      child: const Text('Browse All'),
                    ),
                  ],
                ),
              ),
            ),
            featuredAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: SizedBox(height: 180, child: LoadingView()),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: ErrorStateView(
                  message: e.toString(),
                  onRetry: () => ref.invalidate(featuredProductsProvider),
                ),
              ),
              data: (products) => SliverToBoxAdapter(
                child: ResponsiveProductGrid(
                  products: products.take(8).toList(),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                ),
              ),
            ),

            // Full Imported Catalog Preview
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Daily Discover',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        ref.read(catalogFilterProvider.notifier).reset();
                        context.push('/products');
                      },
                      child: const Text('View All Products'),
                    ),
                  ],
                ),
              ),
            ),
            allProductsAsync.when(
              loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
              error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
              data: (products) => SliverToBoxAdapter(
                child: ResponsiveProductGrid(
                  products: products.take(12).toList(),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                ),
              ),
            ),

            // Store Services Guarantees
            servicesAsync.when(
              loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
              error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
              data: (services) {
                if (services.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Buyer Protection & Services',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => context.push('/about'),
                              icon: const Icon(Icons.verified_user_outlined,
                                  size: 18),
                              label: const Text('Guide & FAQs'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 112,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: services.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, idx) {
                              final s = services[idx];
                              return SizedBox(
                                width: 210,
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              _serviceIcon(s.iconName),
                                              size: 18,
                                              color: AppTheme.accentColor,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                s.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          s.content,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _NewsletterCard(),
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
          ],
        ),
      ),
    );
  }

  IconData _serviceIcon(String name) {
    return switch (name) {
      'assignment_return' => Icons.assignment_return_outlined,
      'local_shipping' => Icons.local_shipping_outlined,
      'bolt' => Icons.bolt_outlined,
      'lock' => Icons.lock_outline,
      'payments' => Icons.payments_outlined,
      _ => Icons.verified_outlined,
    };
  }
}

class _SearchSuggestionsSection extends StatelessWidget {
  const _SearchSuggestionsSection({
    required this.query,
    required this.recentSearches,
    required this.trendingTags,
    required this.suggestions,
    required this.currencyCode,
    required this.khrRate,
    required this.onTapTag,
    required this.onClearRecent,
    required this.onSearchAll,
    required this.onTapProduct,
    required this.onAddToCart,
  });

  final String query;
  final List<String> recentSearches;
  final List<String> trendingTags;
  final List<Product> suggestions;
  final String currencyCode;
  final double khrRate;
  final ValueChanged<String> onTapTag;
  final VoidCallback onClearRecent;
  final VoidCallback onSearchAll;
  final ValueChanged<Product> onTapProduct;
  final ValueChanged<Product> onAddToCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = query.trim();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppTheme.accentColor.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded,
                  size: 18, color: AppTheme.accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  trimmed.isEmpty
                      ? 'Search Suggestions'
                      : 'Search Suggestions for "$trimmed"',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onSearchAll,
                icon: const Icon(Icons.search, size: 16),
                label: Text(trimmed.isEmpty ? 'Full Search' : 'See All'),
              ),
            ],
          ),
          if (recentSearches.isNotEmpty && trimmed.isEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Searches',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                GestureDetector(
                  onTap: onClearRecent,
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: recentSearches
                  .map(
                    (s) => ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.history, size: 14),
                      label: Text(s, style: const TextStyle(fontSize: 12)),
                      onPressed: () => onTapTag(s),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Popular Keywords',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: trendingTags
                .map(
                  (tag) => ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(
                      Icons.local_fire_department_rounded,
                      size: 14,
                      color: AppTheme.accentColor,
                    ),
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    onPressed: () => onTapTag(tag),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          Text(
            trimmed.isEmpty ? 'Suggested Products' : 'Matching Products',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (suggestions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No suggested products matched your keywords.'),
            )
          else
            SizedBox(
              height: 174,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final p = suggestions[idx];
                  return SizedBox(
                    width: 136,
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onTapProduct(p),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  AppNetworkImage(imageUrl: p.primaryImageUrl),
                                  if (p.hasDiscount)
                                    Positioned(
                                      top: 4,
                                      left: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.accentColor,
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          '-${p.discountPercent}%',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(7),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              AppFormatters.displayMoney(
                                                p.price,
                                                currencyCode: currencyCode,
                                                khrRate: khrRate,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w900,
                                                color: AppTheme.accentColor,
                                              ),
                                            ),
                                            if (p.hasDiscount)
                                              Text(
                                                AppFormatters.displayMoney(
                                                  p.compareAtPrice!,
                                                  currencyCode: currencyCode,
                                                  khrRate: khrRate,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.grey.shade600,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      InkWell(
                                        onTap: p.isInStock
                                            ? () => onAddToCart(p)
                                            : null,
                                        child: Icon(
                                          Icons.add_shopping_cart_rounded,
                                          size: 16,
                                          color: p.isInStock
                                              ? AppTheme.accentColor
                                              : Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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

class _CoinDropsBannerStrip extends StatelessWidget {
  const _CoinDropsBannerStrip({
    required this.uid,
    required this.settings,
    required this.showWelcomeCard,
    required this.claimingWelcome,
    required this.onClaimWelcome,
    required this.campaigns,
    required this.claimingCampaignId,
    required this.onClaimCampaign,
    required this.onOpenWallet,
  });

  final String? uid;
  final StoreSettingsModel settings;
  final bool showWelcomeCard;
  final bool claimingWelcome;
  final VoidCallback onClaimWelcome;
  final List<CoinCampaignModel> campaigns;
  final String? claimingCampaignId;
  final ValueChanged<CoinCampaignModel> onClaimCampaign;
  final VoidCallback onOpenWallet;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        children: [
          if (showWelcomeCard)
            Container(
              width: 318,
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: AppTheme.goldGradient,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.coinGold.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.card_giftcard_rounded,
                      color: AppTheme.coinGoldDark,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          settings.welcomeBonusTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF451A03),
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          uid == null
                              ? 'Sign up & claim +${settings.welcomeBonusCoins} Coins'
                              : '+${settings.welcomeBonusCoins} Free Coins ready to claim!',
                          style: const TextStyle(
                            color: Color(0xFF78350F),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF451A03),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: claimingWelcome ? null : onClaimWelcome,
                    child: Text(
                      claimingWelcome
                          ? '...'
                          : (uid == null ? 'Sign Up' : 'Claim'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ...campaigns.map(
            (c) => Container(
              width: 318,
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: AppTheme.navyGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.coinGold.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.celebration_rounded,
                      color: AppTheme.coinGold,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          c.badgeText,
                          style: const TextStyle(
                            color: AppTheme.coinGold,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          '+${c.coinAmount} Free Coins',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.coinGold,
                      foregroundColor: const Color(0xFF451A03),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: claimingCampaignId == c.id
                        ? null
                        : () => onClaimCampaign(c),
                    child: Text(
                      claimingCampaignId == c.id ? '...' : 'Claim',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickFeatureIcon extends StatelessWidget {
  const _QuickFeatureIcon({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                if (badge != null)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: const BoxDecoration(
                        color: AppTheme.accentColor,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlashDealsSection extends StatefulWidget {
  const _FlashDealsSection({
    required this.deals,
    required this.settings,
    required this.currencyCode,
    required this.khrRate,
    required this.onViewAll,
  });

  final List<Product> deals;
  final StoreSettingsModel settings;
  final String currencyCode;
  final double khrRate;
  final VoidCallback onViewAll;

  @override
  State<_FlashDealsSection> createState() => _FlashDealsSectionState();
}

class _FlashDealsSectionState extends State<_FlashDealsSection> {
  late Timer _timer;
  Duration _remaining = Duration.zero;

  Duration _computeRemaining() {
    final ends = widget.settings.flashSaleEndsAt;
    if (ends == null) return const Duration(hours: 6);
    final diff = ends.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  @override
  void initState() {
    super.initState();
    _remaining = _computeRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _remaining = _computeRemaining());
    });
  }

  @override
  void didUpdateWidget(covariant _FlashDealsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.flashSaleEndsAt != widget.settings.flashSaleEndsAt) {
      _remaining = _computeRemaining();
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final hours = _pad(_remaining.inHours);
    final mins = _pad(_remaining.inMinutes % 60);
    final secs = _pad(_remaining.inSeconds % 60);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: Theme.of(context).brightness == Brightness.dark
                      ? const [Color(0xFF3A1614), Color(0xFF1F1622)]
                      : const [Color(0xFFFFECE6), Color(0xFFFFF5F2)],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.flash_on_rounded,
                      color: AppTheme.accentColor, size: 22),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.settings.flashSaleTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.accentColor,
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _TimeBox(hours),
                        const Text(':', style: TextStyle(fontWeight: FontWeight.w900)),
                        _TimeBox(mins),
                        const Text(':', style: TextStyle(fontWeight: FontWeight.w900)),
                        _TimeBox(secs),
                      ],
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: widget.onViewAll,
                    child: const Text('See All'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 185,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                scrollDirection: Axis.horizontal,
                itemCount: widget.deals.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final p = widget.deals[idx];
                  return SizedBox(
                    width: 126,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => context.push('/products/${p.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AppNetworkImage(
                                  imageUrl: p.primaryImageUrl,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppTheme.accentColor,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '-${p.discountPercent}%',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  AppFormatters.displayMoney(
                                    p.price,
                                    currencyCode: widget.currencyCode,
                                    khrRate: widget.khrRate,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.accentColor,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              if (p.hasDiscount) ...[
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    AppFormatters.displayMoney(
                                      p.compareAtPrice!,
                                      currencyCode: widget.currencyCode,
                                      khrRate: widget.khrRate,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey.shade600,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.accentColor : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w900,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.banners, this.userName});
  final List<StoreBanner> banners;
  final String? userName;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  final _ctrl = PageController();
  int _index = 0;
  Timer? _autoPlayTimer;

  @override
  void initState() {
    super.initState();
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant _BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) {
      if (_index >= widget.banners.length) _index = 0;
      _startAutoPlay();
    }
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    if (widget.banners.length <= 1) return;
    _autoPlayTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_ctrl.hasClients || widget.banners.length <= 1) return;
      final next = (_index + 1) % widget.banners.length;
      _ctrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _goToPage(int page) {
    if (!_ctrl.hasClients) return;
    _ctrl.animateToPage(
      page,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleBannerTap(BuildContext context, String rawUrl) {
    final route = rawUrl.trim().isEmpty ? '/products' : rawUrl.trim();
    const shellRoutes = {'/home', '/categories', '/cart', '/wishlist', '/profile'};
    if (shellRoutes.contains(route)) {
      context.go(route);
    } else if (route.startsWith('/')) {
      context.push(route);
    } else {
      context.push('/products');
    }
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            children: [
              PageView.builder(
                controller: _ctrl,
                itemCount: widget.banners.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, idx) {
                  final b = widget.banners[idx];
                  final hasImage =
                      b.imageUrl != null && b.imageUrl!.trim().isNotEmpty;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasImage)
                          AppNetworkImage(imageUrl: b.imageUrl)
                        else
                          Container(
                            decoration: BoxDecoration(
                              gradient: idx % 2 == 0
                                  ? AppTheme.navyGradient
                                  : AppTheme.commerceGradient,
                            ),
                          ),
                        if (hasImage)
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.black.withValues(alpha: 0.72),
                                  Colors.black.withValues(alpha: 0.25),
                                ],
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (idx == 0 &&
                                  widget.userName != null &&
                                  widget.userName!.trim().isNotEmpty)
                                Text(
                                  'Hi ${widget.userName!.split(' ').first},',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              Text(
                                b.heading,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 520),
                                child: Text(
                                  b.content,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.accentColor,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () =>
                                    _handleBannerTap(context, b.buttonUrl),
                                child: Text(b.buttonText),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              if (widget.banners.length > 1)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Row(
                    children: [
                      Material(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: const CircleBorder(),
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          color: Colors.white,
                          onPressed: () => _goToPage(
                            (_index - 1 + widget.banners.length) %
                                widget.banners.length,
                          ),
                          icon: const Icon(Icons.chevron_left),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Material(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: const CircleBorder(),
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          color: Colors.white,
                          onPressed: () =>
                              _goToPage((_index + 1) % widget.banners.length),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (widget.banners.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.banners.length,
              (i) => GestureDetector(
                onTap: () => _goToPage(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: _index == i ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _index == i
                        ? AppTheme.accentColor
                        : Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    this.userName,
    required this.onExplore,
    required this.onSearch,
  });

  final String? userName;
  final VoidCallback onExplore;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final greeting = (userName != null && userName!.trim().isNotEmpty)
        ? 'Welcome back, ${userName!.split(' ').first}'
        : 'Shop Smarter with AuraStore';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: AppTheme.navyGradient,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'PAY IN USD OR KHR • EARN & SPEND AURA COINS',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            greeting,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Explore real-time inventory across electronics, fashion, home essentials, and accessories.',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accentColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: onExplore,
                child: const Text('Shop All Products'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                onPressed: onSearch,
                icon: const Icon(Icons.search, size: 18),
                label: const Text('Search Catalog'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecommendationTile extends StatelessWidget {
  const _RecommendationTile({
    required this.item,
    required this.currencyCode,
    required this.khrRate,
  });

  final RecommendedProduct item;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 196,
      child: InteractiveScaleCard(
        onTap: () => context.push('/products/${item.id}'),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/products/${item.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 118,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AppNetworkImage(imageUrl: item.primaryImageUrl),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Tooltip(
                          message: item.explanationSummary,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primarySeed.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Score ${item.relevanceScore.toStringAsFixed(0)}/100',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.explanationSummary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppFormatters.displayMoney(
                          item.price,
                          currencyCode: currencyCode,
                          khrRate: khrRate,
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: AppTheme.accentColor,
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
    );
  }
}

class _NewsletterCard extends ConsumerStatefulWidget {
  const _NewsletterCard();

  @override
  ConsumerState<_NewsletterCard> createState() => _NewsletterCardState();
}

class _NewsletterCardState extends ConsumerState<_NewsletterCard> {
  final _emailCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _subscribe() async {
    final err = AppValidators.email(_emailCtrl.text);
    if (err != null) {
      AppSnackbars.showError(context, err);
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref
          .read(catalogRepositoryProvider)
          .subscribeNewsletter(_emailCtrl.text);
      _emailCtrl.clear();
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Subscribed to AuraStore updates & coupon drops!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 340,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Subscribe for Exclusive Coupons & Drops',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Try code WELCOME10 at checkout or claim free Aura Coins in your Wallet!',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 320,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        hintText: 'Enter your email...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentColor,
                    ),
                    onPressed: _submitting ? null : _subscribe,
                    child: Text(_submitting ? '...' : 'Subscribe'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
