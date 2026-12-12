import '../core/utils/json_parsers.dart';

class Review {
  const Review({
    required this.id,
    required this.productId,
    required this.userId,
    required this.rating,
    this.title,
    required this.comment,
    required this.isApproved,
    this.adminNote,
    this.isVerifiedPurchase = false,
    this.imageUrls = const [],
    this.helpfulCount = 0,
    this.createdAt,
    this.reviewerName,
    this.productName,
  });

  final String id;
  final String productId;
  final String userId;
  final int rating;
  final String? title;
  final String comment;
  final bool isApproved;
  final String? adminNote;
  final bool isVerifiedPurchase;
  final List<String> imageUrls;
  final int helpfulCount;
  final DateTime? createdAt;
  final String? reviewerName;
  final String? productName;

  factory Review.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map?;
    final product = json['products'] as Map?;
    return Review(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      userId: json['user_id'] as String,
      rating: parseInt(json['rating'], fallback: 5),
      title: json['title'] as String?,
      comment: (json['comment'] ?? '') as String,
      isApproved: (json['is_approved'] ?? true) as bool,
      adminNote: json['admin_note'] as String?,
      isVerifiedPurchase: (json['is_verified_purchase'] ?? false) as bool,
      imageUrls: parseStringList(json['image_urls']),
      helpfulCount: parseInt(json['helpful_count']),
      createdAt: parseDateTime(json['created_at']),
      reviewerName: profile?['full_name'] as String?,
      productName: product?['name'] as String?,
    );
  }
}
