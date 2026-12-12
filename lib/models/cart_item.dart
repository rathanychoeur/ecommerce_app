import '../core/utils/json_parsers.dart';
import 'product.dart';

class CartItem {
  const CartItem({
    required this.id,
    required this.cartId,
    required this.productId,
    required this.quantity,
    this.selectedSize = '',
    this.selectedColor = '',
    this.product,
  });

  final String id;
  final String cartId;
  final String productId;
  final int quantity;
  final String selectedSize;
  final String selectedColor;
  final Product? product;

  bool get isGuest => id.startsWith('guest:');

  double get unitPrice =>
      product?.effectivePrice(size: selectedSize, color: selectedColor) ?? 0;

  double get lineTotal => unitPrice * quantity;

  String get variantLabel {
    final parts = [
      if (selectedSize.isNotEmpty) 'Size: $selectedSize',
      if (selectedColor.isNotEmpty) 'Color: $selectedColor',
    ];
    return parts.join(' • ');
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final rawProduct = json['products'];
    return CartItem(
      id: json['id'] as String,
      cartId: json['cart_id'] as String,
      productId: json['product_id'] as String,
      quantity: parseInt(json['quantity'], fallback: 1),
      selectedSize: (json['selected_size'] ?? '') as String,
      selectedColor: (json['selected_color'] ?? '') as String,
      product: rawProduct is Map
          ? Product.fromJson(Map<String, dynamic>.from(rawProduct))
          : null,
    );
  }
}
