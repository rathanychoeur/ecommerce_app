import '../core/utils/json_parsers.dart';
import 'product.dart';

class WishlistItem {
  const WishlistItem({
    required this.id,
    required this.userId,
    required this.productId,
    this.createdAt,
    this.product,
  });

  final String id;
  final String userId;
  final String productId;
  final DateTime? createdAt;
  final Product? product;

  factory WishlistItem.fromJson(Map<String, dynamic> json) {
    final rawProduct = json['products'];
    return WishlistItem(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      productId: json['product_id'] as String,
      createdAt: parseDateTime(json['created_at']),
      product: rawProduct is Map
          ? Product.fromJson(Map<String, dynamic>.from(rawProduct))
          : null,
    );
  }
}
