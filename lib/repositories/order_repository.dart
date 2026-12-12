import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../models/product.dart';

class BuyNowOrderItem {
  const BuyNowOrderItem({
    required this.product,
    required this.quantity,
    this.selectedSize = '',
    this.selectedColor = '',
  });

  final Product product;
  final int quantity;
  final String selectedSize;
  final String selectedColor;

  double get unitPrice =>
      product.effectivePrice(size: selectedSize, color: selectedColor);

  double get lineTotal => unitPrice * quantity;

  String get variantLabel {
    final parts = [
      if (selectedSize.isNotEmpty) 'Size: $selectedSize',
      if (selectedColor.isNotEmpty) 'Color: $selectedColor',
    ];
    return parts.join(' • ');
  }

  Map<String, dynamic> toRpcJson() => {
        'product_id': product.id,
        'quantity': quantity,
        'selected_size': selectedSize,
        'selected_color': selectedColor,
      };
}

class CheckoutResult {
  const CheckoutResult({
    required this.orderId,
    required this.orderNumber,
    required this.paymentId,
    required this.subtotal,
    required this.shippingFee,
    required this.totalAmount,
    this.coinsUsed = 0,
    this.coinDiscountAmount = 0,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    this.transactionReference,
    this.expiresAt,
  });

  final String orderId;
  final String orderNumber;
  final String paymentId;
  final double subtotal;
  final double shippingFee;
  final double totalAmount;
  final int coinsUsed;
  final double coinDiscountAmount;
  final String status;
  final String paymentStatus;
  final String paymentMethod;
  final String? transactionReference;
  final DateTime? expiresAt;

  factory CheckoutResult.fromJson(Map<String, dynamic> json) {
    return CheckoutResult(
      orderId: json['order_id'] as String,
      orderNumber: (json['order_number'] ?? '') as String,
      paymentId: (json['payment_id'] ?? '') as String,
      subtotal: (json['subtotal'] as num).toDouble(),
      shippingFee: (json['shipping_fee'] as num).toDouble(),
      totalAmount: (json['total_amount'] as num).toDouble(),
      coinsUsed: (json['coins_used'] as num?)?.toInt() ?? 0,
      coinDiscountAmount: (json['coin_discount_amount'] as num?)?.toDouble() ?? 0,
      status: (json['status'] ?? 'pending') as String,
      paymentStatus: (json['payment_status'] ?? 'pending') as String,
      paymentMethod: (json['payment_method'] ?? 'cod') as String,
      transactionReference: json['transaction_reference'] as String?,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())
          : null,
    );
  }
}

class OrderRepository {
  OrderRepository(this._client);

  final SupabaseClient _client;

  Future<CheckoutResult> checkoutFromCart({
    required String addressId,
    required String paymentMethod,
    required String shippingMethod,
    String? customerNotes,
    required String idempotencyKey,
    String? couponCode,
    String currency = 'USD',
    int coinsToUse = 0,
    String? walletPin,
    BuyNowOrderItem? buyNowItem,
    List<String>? selectedCartItemIds,
  }) async {
    try {
      final result = await _client.rpc(
        'create_order_from_cart',
        params: {
          'p_address_id': addressId,
          'p_payment_method': paymentMethod,
          'p_shipping_method': shippingMethod,
          'p_customer_notes': customerNotes,
          'p_idempotency_key': idempotencyKey,
          'p_coupon_code': couponCode?.trim().isEmpty == true
              ? null
              : couponCode?.trim().toUpperCase(),
          'p_currency': currency,
          'p_coins_to_use': coinsToUse,
          'p_wallet_pin': walletPin == null || walletPin.trim().isEmpty
              ? null
              : walletPin.trim(),
          'p_buy_now_item': buyNowItem?.toRpcJson(),
          'p_cart_item_ids': selectedCartItemIds,
        },
      );
      return CheckoutResult.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<OrderModel>> fetchMyOrders() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('orders')
          .select('*, order_items(*), payments(*)')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<OrderModel> fetchOrderById(String orderId) async {
    try {
      final data = await _client
          .from('orders')
          .select('*, order_items(*), payments(*)')
          .eq('id', orderId)
          .single();
      return OrderModel.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<PaymentModel> fetchPaymentById(String paymentId) async {
    try {
      final data = await _client
          .from('payments')
          .select('*, orders(order_number)')
          .eq('id', paymentId)
          .single();
      return PaymentModel.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> cancelMyOrder(String orderId) async {
    try {
      await _client.rpc('cancel_my_order', params: {'p_order_id': orderId});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Realtime stream for a specific order (for live order tracking & payment status).
  Stream<OrderModel> watchOrder(String orderId) {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('id', orderId)
        .asyncMap((_) => fetchOrderById(orderId));
  }
}
