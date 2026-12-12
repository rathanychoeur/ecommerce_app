import '../core/utils/json_parsers.dart';
import 'category.dart';

class ProductImage {
  const ProductImage({
    required this.id,
    required this.productId,
    this.storagePath,
    required this.imageUrl,
    this.altText,
    required this.isPrimary,
    required this.sortOrder,
  });

  final String id;
  final String productId;
  final String? storagePath;
  final String imageUrl;
  final String? altText;
  final bool isPrimary;
  final int sortOrder;

  factory ProductImage.fromJson(Map<String, dynamic> json) {
    return ProductImage(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      storagePath: json['storage_path'] as String?,
      imageUrl: (json['image_url'] ?? '') as String,
      altText: json['alt_text'] as String?,
      isPrimary: (json['is_primary'] ?? false) as bool,
      sortOrder: parseInt(json['sort_order']),
    );
  }
}

class ProductVariant {
  const ProductVariant({
    required this.id,
    required this.productId,
    this.sizeName = '',
    this.colorName = '',
    this.stockQuantity = 0,
    this.priceOverride,
    this.sku,
    this.isActive = true,
  });

  final String id;
  final String productId;
  final String sizeName;
  final String colorName;
  final int stockQuantity;
  final double? priceOverride;
  final String? sku;
  final bool isActive;

  String get label {
    final parts = [
      if (sizeName.isNotEmpty) sizeName,
      if (colorName.isNotEmpty) colorName,
    ];
    return parts.isEmpty ? 'Default' : parts.join(' / ');
  }

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    return ProductVariant(
      id: (json['id'] ?? '') as String,
      productId: (json['product_id'] ?? '') as String,
      sizeName: (json['size_name'] ?? '') as String,
      colorName: (json['color_name'] ?? '') as String,
      stockQuantity: parseInt(json['stock_quantity']),
      priceOverride: parseNullableDouble(json['price_override']),
      sku: json['sku'] as String?,
      isActive: (json['is_active'] ?? true) as bool,
    );
  }
}

class Product {
  const Product({
    required this.id,
    this.categoryId,
    this.category,
    required this.name,
    required this.slug,
    this.sku,
    this.brand,
    required this.description,
    required this.price,
    this.compareAtPrice,
    required this.stockQuantity,
    required this.lowStockThreshold,
    required this.isActive,
    required this.isFeatured,
    required this.ratingAvg,
    required this.reviewCount,
    required this.salesCount,
    required this.viewCount,
    required this.tags,
    required this.images,
    this.colors = const [],
    this.sizes = const [],
    this.variants = const [],
    this.createdAt,
  });

  final String id;
  final String? categoryId;
  final Category? category;
  final String name;
  final String slug;
  final String? sku;
  final String? brand;
  final String description;
  final double price;
  final double? compareAtPrice;
  final int stockQuantity;
  final int lowStockThreshold;
  final bool isActive;
  final bool isFeatured;
  final double ratingAvg;
  final int reviewCount;
  final int salesCount;
  final int viewCount;
  final List<String> tags;
  final List<ProductImage> images;
  final List<String> colors;
  final List<String> sizes;
  final List<ProductVariant> variants;
  final DateTime? createdAt;

  ProductVariant? variantFor({String size = '', String color = ''}) {
    if (variants.isEmpty) return null;
    final cleanSize = size.trim();
    final cleanColor = color.trim();
    for (final v in variants) {
      if (!v.isActive) continue;
      if (v.sizeName == cleanSize && v.colorName == cleanColor) {
        return v;
      }
    }
    return null;
  }

  double effectivePrice({String size = '', String color = ''}) {
    return variantFor(size: size, color: color)?.priceOverride ?? price;
  }

  int effectiveStock({String size = '', String color = ''}) {
    final v = variantFor(size: size, color: color);
    if (v != null) {
      return v.stockQuantity < stockQuantity ? v.stockQuantity : stockQuantity;
    }
    return stockQuantity;
  }

  bool get isInStock => stockQuantity > 0;
  bool get isLowStock => stockQuantity > 0 && stockQuantity <= lowStockThreshold;
  bool get hasDiscount => compareAtPrice != null && compareAtPrice! > price;

  int get discountPercent {
    if (!hasDiscount || compareAtPrice == 0) return 0;
    return (((compareAtPrice! - price) / compareAtPrice!) * 100).round();
  }

  String? get primaryImageUrl {
    if (images.isEmpty) return null;
    final primary = images.where((img) => img.isPrimary).toList();
    if (primary.isNotEmpty) return primary.first.imageUrl;
    return images.first.imageUrl;
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    final rawImages = (json['product_images'] as List?) ?? const [];
    final parsedImages = rawImages
        .map((e) => ProductImage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) {
        if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
        return a.sortOrder.compareTo(b.sortOrder);
      });

    final rawCat = json['categories'];
    final rawColors = (json['product_colors'] as List?) ?? const [];
    final parsedColors = rawColors
        .map((e) => (e as Map)['colors'])
        .whereType<Map>()
        .map((c) => (c['name'] ?? '').toString())
        .where((name) => name.isNotEmpty)
        .toList();

    final rawSizes = (json['product_sizes'] as List?) ?? const [];
    final parsedSizes = rawSizes
        .map((e) => (e as Map)['sizes'])
        .whereType<Map>()
        .map((s) => (s['name'] ?? '').toString())
        .where((name) => name.isNotEmpty)
        .toList();

    final rawVariants = (json['product_variants'] as List?) ?? const [];
    final parsedVariants = rawVariants
        .map((e) => ProductVariant.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return Product(
      id: json['id'] as String,
      categoryId: json['category_id'] as String?,
      category: rawCat is Map
          ? Category.fromJson(Map<String, dynamic>.from(rawCat))
          : null,
      name: (json['name'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      sku: json['sku'] as String?,
      brand: json['brand'] as String?,
      description: stripHtml((json['description'] ?? '') as String),
      price: parseDouble(json['price']),
      compareAtPrice: parseNullableDouble(json['compare_at_price']),
      stockQuantity: parseInt(json['stock_quantity']),
      lowStockThreshold: parseInt(json['low_stock_threshold'], fallback: 5),
      isActive: (json['is_active'] ?? true) as bool,
      isFeatured: (json['is_featured'] ?? false) as bool,
      ratingAvg: parseDouble(json['rating_avg']),
      reviewCount: parseInt(json['review_count']),
      salesCount: parseInt(json['sales_count']),
      viewCount: parseInt(json['view_count']),
      tags: parseStringList(json['tags']),
      images: parsedImages,
      colors: parsedColors,
      sizes: parsedSizes,
      variants: parsedVariants,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}
