import '../core/utils/json_parsers.dart';

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    this.imageUrl,
    this.iconName,
    this.parentId,
    required this.sortOrder,
    required this.isActive,
    this.createdAt,
  });

  final String id;
  final String name;
  final String slug;
  final String? description;
  final String? imageUrl;
  final String? iconName;
  final String? parentId;
  final int sortOrder;
  final bool isActive;
  final DateTime? createdAt;

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as String,
      name: (json['name'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      description: json['description'] as String?,
      imageUrl: json['image_url'] as String?,
      iconName: json['icon_name'] as String?,
      parentId: json['parent_id'] as String?,
      sortOrder: parseInt(json['sort_order']),
      isActive: (json['is_active'] ?? true) as bool,
      createdAt: parseDateTime(json['created_at']),
    );
  }

  Map<String, dynamic> toWriteJson() => {
        'name': name,
        'slug': slug,
        'description': description,
        'image_url': imageUrl,
        'icon_name': iconName,
        'parent_id': parentId,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
}
