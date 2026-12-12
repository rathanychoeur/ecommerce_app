import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/admin_extras.dart';
import '../models/category.dart';
import '../models/product.dart';
import '../models/review.dart';
import '../models/store_content.dart';

enum ProductSort { newest, priceAsc, priceDesc, popular, topRated }

class CatalogFilter {
  const CatalogFilter({
    this.searchQuery,
    this.categoryId,
    this.minPrice,
    this.maxPrice,
    this.onlyInStock = false,
    this.onlyFeatured = false,
    this.sort = ProductSort.newest,
  });

  final String? searchQuery;
  final String? categoryId;
  final double? minPrice;
  final double? maxPrice;
  final bool onlyInStock;
  final bool onlyFeatured;
  final ProductSort sort;

  CatalogFilter copyWith({
    String? searchQuery,
    String? categoryId,
    bool clearCategory = false,
    double? minPrice,
    double? maxPrice,
    bool clearPriceRange = false,
    bool? onlyInStock,
    bool? onlyFeatured,
    ProductSort? sort,
  }) {
    return CatalogFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      minPrice: clearPriceRange ? null : (minPrice ?? this.minPrice),
      maxPrice: clearPriceRange ? null : (maxPrice ?? this.maxPrice),
      onlyInStock: onlyInStock ?? this.onlyInStock,
      onlyFeatured: onlyFeatured ?? this.onlyFeatured,
      sort: sort ?? this.sort,
    );
  }
}

class CatalogRepository {
  CatalogRepository(this._client);

  final SupabaseClient _client;

  static const String _productSelect =
      '*, categories(*), product_images(*), product_colors(colors(name)), product_sizes(sizes(name)), product_variants(*)';

  Future<List<Category>> fetchCategories({bool activeOnly = true}) async {
    try {
      var query = _client.from('categories').select();
      if (activeOnly) {
        query = query.eq('is_active', true);
      }
      final data = await query.order('sort_order', ascending: true);
      return (data as List)
          .map((e) => Category.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<Product>> fetchProducts([
    CatalogFilter filter = const CatalogFilter(),
    int? limit,
    int offset = 0,
  ]) async {
    try {
      var query = _client
          .from('products')
          .select(_productSelect)
          .eq('is_active', true);

      if (filter.categoryId != null && filter.categoryId!.isNotEmpty) {
        final cats = await fetchCategories(activeOnly: true);
        final allowedIds = _collectDescendantIds(cats, filter.categoryId!);
        query = query.inFilter('category_id', allowedIds);
      }
      if (filter.onlyFeatured) {
        query = query.eq('is_featured', true);
      }
      if (filter.onlyInStock) {
        query = query.gt('stock_quantity', 0);
      }
      if (filter.minPrice != null) {
        query = query.gte('price', filter.minPrice!);
      }
      if (filter.maxPrice != null) {
        query = query.lte('price', filter.maxPrice!);
      }
      if (filter.searchQuery != null && filter.searchQuery!.trim().isNotEmpty) {
        final q = filter.searchQuery!.trim();
        query = query.or(
          'name.ilike.%$q%,description.ilike.%$q%,brand.ilike.%$q%',
        );
      }

      final ordered = switch (filter.sort) {
        ProductSort.priceAsc => query.order('price', ascending: true),
        ProductSort.priceDesc => query.order('price', ascending: false),
        ProductSort.popular => query.order('sales_count', ascending: false),
        ProductSort.topRated => query.order('rating_avg', ascending: false),
        ProductSort.newest => query.order('created_at', ascending: false),
      };

      final data = limit != null
          ? await ordered.range(offset, offset + limit - 1)
          : await ordered;
      return (data as List)
          .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Product> fetchProductById(String productId) async {
    try {
      final data = await _client
          .from('products')
          .select(_productSelect)
          .eq('id', productId)
          .single();
      return Product.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> recordProductView(String productId, {String source = 'catalog'}) async {
    try {
      await _client.rpc(
        'record_product_view',
        params: {'p_product_id': productId, 'p_source': source},
      );
    } catch (_) {
      // View tracking should never interrupt browsing UX
    }
  }

  Future<List<Review>> fetchReviewsForProduct(String productId) async {
    try {
      final data = await _client
          .from('reviews')
          .select('*, profiles!reviews_user_id_fkey(full_name)')
          .eq('product_id', productId)
          .eq('is_approved', true)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => Review.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<bool> canReviewProduct(String productId) async {
    final user = _client.auth.currentUser;
    if (user == null) return false;
    try {
      final res = await _client.rpc(
        'can_review_product',
        params: {'p_product_id': productId},
      );
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> upsertReview({
    required String productId,
    required int rating,
    String? title,
    required String comment,
    List<String> imageUrls = const [],
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AppException('Please sign in to post a review.');
    try {
      await _client.from('reviews').upsert({
        'product_id': productId,
        'user_id': user.id,
        'rating': rating,
        'title': title?.trim().isEmpty == true ? null : title?.trim(),
        'comment': comment.trim(),
        'image_urls': imageUrls,
      }, onConflict: 'product_id,user_id');
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Set<String>> fetchMyHelpfulReviewIds() async {
    final user = _client.auth.currentUser;
    if (user == null) return const {};
    try {
      final data = await _client
          .from('review_helpful_votes')
          .select('review_id')
          .eq('user_id', user.id);
      return (data as List)
          .map((e) => (e as Map)['review_id'] as String)
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  Future<bool> toggleReviewHelpful(String reviewId) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Please sign in to vote reviews helpful.');
    }
    try {
      final existing = await _client
          .from('review_helpful_votes')
          .select('review_id')
          .eq('review_id', reviewId)
          .eq('user_id', user.id)
          .maybeSingle();
      if (existing != null) {
        await _client
            .from('review_helpful_votes')
            .delete()
            .eq('review_id', reviewId)
            .eq('user_id', user.id);
        return false;
      } else {
        await _client.from('review_helpful_votes').insert({
          'review_id': reviewId,
          'user_id': user.id,
        });
        return true;
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  List<String> _collectDescendantIds(List<Category> all, String rootId) {
    final result = <String>{rootId};
    var added = true;
    while (added) {
      added = false;
      for (final c in all) {
        if (c.parentId != null &&
            result.contains(c.parentId) &&
            !result.contains(c.id)) {
          result.add(c.id);
          added = true;
        }
      }
    }
    return result.toList();
  }

  Future<List<StoreBanner>> fetchBanners() async {
    try {
      final data = await _client
          .from('store_banners')
          .select()
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('id', ascending: true);
      return (data as List)
          .map((e) => StoreBanner.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((b) => b.isCurrentlyScheduled)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<StoreServiceItem>> fetchStoreServices() async {
    try {
      final data = await _client
          .from('store_services')
          .select()
          .eq('is_active', true)
          .order('id', ascending: true);
      return (data as List)
          .map((e) =>
              StoreServiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<FaqItem>> fetchFaqs() async {
    try {
      final data = await _client
          .from('faqs')
          .select()
          .eq('is_active', true)
          .order('sort_order', ascending: true);
      return (data as List)
          .map((e) => FaqItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CountryItem>> fetchCountries() async {
    try {
      final data = await _client
          .from('countries')
          .select()
          .order('name', ascending: true);
      return (data as List)
          .map((e) => CountryItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<CouponModel> validateCoupon({
    required String code,
    required double subtotal,
  }) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) {
      throw const AppException('Enter a coupon code.');
    }
    try {
      final data = await _client
          .from('coupons')
          .select()
          .ilike('code', clean)
          .eq('is_active', true)
          .maybeSingle();
      if (data == null) {
        throw AppException('Coupon "$clean" is invalid or inactive.');
      }
      final coupon = CouponModel.fromJson(data);
      if (coupon.startsAt != null && coupon.startsAt!.isAfter(DateTime.now())) {
        throw AppException('Coupon "${coupon.code}" is not active yet.');
      }
      if (coupon.expiresAt != null &&
          coupon.expiresAt!.isBefore(DateTime.now())) {
        throw AppException('Coupon "${coupon.code}" has expired.');
      }
      if (coupon.maxUses != null && coupon.usedCount >= coupon.maxUses!) {
        throw AppException('Coupon "${coupon.code}" reached its usage limit.');
      }
      if (subtotal < coupon.minOrderAmount) {
        throw AppException(
          'Minimum subtotal \$${coupon.minOrderAmount.toStringAsFixed(2)} required for ${coupon.code}.',
        );
      }
      return coupon;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> subscribeNewsletter(String email) async {
    try {
      await _client.from('subscribers').insert({'email': email.trim().toLowerCase()});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CouponModel>> fetchActiveCoupons() async {
    try {
      final data = await _client
          .from('coupons')
          .select()
          .eq('is_active', true)
          .order('discount_value', ascending: false);
      return (data as List)
          .map((e) => CouponModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> recordSearchQuery(String query, {int resultsCount = 0}) async {
    final user = _client.auth.currentUser;
    final clean = query.trim();
    if (user == null || clean.isEmpty) return;
    try {
      await _client.from('search_history').insert({
        'user_id': user.id,
        'query': clean,
        'results_count': resultsCount,
      });
    } catch (_) {
      // Non-blocking AI signal logging
    }
  }

  Future<List<ShippingMethodModel>> fetchShippingMethods() async {
    try {
      final data = await _client
          .from('shipping_methods')
          .select()
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true);
      return (data as List)
          .map((e) =>
              ShippingMethodModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<ShippingRateModel>> fetchShippingRates() async {
    try {
      final data = await _client
          .from('shipping_rates')
          .select()
          .order('country_name', ascending: true);
      return (data as List)
          .map((e) =>
              ShippingRateModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
