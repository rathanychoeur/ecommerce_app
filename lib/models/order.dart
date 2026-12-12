import '../core/utils/json_parsers.dart';
import 'payment.dart';

class OrderItem {
  const OrderItem({
    required this.id,
    required this.orderId,
    this.productId,
    required this.productName,
    this.productSku,
    this.productImageUrl,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    this.selectedSize = '',
    this.selectedColor = '',
  });

  final String id;
  final String orderId;
  final String? productId;
  final String productName;
  final String? productSku;
  final String? productImageUrl;
  final double unitPrice;
  final int quantity;
  final double lineTotal;
  final String selectedSize;
  final String selectedColor;

  String get variantLabel {
    final parts = [
      if (selectedSize.isNotEmpty) 'Size: $selectedSize',
      if (selectedColor.isNotEmpty) 'Color: $selectedColor',
    ];
    return parts.join(' • ');
  }

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      productId: json['product_id'] as String?,
      productName: (json['product_name'] ?? '') as String,
      productSku: json['product_sku'] as String?,
      productImageUrl: json['product_image_url'] as String?,
      unitPrice: parseDouble(json['unit_price']),
      quantity: parseInt(json['quantity'], fallback: 1),
      lineTotal: parseDouble(json['line_total']),
      selectedSize: (json['selected_size'] ?? '') as String,
      selectedColor: (json['selected_color'] ?? '') as String,
    );
  }
}

class OrderModel {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.userId,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.shippingMethod,
    required this.subtotal,
    required this.shippingFee,
    required this.discountAmount,
    this.coinsUsed = 0,
    this.coinDiscountAmount = 0,
    required this.totalAmount,
    required this.currency,
    required this.shippingAddress,
    this.customerNotes,
    this.trackingNumber,
    this.estimatedDeliveryAt,
    this.confirmedAt,
    this.shippedAt,
    this.deliveredAt,
    this.cancelledAt,
    this.createdAt,
    this.items = const [],
    this.payments = const [],
    this.customerEmail,
    this.customerName,
  });

  final String id;
  final String orderNumber;
  final String userId;
  final String status;
  final String paymentStatus;
  final String paymentMethod;
  final String shippingMethod;
  final double subtotal;
  final double shippingFee;
  final double discountAmount;
  final int coinsUsed;
  final double coinDiscountAmount;
  final double totalAmount;
  final String currency;
  final Map<String, dynamic> shippingAddress;
  final String? customerNotes;
  final String? trackingNumber;
  final DateTime? estimatedDeliveryAt;
  final DateTime? confirmedAt;
  final DateTime? shippedAt;
  final DateTime? deliveredAt;
  final DateTime? cancelledAt;
  final DateTime? createdAt;
  final List<OrderItem> items;
  final List<PaymentModel> payments;
  final String? customerEmail;
  final String? customerName;

  bool get canCustomerCancel =>
      status == 'pending' && paymentStatus != 'paid';

  String get formattedShippingAddress {
    final line1 = (shippingAddress['street_line_1'] ?? '') as String;
    final city = (shippingAddress['city'] ?? '') as String;
    final country = (shippingAddress['country'] ?? '') as String;
    return [line1, city, country].where((e) => e.isNotEmpty).join(', ');
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['order_items'] as List?) ?? const [];
    final rawPayments = (json['payments'] as List?) ?? const [];
    final profile = json['profiles'] as Map?;

    return OrderModel(
      id: json['id'] as String,
      orderNumber: (json['order_number'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      status: (json['status'] ?? 'pending') as String,
      paymentStatus: (json['payment_status'] ?? 'pending') as String,
      paymentMethod: (json['payment_method'] ?? 'cod') as String,
      shippingMethod: (json['shipping_method'] ?? 'standard') as String,
      subtotal: parseDouble(json['subtotal']),
      shippingFee: parseDouble(json['shipping_fee']),
      discountAmount: parseDouble(json['discount_amount']),
      coinsUsed: parseInt(json['coins_used']),
      coinDiscountAmount: parseDouble(json['coin_discount_amount']),
      totalAmount: parseDouble(json['total_amount']),
      currency: (json['currency'] ?? 'USD') as String,
      shippingAddress: json['shipping_address'] is Map
          ? Map<String, dynamic>.from(json['shipping_address'] as Map)
          : const {},
      customerNotes: json['customer_notes'] as String?,
      trackingNumber: json['tracking_number'] as String?,
      estimatedDeliveryAt: parseDateTime(json['estimated_delivery_at']),
      confirmedAt: parseDateTime(json['confirmed_at']),
      shippedAt: parseDateTime(json['shipped_at']),
      deliveredAt: parseDateTime(json['delivered_at']),
      cancelledAt: parseDateTime(json['cancelled_at']),
      createdAt: parseDateTime(json['created_at']),
      items: rawItems
          .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      payments: rawPayments
          .map((e) => PaymentModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      customerEmail: profile?['email'] as String?,
      customerName: profile?['full_name'] as String?,
    );
  }
}
