import '../core/utils/json_parsers.dart';

/// Product returned by `get_recommended_products` RPC with a transparent
/// weighted relevance score (0–100) and breakdown.
class RecommendedProduct {
  const RecommendedProduct({
    required this.id,
    this.categoryId,
    this.categoryName,
    required this.name,
    required this.slug,
    this.brand,
    required this.description,
    required this.price,
    this.compareAtPrice,
    required this.stockQuantity,
    required this.ratingAvg,
    required this.reviewCount,
    required this.salesCount,
    required this.viewCount,
    this.primaryImageUrl,
    required this.relevanceScore,
    required this.scoreBreakdown,
  });

  final String id;
  final String? categoryId;
  final String? categoryName;
  final String name;
  final String slug;
  final String? brand;
  final String description;
  final double price;
  final double? compareAtPrice;
  final int stockQuantity;
  final double ratingAvg;
  final int reviewCount;
  final int salesCount;
  final int viewCount;
  final String? primaryImageUrl;
  final double relevanceScore;
  final Map<String, dynamic> scoreBreakdown;

  double get preferencePoints => parseDouble(scoreBreakdown['preference_points']);
  double get viewAffinityPoints => parseDouble(scoreBreakdown['view_affinity_points']);
  double get wishlistAffinityPoints => parseDouble(scoreBreakdown['wishlist_affinity_points']);
  double get purchaseAffinityPoints => parseDouble(scoreBreakdown['purchase_affinity_points']);
  double get popularityPoints => parseDouble(scoreBreakdown['popularity_points']);

  String get explanationSummary {
    final reasons = <String>[];
    if (preferencePoints > 0) reasons.add('matches your preferences');
    if (viewAffinityPoints > 0) reasons.add('similar to viewed items');
    if (wishlistAffinityPoints > 0) reasons.add('aligned with your wishlist');
    if (purchaseAffinityPoints > 0) reasons.add('based on past orders');
    if (reasons.isEmpty) reasons.add('popular in catalog');
    return 'Estimated relevance ${relevanceScore.toStringAsFixed(0)}/100 (${reasons.join(', ')})';
  }

  factory RecommendedProduct.fromJson(Map<String, dynamic> json) {
    return RecommendedProduct(
      id: json['id'] as String,
      categoryId: json['category_id'] as String?,
      categoryName: json['category_name'] as String?,
      name: (json['name'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      brand: json['brand'] as String?,
      description: (json['description'] ?? '') as String,
      price: parseDouble(json['price']),
      compareAtPrice: parseNullableDouble(json['compare_at_price']),
      stockQuantity: parseInt(json['stock_quantity']),
      ratingAvg: parseDouble(json['rating_avg']),
      reviewCount: parseInt(json['review_count']),
      salesCount: parseInt(json['sales_count']),
      viewCount: parseInt(json['view_count']),
      primaryImageUrl: json['primary_image_url'] as String?,
      relevanceScore: parseDouble(json['relevance_score']),
      scoreBreakdown: json['score_breakdown'] is Map
          ? Map<String, dynamic>.from(json['score_breakdown'] as Map)
          : const {},
    );
  }
}
