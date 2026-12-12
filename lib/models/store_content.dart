import '../core/utils/json_parsers.dart';

class CountryItem {
  const CountryItem({required this.id, required this.name});

  final int id;
  final String name;

  factory CountryItem.fromJson(Map<String, dynamic> json) {
    return CountryItem(
      id: parseInt(json['id']),
      name: (json['name'] ?? '') as String,
    );
  }
}

class FaqItem {
  const FaqItem({
    required this.id,
    required this.title,
    required this.content,
    required this.sortOrder,
  });

  final int id;
  final String title;
  final String content;
  final int sortOrder;

  factory FaqItem.fromJson(Map<String, dynamic> json) {
    return FaqItem(
      id: parseInt(json['id']),
      title: (json['title'] ?? '') as String,
      content: stripHtml((json['content'] ?? '') as String),
      sortOrder: parseInt(json['sort_order']),
    );
  }
}

class StoreServiceItem {
  const StoreServiceItem({
    required this.id,
    required this.title,
    required this.content,
    required this.iconName,
  });

  final int id;
  final String title;
  final String content;
  final String iconName;

  factory StoreServiceItem.fromJson(Map<String, dynamic> json) {
    return StoreServiceItem(
      id: parseInt(json['id']),
      title: (json['title'] ?? '') as String,
      content: (json['content'] ?? '') as String,
      iconName: (json['icon_name'] ?? 'verified') as String,
    );
  }
}

class StoreBanner {
  const StoreBanner({
    required this.id,
    required this.heading,
    required this.content,
    required this.buttonText,
    required this.buttonUrl,
    this.imageUrl,
    this.storagePath,
    this.sortOrder = 0,
    this.isActive = true,
    this.startsAt,
    this.endsAt,
  });

  final int id;
  final String heading;
  final String content;
  final String buttonText;
  final String buttonUrl;
  final String? imageUrl;
  final String? storagePath;
  final int sortOrder;
  final bool isActive;
  final DateTime? startsAt;
  final DateTime? endsAt;

  bool get isCurrentlyScheduled {
    if (!isActive) return false;
    final now = DateTime.now();
    if (startsAt != null && startsAt!.isAfter(now)) return false;
    if (endsAt != null && endsAt!.isBefore(now)) return false;
    return true;
  }

  factory StoreBanner.fromJson(Map<String, dynamic> json) {
    return StoreBanner(
      id: parseInt(json['id']),
      heading: (json['heading'] ?? '') as String,
      content: (json['content'] ?? '') as String,
      buttonText: (json['button_text'] ?? 'Explore') as String,
      buttonUrl: (json['button_url'] ?? '/products') as String,
      imageUrl: json['image_url'] as String?,
      storagePath: json['storage_path'] as String?,
      sortOrder: parseInt(json['sort_order']),
      isActive: (json['is_active'] ?? true) as bool,
      startsAt: parseDateTime(json['starts_at']),
      endsAt: parseDateTime(json['ends_at']),
    );
  }
}
