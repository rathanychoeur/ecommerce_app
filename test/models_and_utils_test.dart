import 'package:ecommerce_app/core/utils/formatters.dart';
import 'package:ecommerce_app/core/utils/json_parsers.dart';
import 'package:ecommerce_app/core/utils/validators.dart';
import 'package:ecommerce_app/models/admin_extras.dart';
import 'package:ecommerce_app/models/coin_models.dart';
import 'package:ecommerce_app/models/order.dart';
import 'package:ecommerce_app/models/payment.dart';
import 'package:ecommerce_app/models/product.dart';
import 'package:ecommerce_app/models/profile.dart';
import 'package:ecommerce_app/models/recommended_product.dart';
import 'package:ecommerce_app/models/review.dart';
import 'package:ecommerce_app/models/sales_report_analytics.dart';
import 'package:ecommerce_app/models/store_content.dart';
import 'package:ecommerce_app/models/support_and_returns.dart';
import 'package:ecommerce_app/models/wallet_models.dart';
import 'package:ecommerce_app/providers/cart_providers.dart';
import 'package:ecommerce_app/repositories/order_repository.dart';
import 'package:ecommerce_app/services/local_preferences_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppValidators', () {
    test('validates email format', () {
      expect(AppValidators.email(''), isNotNull);
      expect(AppValidators.email('invalid-email'), isNotNull);
      expect(AppValidators.email('buyer@example.com'), isNull);
    });

    test('validates password length >= 8', () {
      expect(AppValidators.password('1234567'), isNotNull);
      expect(AppValidators.password('12345678'), isNull);
    });

    test('validates non-negative prices and stock', () {
      expect(AppValidators.nonNegativePrice('-1'), isNotNull);
      expect(AppValidators.nonNegativePrice('29.99'), isNull);
      expect(AppValidators.nonNegativeInt('-5'), isNotNull);
      expect(AppValidators.nonNegativeInt('0'), isNull);
    });
  });

  group('AppFormatters & Shipping Preview', () {
    test('formats currency and slugs', () {
      expect(AppFormatters.currency(125.5), '\$125.50');
      expect(AppFormatters.slugify('Aura ANC Headphones!'), 'aura-anc-headphones');
    });

    test('matches server shipping fee thresholds', () {
      expect(previewShippingFee(50.0, 'standard'), 5.0);
      expect(previewShippingFee(100.0, 'standard'), 0.0);
      expect(previewShippingFee(200.0, 'express'), 12.0);
    });
  });

  group('Model JSON parsing', () {
    test('parses Product with numeric string prices and images', () {
      final product = Product.fromJson({
        'id': 'p1',
        'name': 'Desk Lamp',
        'slug': 'desk-lamp',
        'description': 'LED lamp',
        'price': '64.00',
        'compare_at_price': '80.00',
        'stock_quantity': 10,
        'is_active': true,
        'is_featured': true,
        'product_images': [
          {
            'id': 'img2',
            'product_id': 'p1',
            'image_url': 'https://example.com/2.jpg',
            'is_primary': false,
            'sort_order': 1,
          },
          {
            'id': 'img1',
            'product_id': 'p1',
            'image_url': 'https://example.com/1.jpg',
            'is_primary': true,
            'sort_order': 0,
          },
        ],
      });

      expect(product.price, 64.00);
      expect(product.discountPercent, 20);
      expect(product.primaryImageUrl, 'https://example.com/1.jpg');
    });

    test('parses OrderModel and RecommendedProduct', () {
      final order = OrderModel.fromJson({
        'id': 'o1',
        'order_number': 'ORD-20261208-ABC123',
        'user_id': 'u1',
        'status': 'pending',
        'payment_status': 'pending',
        'payment_method': 'cod',
        'shipping_method': 'standard',
        'subtotal': '50.00',
        'shipping_fee': '5.00',
        'total_amount': '55.00',
        'shipping_address': {
          'street_line_1': 'Street 271',
          'city': 'Phnom Penh',
          'country': 'Cambodia',
        },
      });

      expect(order.canCustomerCancel, isTrue);
      expect(order.formattedShippingAddress, 'Street 271, Phnom Penh, Cambodia');

      final rec = RecommendedProduct.fromJson({
        'id': 'p2',
        'name': 'Mechanical Keyboard',
        'slug': 'mech-key',
        'description': '75%',
        'price': 119.0,
        'stock_quantity': 5,
        'rating_avg': 4.9,
        'review_count': 10,
        'sales_count': 20,
        'view_count': 100,
        'relevance_score': 78.5,
        'score_breakdown': {
          'preference_points': 22,
          'view_affinity_points': 25,
          'wishlist_affinity_points': 14,
          'purchase_affinity_points': 10,
          'popularity_points': 7.5,
        },
      });

      expect(rec.relevanceScore, 78.5);
      expect(rec.explanationSummary, contains('Estimated relevance 79/100'));
    });

    test('parses legacy product variants, HTML stripping, and store content', () {
      expect(
        stripHtml('<p>Hello <b>World</b></p><ul><li>Item 1</li></ul>'),
        'Hello World\n• Item 1',
      );

      final p = Product.fromJson({
        'id': 'p-83',
        'name': "Men's Ultra Cotton T-Shirt",
        'slug': 'mens-ultra-cotton',
        'description': '<p>100% Cotton</p>',
        'price': 19,
        'stock_quantity': 77,
        'product_colors': [
          {'colors': {'name': 'Red'}},
          {'colors': {'name': 'Black'}},
        ],
        'product_sizes': [
          {'sizes': {'name': 'M'}},
          {'sizes': {'name': 'XL'}},
        ],
      });

      expect(p.description, '100% Cotton');
      expect(p.colors, ['Red', 'Black']);
      expect(p.sizes, ['M', 'XL']);

      final faq = FaqItem.fromJson({
        'id': 1,
        'title': 'Return Policy',
        'content': '<p>15 days return window.</p>',
        'sort_order': 1,
      });
      expect(faq.content, '15 days return window.');

      final coupon = CouponModel.fromJson({
        'id': 'c1',
        'code': 'WELCOME10',
        'description': '10% off',
        'discount_type': 'percent',
        'discount_value': 10,
        'min_order_amount': 20,
        'used_count': 0,
        'is_active': true,
      });
      expect(coupon.computeDiscount(100), 10.0);
      expect(coupon.computeDiscount(10), 0.0);
      expect(AppFormatters.currencyKhr(10), '41,000 ៛');

      final khqrPayment = PaymentModel.fromJson({
        'id': 'pay-1',
        'order_id': 'ord-1',
        'user_id': 'usr-1',
        'method': 'bakong_khqr',
        'provider': 'bakong_khqr',
        'status': 'paid',
        'amount': '77900.00',
        'currency': 'KHR',
        'md5_hash': '51a6d59f1cbdbb8de7ca266db24b0a59',
        'bakong_transaction_hash': '9b2f81423b330f6c',
        'receiver_account': 'rathanychoeur@bkrt',
        'receiver_name': 'AuraStore',
        'from_account_id': 'buyer@wing',
        'paid_amount': '77900',
        'paid_currency': 'KHR',
      });
      expect(khqrPayment.md5Hash, '51a6d59f1cbdbb8de7ca266db24b0a59');
      expect(khqrPayment.receiverAccount, 'rathanychoeur@bkrt');
      expect(khqrPayment.currency, 'KHR');
      expect(khqrPayment.paidAmount, 77900.0);

      final shipStd = ShippingMethodModel.fromJson({
        'id': 's1',
        'code': 'standard',
        'name': 'Standard Delivery (3-5 days)',
        'description': 'Courier',
        'price': 5.0,
        'free_over_amount': 100.0,
        'estimated_days_min': 3,
        'estimated_days_max': 5,
        'sort_order': 1,
        'is_active': true,
      });
      expect(shipStd.computeFee(50.0), 5.0);
      expect(shipStd.computeFee(100.0), 0.0);
    });

    test('parses Wallet, StoreSettings, Coins, and Staff role models', () {
      final wallet = WalletModel.fromJson({
        'id': 'w1',
        'user_id': 'u1',
        'balance': '125.50',
        'currency': 'USD',
        'has_pin': true,
        'is_frozen': false,
        'ledger_balance': '125.50',
        'is_reconciled': true,
      });
      expect(wallet.balance, 125.50);
      expect(wallet.hasPin, isTrue);
      expect(wallet.isReconciled, isTrue);

      final tx = WalletTransactionModel.fromJson({
        'id': 'tx1',
        'wallet_id': 'w1',
        'user_id': 'u1',
        'tx_type': 'order_payment',
        'amount': '-25.00',
        'balance_after': '100.50',
        'status': 'completed',
        'title': 'Paid Order ORD-1',
      });
      expect(tx.isCredit, isFalse);
      expect(tx.amount, -25.0);
      expect(tx.balanceAfter, 100.50);

      final futureEnd =
          DateTime.now().add(const Duration(hours: 4)).toIso8601String();
      final settings = StoreSettingsModel.fromJson({
        'id': 1,
        'usd_to_khr_rate': 4100,
        'coins_per_usd': 100,
        'welcome_bonus_coins': 500,
        'flash_sale_active': true,
        'flash_sale_title': '12.12 FLASH SALE',
        'flash_sale_ends_at': futureEnd,
      });
      expect(settings.usdToKhrRate, 4100.0);
      expect(settings.flashSaleRemaining.inMinutes, greaterThan(200));

      final staff = Profile.fromJson({
        'id': 's1',
        'email': 'staff@aurastore.kh',
        'full_name': 'Ops Staff',
        'role': 'staff',
        'is_active': true,
        'staff_permissions': ['orders', 'inventory'],
        'coin_balance': 300,
      });
      expect(staff.isStaffOrAdmin, isTrue);
      expect(staff.isAdmin, isFalse);
      expect(staff.staffPermissions, ['orders', 'inventory']);
    });

    test('SalesReportAnalytics computes KPIs, periods, products, VIPs, and CSV', () {
      final orders = [
        OrderModel.fromJson({
          'id': 'o1',
          'order_number': 'ORD-1',
          'user_id': 'u1',
          'status': 'delivered',
          'payment_status': 'paid',
          'payment_method': 'bakong_khqr',
          'shipping_method': 'standard',
          'subtotal': 100.0,
          'shipping_fee': 5.0,
          'discount_amount': 10.0,
          'total_amount': 95.0,
          'currency': 'USD',
          'shipping_address': {},
          'created_at': '2026-12-01T10:00:00Z',
          'profiles': {'full_name': 'Rathany', 'email': 'rathany@test.com'},
          'order_items': [
            {
              'id': 'i1',
              'order_id': 'o1',
              'product_id': 'p1',
              'product_name': 'Studio Headphones',
              'unit_price': 50.0,
              'quantity': 2,
              'line_total': 100.0,
            },
          ],
        }),
        OrderModel.fromJson({
          'id': 'o2',
          'order_number': 'ORD-2',
          'user_id': 'u2',
          'status': 'cancelled',
          'payment_status': 'failed',
          'payment_method': 'cash_on_delivery',
          'shipping_method': 'standard',
          'subtotal': 40.0,
          'shipping_fee': 5.0,
          'discount_amount': 0.0,
          'total_amount': 45.0,
          'currency': 'USD',
          'shipping_address': {},
          'created_at': '2026-12-02T10:00:00Z',
          'order_items': const [],
        }),
      ];

      final analytics = SalesReportAnalytics.compute(
        orders: orders,
        products: const [],
      );

      expect(analytics.grossCompletedSalesUsd, 95.0);
      expect(analytics.paidOrdersCount, 1);
      expect(analytics.avgOrderValueUsd, 95.0);
      expect(analytics.unitsSold, 2);
      expect(analytics.cancelledOrdersCount, 1);
      expect(analytics.periodSales.length, 1);
      expect(analytics.topProducts.first.name, 'Studio Headphones');
      expect(analytics.vipCustomers.first.name, 'Rathany');
      expect(analytics.paymentMethods.first.displayName, 'Bakong KHQR');
      expect(analytics.paymentMethods.first.sharePercent, 100);
      expect(analytics.toCsv(presetLabel: 'All Time'),
          contains('Gross Completed Sales (USD)'));
    });

    test('Profile.hasPermission handles admin, manager, staff, and inactive', () {
      const admin = Profile(
        id: 'a1',
        email: 'admin@aurastore.kh',
        fullName: 'Super Admin',
        role: 'admin',
        isActive: true,
      );
      const manager = Profile(
        id: 'm1',
        email: 'mgr@aurastore.kh',
        fullName: 'Store Manager',
        role: 'manager',
        isActive: true,
      );
      const staff = Profile(
        id: 's1',
        email: 'staff@aurastore.kh',
        fullName: 'Order Staff',
        role: 'staff',
        isActive: true,
        staffPermissions: ['orders', 'inventory'],
      );
      const inactiveStaff = Profile(
        id: 's2',
        email: 'inactive@aurastore.kh',
        fullName: 'Inactive Staff',
        role: 'staff',
        isActive: false,
        staffPermissions: ['orders'],
      );

      expect(admin.hasPermission('__super_admin__'), isTrue);
      expect(manager.isManager, isTrue);
      expect(manager.hasPermission('payments'), isTrue);
      expect(manager.hasPermission('__super_admin__'), isTrue);
      expect(staff.hasPermission('orders'), isTrue);
      expect(staff.hasPermission('payments'), isFalse);
      expect(staff.hasPermission('__super_admin__'), isFalse);
      expect(staff.hasPermission(null), isTrue);
      expect(inactiveStaff.isStaffOrAdmin, isFalse);
      expect(inactiveStaff.hasPermission('orders'), isFalse);
    });

    test('ProductVariant resolves price overrides and effective stock', () {
      const product = Product(
        id: 'p-var',
        name: 'Sneaker Pro',
        slug: 'sneaker-pro',
        description: 'Variant test',
        price: 60.0,
        stockQuantity: 10,
        lowStockThreshold: 3,
        isActive: true,
        isFeatured: false,
        ratingAvg: 4.5,
        reviewCount: 4,
        salesCount: 8,
        viewCount: 50,
        tags: [],
        images: [],
        sizes: ['41', '42'],
        colors: ['Black'],
        variants: [
          ProductVariant(
            id: 'v1',
            productId: 'p-var',
            sizeName: '41',
            colorName: 'Black',
            stockQuantity: 4,
            priceOverride: 65.0,
          ),
          ProductVariant(
            id: 'v2',
            productId: 'p-var',
            sizeName: '42',
            colorName: 'Black',
            stockQuantity: 25,
          ),
        ],
      );

      expect(product.effectivePrice(size: '41', color: 'Black'), 65.0);
      expect(product.effectiveStock(size: '41', color: 'Black'), 4);
      // Variant stock capped at parent stockQuantity
      expect(product.effectivePrice(size: '42', color: 'Black'), 60.0);
      expect(product.effectiveStock(size: '42', color: 'Black'), 10);

      final buyNow = BuyNowOrderItem(
        product: product,
        quantity: 2,
        selectedSize: '41',
        selectedColor: 'Black',
      );
      expect(buyNow.unitPrice, 65.0);
      expect(buyNow.lineTotal, 130.0);
      expect(buyNow.toRpcJson(), {
        'product_id': 'p-var',
        'quantity': 2,
        'selected_size': '41',
        'selected_color': 'Black',
      });
    });

    test('ShippingMethodModel.computeFeeWithCountryRate & StoreSettingsModel toggles',
        () {
      const standard = ShippingMethodModel(
        id: 'sm1',
        code: 'standard',
        name: 'Standard',
        description: '3-5 days',
        price: 5.0,
        freeOverAmount: 100.0,
        estimatedDaysMin: 3,
        estimatedDaysMax: 5,
        sortOrder: 1,
        isActive: true,
      );
      const express = ShippingMethodModel(
        id: 'sm2',
        code: 'express',
        name: 'Express',
        description: '1-2 days',
        price: 12.0,
        estimatedDaysMin: 1,
        estimatedDaysMax: 2,
        sortOrder: 2,
        isActive: true,
      );
      const pickup = ShippingMethodModel(
        id: 'sm3',
        code: 'pickup',
        name: 'Pickup',
        description: 'In-store',
        price: 0.0,
        estimatedDaysMin: 0,
        estimatedDaysMax: 1,
        sortOrder: 3,
        isActive: true,
      );

      expect(
        standard.computeFeeWithCountryRate(40.0, countryRateAmount: 2.5),
        2.5,
      );
      expect(
        standard.computeFeeWithCountryRate(120.0, countryRateAmount: 2.5),
        0.0,
      );
      expect(
        express.computeFeeWithCountryRate(40.0, countryRateAmount: 2.5),
        12.0,
      );
      expect(
        express.computeFeeWithCountryRate(40.0, countryRateAmount: 18.0),
        18.0,
      );
      expect(
        pickup.computeFeeWithCountryRate(40.0, countryRateAmount: 9.0),
        0.0,
      );

      final settings = StoreSettingsModel.fromJson({
        'id': 1,
        'store_name': 'AuraStore',
        'bakong_account_id': 'shop@bkrt',
        'bakong_merchant_name': 'AuraStore KH',
        'cod_enabled': false,
        'khqr_enabled': true,
        'wallet_enabled': true,
      });
      expect(settings.codEnabled, isFalse);
      expect(settings.khqrEnabled, isTrue);
      expect(settings.walletEnabled, isTrue);
      expect(settings.bakongAccountId, 'shop@bkrt');
    });

    test('GuestCartEntry, Verified Review, ReturnRequest, Ticket, Schedule & Audit models',
        () {
      final entry = GuestCartEntry.fromJson({
        'product_id': 'prod-1',
        'quantity': 3,
        'selected_size': 'L',
        'selected_color': 'Navy',
      });
      expect(entry.localId, 'guest:prod-1|L|Navy');
      expect(entry.copyWith(quantity: 5).quantity, 5);

      final review = Review.fromJson({
        'id': 'rev-1',
        'product_id': 'prod-1',
        'user_id': 'u-1',
        'rating': 5,
        'comment': 'Great quality!',
        'is_approved': true,
        'is_verified_purchase': true,
        'image_urls': ['https://example.com/1.jpg'],
        'helpful_count': 7,
      });
      expect(review.isVerifiedPurchase, isTrue);
      expect(review.imageUrls, ['https://example.com/1.jpg']);
      expect(review.helpfulCount, 7);

      final ret = ReturnRequestModel.fromJson({
        'id': 'rr-1',
        'order_id': 'o-1',
        'user_id': 'u-1',
        'reason': 'Damaged',
        'status': 'pending',
        'refund_destination': 'wallet',
        'photo_urls': ['https://example.com/proof.jpg'],
        'orders': {'order_number': 'ORD-99', 'total_amount': 55.0},
      });
      expect(ret.orderNumber, 'ORD-99');
      expect(ret.photoUrls.length, 1);

      final ticket = SupportTicketModel.fromJson({
        'id': 't-1',
        'user_id': 'u-1',
        'order_id': 'o-1',
        'subject': 'Help with delivery',
        'status': 'open',
        'orders': {'order_number': 'ORD-99'},
      });
      expect(ticket.orderNumber, 'ORD-99');

      final audit = AdminAuditLogModel.fromJson({
        'id': 'aud-1',
        'actor_email': 'staff@aurastore.kh',
        'actor_role': 'staff',
        'action': 'order_status_changed',
        'entity_type': 'order',
        'entity_id': 'o-1',
        'details': {'to_status': 'shipped'},
      });
      expect(audit.details['to_status'], 'shipped');

      final futureCoupon = CouponModel.fromJson({
        'id': 'cp-fut',
        'code': 'FUTURE20',
        'discount_type': 'percent',
        'discount_value': 20,
        'starts_at':
            DateTime.now().add(const Duration(days: 2)).toIso8601String(),
        'is_active': true,
      });
      expect(futureCoupon.isCurrentlyValid, isFalse);

      final activeBanner = StoreBanner.fromJson({
        'id': 1,
        'heading': 'Active',
        'content': 'Deal',
        'button_text': 'Shop',
        'button_url': '/products',
        'is_active': true,
        'ends_at':
            DateTime.now().add(const Duration(days: 2)).toIso8601String(),
      });
      expect(activeBanner.isCurrentlyScheduled, isTrue);
    });

    test('E-Wallet Request, Voucher, Card & Usage Analytics models work cleanly',
        () {
      final req = WalletRequestModel.fromJson({
        'id': 'req-1',
        'requester_id': 'u-1',
        'payer_id': 'u-2',
        'amount_usd': 12.5,
        'note': 'Dinner split',
        'status': 'pending',
        'requester': {'full_name': 'Alice', 'email': 'alice@test.com'},
        'payer': {'full_name': 'Bob', 'email': 'bob@test.com'},
      });
      expect(req.isPending, isTrue);
      expect(req.requesterName, 'Alice');
      expect(req.payerName, 'Bob');

      final voucher = WalletVoucherModel.fromJson({
        'id': 'v-1',
        'user_id': 'u-1',
        'code': 'GIFT-ABCD1234',
        'amount_usd': 25.0,
        'status': 'active',
      });
      expect(voucher.code, 'GIFT-ABCD1234');
      expect(voucher.amountUsd, 25.0);

      final card = WalletCardModel.fromJson({
        'id': 'c-1',
        'user_id': 'u-1',
        'card_brand': 'Visa',
        'last4': '4242',
        'holder_name': 'Rathany',
        'expiry_month': 8,
        'expiry_year': 2029,
        'is_default': true,
      });
      expect(card.formattedExpiry, '08/29');
      expect(card.isDefault, isTrue);

      final txs = [
        WalletTransactionModel.fromJson({
          'id': 't1',
          'wallet_id': 'w1',
          'user_id': 'u1',
          'tx_type': 'deposit',
          'amount': 100.0,
          'balance_after': 100.0,
          'status': 'completed',
          'title': 'Top up',
        }),
        WalletTransactionModel.fromJson({
          'id': 't2',
          'wallet_id': 'w1',
          'user_id': 'u1',
          'tx_type': 'order_payment',
          'amount': -30.0,
          'balance_after': 70.0,
          'status': 'completed',
          'title': 'Order 1',
        }),
        WalletTransactionModel.fromJson({
          'id': 't3',
          'wallet_id': 'w1',
          'user_id': 'u1',
          'tx_type': 'transfer_out',
          'amount': -15.0,
          'balance_after': 55.0,
          'status': 'completed',
          'title': 'Sent to friend',
        }),
        WalletTransactionModel.fromJson({
          'id': 't4',
          'wallet_id': 'w1',
          'user_id': 'u1',
          'tx_type': 'voucher_purchase',
          'amount': -10.0,
          'balance_after': 45.0,
          'status': 'completed',
          'title': 'Gift Voucher',
        }),
      ];

      final summary = WalletUsageSummary.compute(txs);
      expect(summary.totalInflowUsd, 100.0);
      expect(summary.totalOutflowUsd, 55.0);
      expect(summary.depositsUsd, 100.0);
      expect(summary.orderSpendUsd, 30.0);
      expect(summary.transfersOutUsd, 15.0);
      expect(summary.vouchersUsd, 10.0);
    });
  });
}
