import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/admin_dashboard_stats.dart';
import '../models/admin_extras.dart';
import '../models/category.dart';
import '../models/coin_models.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../models/product.dart';
import '../models/profile.dart';
import '../models/review.dart';
import '../models/store_content.dart';
import '../models/wallet_models.dart';

class AdminRepository {
  AdminRepository(this._client);

  final SupabaseClient _client;

  Future<AdminDashboardStats> fetchDashboardStats() async {
    try {
      final data = await _client.rpc('get_admin_dashboard_stats');
      return AdminDashboardStats.fromJson(Map<String, dynamic>.from(data as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // PRODUCTS & IMAGES
  // -------------------------------------------------------------------------
  static const String _adminProductSelect =
      '*, categories(*), product_images(*), product_colors(colors(name)), product_sizes(sizes(name)), product_variants(*)';

  Future<List<Product>> fetchAllProducts({
    int? limit,
    int offset = 0,
  }) async {
    try {
      final q = _client
          .from('products')
          .select(_adminProductSelect)
          .order('created_at', ascending: false);
      final data = limit != null ? await q.range(offset, offset + limit - 1) : await q;
      return (data as List)
          .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Product> upsertProduct({
    String? id,
    required String? categoryId,
    required String name,
    required String slug,
    String? sku,
    String? brand,
    required String description,
    required double price,
    double? compareAtPrice,
    required int stockQuantity,
    int lowStockThreshold = 5,
    required bool isActive,
    required bool isFeatured,
    List<String> tags = const [],
    List<int>? colorIds,
    List<int>? sizeIds,
    List<ProductVariantInput>? variants,
  }) async {
    try {
      final payload = {
        'category_id': categoryId,
        'name': name.trim(),
        'slug': slug.trim(),
        'sku': sku?.trim().isEmpty == true ? null : sku?.trim(),
        'brand': brand?.trim().isEmpty == true ? null : brand?.trim(),
        'description': description.trim(),
        'price': price,
        'compare_at_price': compareAtPrice,
        'stock_quantity': stockQuantity,
        'low_stock_threshold': lowStockThreshold,
        'tags': tags,
        'is_active': isActive,
        'is_featured': isFeatured,
      };

      final Map<String, dynamic> data;
      if (id == null) {
        data = await _client
            .from('products')
            .insert(payload)
            .select(_adminProductSelect)
            .single();
      } else {
        data = await _client
            .from('products')
            .update(payload)
            .eq('id', id)
            .select(_adminProductSelect)
            .single();
      }

      final productId = data['id'] as String;

      if (colorIds != null) {
        await _client.from('product_colors').delete().eq('product_id', productId);
        if (colorIds.isNotEmpty) {
          await _client.from('product_colors').insert([
            for (final cid in colorIds)
              {'product_id': productId, 'color_id': cid},
          ]);
        }
      }

      if (sizeIds != null) {
        await _client.from('product_sizes').delete().eq('product_id', productId);
        if (sizeIds.isNotEmpty) {
          await _client.from('product_sizes').insert([
            for (final sid in sizeIds)
              {'product_id': productId, 'size_id': sid},
          ]);
        }
      }

      if (variants != null) {
        await _client.from('product_variants').delete().eq('product_id', productId);
        if (variants.isNotEmpty) {
          await _client.from('product_variants').insert([
            for (final v in variants)
              {
                'product_id': productId,
                'size_name': v.sizeName.trim(),
                'color_name': v.colorName.trim(),
                'stock_quantity': v.stockQuantity,
                'price_override': v.priceOverride,
                'sku': v.sku?.trim().isEmpty == true ? null : v.sku?.trim(),
                'is_active': v.isActive,
              },
          ]);
        }
      }

      if (colorIds != null || sizeIds != null || variants != null) {
        final refreshed = await _client
            .from('products')
            .select(_adminProductSelect)
            .eq('id', productId)
            .single();
        return Product.fromJson(refreshed);
      }

      return Product.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateStockQuantity({
    required String productId,
    required int stockQuantity,
  }) async {
    if (stockQuantity < 0) {
      throw const AppException('Stock cannot be negative.');
    }
    try {
      await _client
          .from('products')
          .update({'stock_quantity': stockQuantity})
          .eq('id', productId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> toggleProductActive({
    required String productId,
    required bool isActive,
  }) async {
    try {
      await _client
          .from('products')
          .update({'is_active': isActive})
          .eq('id', productId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<String> safeDeleteProduct(String productId) async {
    try {
      final res = await _client.rpc(
        'safe_delete_product',
        params: {'p_product_id': productId},
      );
      final map = Map<String, dynamic>.from(res as Map);
      return (map['message'] ?? 'Done') as String;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> addProductImageRecord({
    required String productId,
    required String imageUrl,
    String? storagePath,
    bool isPrimary = false,
    int sortOrder = 0,
  }) async {
    try {
      await _client.from('product_images').insert({
        'product_id': productId,
        'image_url': imageUrl,
        'storage_path': storagePath,
        'is_primary': isPrimary,
        'sort_order': sortOrder,
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteProductImageRecord(String imageId) async {
    try {
      await _client.from('product_images').delete().eq('id', imageId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // CATEGORIES
  // -------------------------------------------------------------------------
  Future<List<Category>> fetchAllCategories() async {
    try {
      final data = await _client
          .from('categories')
          .select()
          .order('sort_order', ascending: true);
      return (data as List)
          .map((e) => Category.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> upsertCategory({
    String? id,
    String? parentId,
    required String name,
    required String slug,
    String? description,
    String? iconName,
    int sortOrder = 0,
    bool isActive = true,
  }) async {
    try {
      final payload = {
        'parent_id': parentId,
        'name': name.trim(),
        'slug': slug.trim(),
        'description': description?.trim(),
        'icon_name': iconName,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
      if (id == null) {
        await _client.from('categories').insert(payload);
      } else {
        await _client.from('categories').update(payload).eq('id', id);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteCategory(String categoryId) async {
    try {
      await _client.from('categories').delete().eq('id', categoryId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // ORDERS & PAYMENTS
  // -------------------------------------------------------------------------
  Future<List<OrderModel>> fetchAllOrders({
    int? limit,
    int offset = 0,
  }) async {
    try {
      final q = _client
          .from('orders')
          .select('*, profiles!orders_user_id_fkey(full_name, email), order_items(*), payments(*)')
          .order('created_at', ascending: false);
      final data = limit != null ? await q.range(offset, offset + limit - 1) : await q;
      return (data as List)
          .map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required String status,
    String? trackingNumber,
  }) async {
    try {
      await _client.rpc(
        'admin_update_order_status',
        params: {
          'p_order_id': orderId,
          'p_status': status,
          'p_tracking_number': trackingNumber,
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<PaymentModel>> fetchAllPayments() async {
    try {
      final data = await _client
          .from('payments')
          .select('*, orders(order_number)')
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => PaymentModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> verifyPayment({
    required String paymentId,
    required String status,
    String? transactionReference,
    String? failureReason,
  }) async {
    try {
      await _client.rpc(
        'admin_verify_payment',
        params: {
          'p_payment_id': paymentId,
          'p_status': status,
          'p_transaction_reference': transactionReference,
          'p_failure_reason': failureReason,
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // CUSTOMERS & REVIEWS
  // -------------------------------------------------------------------------
  Future<List<Profile>> fetchAllCustomers() async {
    try {
      final data = await _client
          .from('profiles')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => Profile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> setUserActiveStatus({
    required String userId,
    required bool isActive,
  }) async {
    try {
      await _client
          .from('profiles')
          .update({'is_active': isActive})
          .eq('id', userId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<Review>> fetchAllReviews() async {
    try {
      final data = await _client
          .from('reviews')
          .select('*, profiles!reviews_user_id_fkey(full_name), products(name)')
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => Review.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> moderateReview({
    required String reviewId,
    required bool isApproved,
    String? adminNote,
  }) async {
    try {
      await _client.from('reviews').update({
        'is_approved': isApproved,
        'admin_note': adminNote?.trim().isEmpty == true ? null : adminNote?.trim(),
      }).eq('id', reviewId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // COUPONS, SUBSCRIBERS, SHIPPING RATES, ATTRIBUTES & STORE CONTENT
  // -------------------------------------------------------------------------
  Future<List<CouponModel>> fetchCoupons() async {
    try {
      final data = await _client
          .from('coupons')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => CouponModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> upsertCoupon({
    String? id,
    required String code,
    required String description,
    required String discountType,
    required double discountValue,
    required double minOrderAmount,
    int? maxUses,
    DateTime? startsAt,
    DateTime? expiresAt,
    required bool isActive,
  }) async {
    try {
      final payload = {
        'code': code.trim().toUpperCase(),
        'description': description.trim(),
        'discount_type': discountType,
        'discount_value': discountValue,
        'min_order_amount': minOrderAmount,
        'max_uses': maxUses,
        'starts_at': startsAt?.toUtc().toIso8601String(),
        'expires_at': expiresAt?.toUtc().toIso8601String(),
        'is_active': isActive,
      };
      if (id == null) {
        await _client.from('coupons').insert(payload);
      } else {
        await _client.from('coupons').update(payload).eq('id', id);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteCoupon(String id) async {
    try {
      await _client.from('coupons').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<SubscriberModel>> fetchSubscribers() async {
    try {
      final data = await _client
          .from('subscribers')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              SubscriberModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> toggleSubscriber(String id, bool isActive) async {
    try {
      await _client
          .from('subscribers')
          .update({'is_active': isActive})
          .eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteSubscriber(String id) async {
    try {
      await _client.from('subscribers').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<ShippingMethodModel>> fetchAllShippingMethods() async {
    try {
      final data = await _client
          .from('shipping_methods')
          .select()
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

  Future<void> upsertShippingMethod({
    String? id,
    required String code,
    required String name,
    required String description,
    required double price,
    double? freeOverAmount,
    required int estimatedDaysMin,
    required int estimatedDaysMax,
    required int sortOrder,
    required bool isActive,
  }) async {
    try {
      final payload = {
        'code': code.trim().toLowerCase(),
        'name': name.trim(),
        'description': description.trim(),
        'price': price,
        'free_over_amount': freeOverAmount,
        'estimated_days_min': estimatedDaysMin,
        'estimated_days_max': estimatedDaysMax,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
      if (id == null) {
        await _client.from('shipping_methods').insert(payload);
      } else {
        await _client.from('shipping_methods').update(payload).eq('id', id);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteShippingMethod(String id) async {
    try {
      await _client.from('shipping_methods').delete().eq('id', id);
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
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> upsertShippingRate({
    String? id,
    int? countryId,
    required String countryName,
    required double amount,
    bool isDefaultFallback = false,
  }) async {
    try {
      final payload = {
        'country_id': countryId,
        'country_name': countryName.trim(),
        'amount': amount,
        'is_default_fallback': isDefaultFallback,
      };
      if (id == null) {
        await _client.from('shipping_rates').insert(payload);
      } else {
        await _client.from('shipping_rates').update(payload).eq('id', id);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteShippingRate(String id) async {
    try {
      await _client.from('shipping_rates').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<AttributeOption>> fetchColors() async {
    final data =
        await _client.from('colors').select().order('id', ascending: true);
    return (data as List)
        .map((e) => AttributeOption.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> addColor(int nextId, String name) async {
    try {
      await _client.from('colors').insert({'id': nextId, 'name': name.trim()});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteColor(int id) async {
    try {
      await _client.from('colors').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<AttributeOption>> fetchSizes() async {
    final data =
        await _client.from('sizes').select().order('id', ascending: true);
    return (data as List)
        .map((e) => AttributeOption.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> addSize(int nextId, String name) async {
    try {
      await _client.from('sizes').insert({'id': nextId, 'name': name.trim()});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteSize(int id) async {
    try {
      await _client.from('sizes').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<StoreBanner>> fetchAllBanners() async {
    final data = await _client
        .from('store_banners')
        .select()
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    return (data as List)
        .map((e) => StoreBanner.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> upsertBanner({
    required int id,
    required String heading,
    required String content,
    required String buttonText,
    required String buttonUrl,
    String? imageUrl,
    String? storagePath,
    int sortOrder = 0,
    bool isActive = true,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    try {
      await _client.from('store_banners').upsert({
        'id': id,
        'heading': heading.trim(),
        'content': content.trim(),
        'button_text': buttonText.trim(),
        'button_url': buttonUrl.trim().isEmpty ? '/products' : buttonUrl.trim(),
        'image_url': imageUrl?.trim().isEmpty == true ? null : imageUrl?.trim(),
        'storage_path': storagePath,
        'sort_order': sortOrder,
        'is_active': isActive,
        'starts_at': startsAt?.toUtc().toIso8601String(),
        'ends_at': endsAt?.toUtc().toIso8601String(),
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteBanner(int id) async {
    try {
      await _client.from('store_banners').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<StoreServiceItem>> fetchAllServices() async {
    final data = await _client
        .from('store_services')
        .select()
        .order('id', ascending: true);
    return (data as List)
        .map((e) =>
            StoreServiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> upsertService({
    required int id,
    required String title,
    required String content,
    String iconName = 'verified',
    bool isActive = true,
  }) async {
    try {
      await _client.from('store_services').upsert({
        'id': id,
        'title': title.trim(),
        'content': content.trim(),
        'icon_name': iconName,
        'is_active': isActive,
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<FaqItem>> fetchAllFaqs() async {
    final data = await _client
        .from('faqs')
        .select()
        .order('sort_order', ascending: true);
    return (data as List)
        .map((e) => FaqItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> upsertFaq({
    required int id,
    required String title,
    required String content,
    int sortOrder = 0,
    bool isActive = true,
  }) async {
    try {
      await _client.from('faqs').upsert({
        'id': id,
        'title': title.trim(),
        'content': content.trim(),
        'sort_order': sortOrder,
        'is_active': isActive,
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CountryItem>> fetchCountries() async {
    final data = await _client
        .from('countries')
        .select()
        .order('name', ascending: true);
    return (data as List)
        .map((e) => CountryItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // -------------------------------------------------------------------------
  // STORE SETTINGS, CURRENCY RATE, COINS & FESTIVAL CAMPAIGNS
  // -------------------------------------------------------------------------
  Future<StoreSettingsModel> fetchStoreSettings() async {
    try {
      final data = await _client
          .from('store_settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (data == null) return const StoreSettingsModel();
      return StoreSettingsModel.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateStoreSettings({
    required double usdToKhrRate,
    required int coinsPerUsd,
    required bool welcomeBonusEnabled,
    required int welcomeBonusCoins,
    required String welcomeBonusTitle,
    String? storeName,
    String? storeEmail,
    String? storePhone,
    String? storeAddress,
    String? bakongAccountId,
    String? bakongMerchantName,
    bool? codEnabled,
    bool? khqrEnabled,
    bool? walletEnabled,
    String? flashSaleTitle,
    String? flashSaleSubtitle,
    bool? flashSaleActive,
    DateTime? flashSaleEndsAt,
    String? flashSalePromoBadge,
  }) async {
    if (usdToKhrRate <= 0 || coinsPerUsd <= 0 || welcomeBonusCoins < 0) {
      throw const AppException('Invalid exchange rate or coin setting.');
    }
    try {
      final payload = <String, dynamic>{
        'id': 1,
        'usd_to_khr_rate': usdToKhrRate,
        'coins_per_usd': coinsPerUsd,
        'welcome_bonus_enabled': welcomeBonusEnabled,
        'welcome_bonus_coins': welcomeBonusCoins,
        'welcome_bonus_title': welcomeBonusTitle.trim(),
      };
      if (storeName != null) payload['store_name'] = storeName.trim();
      if (storeEmail != null) payload['store_email'] = storeEmail.trim();
      if (storePhone != null) payload['store_phone'] = storePhone.trim();
      if (storeAddress != null) payload['store_address'] = storeAddress.trim();
      if (bakongAccountId != null) {
        payload['bakong_account_id'] = bakongAccountId.trim();
      }
      if (bakongMerchantName != null) {
        payload['bakong_merchant_name'] = bakongMerchantName.trim();
      }
      if (codEnabled != null) payload['cod_enabled'] = codEnabled;
      if (khqrEnabled != null) payload['khqr_enabled'] = khqrEnabled;
      if (walletEnabled != null) payload['wallet_enabled'] = walletEnabled;
      if (flashSaleTitle != null) {
        payload['flash_sale_title'] = flashSaleTitle.trim();
      }
      if (flashSaleSubtitle != null) {
        payload['flash_sale_subtitle'] = flashSaleSubtitle.trim();
      }
      if (flashSaleActive != null) {
        payload['flash_sale_active'] = flashSaleActive;
      }
      if (flashSaleEndsAt != null) {
        payload['flash_sale_ends_at'] = flashSaleEndsAt.toUtc().toIso8601String();
      }
      if (flashSalePromoBadge != null) {
        payload['flash_sale_promo_badge'] = flashSalePromoBadge.trim();
      }

      await _client.from('store_settings').upsert(payload);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // WALLET APPROVALS, REFUNDS, STAFF ROLES & NOTIFICATIONS
  // -------------------------------------------------------------------------
  Future<List<WalletDepositModel>> fetchAllWalletDeposits() async {
    try {
      final data = await _client
          .from('wallet_deposits')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              WalletDepositModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<WalletWithdrawalModel>> fetchAllWalletWithdrawals() async {
    try {
      final data = await _client
          .from('wallet_withdrawals')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => WalletWithdrawalModel.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> reviewWalletDeposit({
    required String depositId,
    required bool approve,
    String? note,
  }) async {
    try {
      await _client.rpc(
        'admin_review_wallet_deposit',
        params: {
          'p_deposit_id': depositId,
          'p_approve': approve,
          'p_note': note?.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> reviewWalletWithdrawal({
    required String withdrawalId,
    required bool approve,
    String? note,
  }) async {
    try {
      await _client.rpc(
        'admin_review_wallet_withdrawal',
        params: {
          'p_withdrawal_id': withdrawalId,
          'p_approve': approve,
          'p_note': note?.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> refundOrderToWallet({
    required String orderId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_refund_order_to_wallet',
        params: {
          'p_order_id': orderId,
          'p_reason': reason.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateUserRole({
    required String userId,
    required String role,
    required List<String> permissions,
    required bool isActive,
  }) async {
    try {
      await _client.rpc(
        'admin_update_user_role',
        params: {
          'p_user_id': userId,
          'p_role': role,
          'p_permissions': permissions,
          'p_is_active': isActive,
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> sendNotification({
    required String title,
    required String body,
    String type = 'promo',
    String? targetUserId,
  }) async {
    try {
      final res = await _client.rpc(
        'admin_send_notification',
        params: {
          'p_title': title.trim(),
          'p_body': body.trim(),
          'p_type': type,
          'p_target_user_id': targetUserId,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      return (map['sent_count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CoinCampaignModel>> fetchAllCoinCampaigns() async {
    try {
      final data = await _client
          .from('coin_campaigns')
          .select()
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              CoinCampaignModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> upsertCoinCampaign({
    String? id,
    required String title,
    required String description,
    required String campaignType,
    required int coinAmount,
    required String badgeText,
    int? maxClaims,
    required bool isActive,
  }) async {
    try {
      final payload = {
        'title': title.trim(),
        'description': description.trim(),
        'campaign_type': campaignType,
        'coin_amount': coinAmount,
        'badge_text': badgeText.trim().isEmpty ? 'FREE COINS' : badgeText.trim(),
        'max_claims': maxClaims,
        'is_active': isActive,
      };
      if (id == null) {
        await _client.from('coin_campaigns').insert(payload);
      } else {
        await _client.from('coin_campaigns').update(payload).eq('id', id);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteCoinCampaign(String id) async {
    try {
      await _client.from('coin_campaigns').delete().eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> grantUserCoins({
    required String userId,
    required int coins,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_grant_coins',
        params: {
          'p_user_id': userId,
          'p_coins': coins,
          'p_reason': reason.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> dropCoinsToAllUsers({
    required int coins,
    required String title,
  }) async {
    try {
      final res = await _client.rpc(
        'admin_drop_coins_to_all',
        params: {
          'p_coins': coins,
          'p_title': title.trim(),
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      return (map['users_rewarded'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Map<String, WalletModel>> fetchAllWallets() async {
    try {
      final data = await _client.from('wallets').select();
      final list = (data as List)
          .map((e) => WalletModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      return {for (final w in list) w.userId: w};
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> adminResetWalletPin({
    required String userId,
    String? newPin,
    bool clearPin = false,
    String? note,
  }) async {
    try {
      await _client.rpc(
        'admin_reset_wallet_pin',
        params: {
          'p_user_id': userId,
          'p_new_pin': clearPin ? null : newPin?.trim(),
          'p_clear_pin': clearPin,
          'p_note': note?.trim().isEmpty == true ? null : note?.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

class ProductVariantInput {
  const ProductVariantInput({
    required this.sizeName,
    required this.colorName,
    required this.stockQuantity,
    this.priceOverride,
    this.sku,
    this.isActive = true,
  });

  final String sizeName;
  final String colorName;
  final int stockQuantity;
  final double? priceOverride;
  final String? sku;
  final bool isActive;
}
