import '../core/utils/json_parsers.dart';

class UserPreference {
  const UserPreference({
    required this.id,
    required this.userId,
    required this.preferredCategoryIds,
    required this.preferredBrands,
    this.preferredPriceMin,
    this.preferredPriceMax,
    required this.emailNotifications,
    required this.pushNotifications,
    required this.orderUpdatesNotifications,
    required this.promoNotifications,
    required this.preferredCurrency,
  });

  final String id;
  final String userId;
  final List<String> preferredCategoryIds;
  final List<String> preferredBrands;
  final double? preferredPriceMin;
  final double? preferredPriceMax;
  final bool emailNotifications;
  final bool pushNotifications;
  final bool orderUpdatesNotifications;
  final bool promoNotifications;
  final String preferredCurrency;

  factory UserPreference.fromJson(Map<String, dynamic> json) {
    return UserPreference(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      preferredCategoryIds: parseStringList(json['preferred_category_ids']),
      preferredBrands: parseStringList(json['preferred_brands']),
      preferredPriceMin: parseNullableDouble(json['preferred_price_min']),
      preferredPriceMax: parseNullableDouble(json['preferred_price_max']),
      emailNotifications: (json['email_notifications'] ?? true) as bool,
      pushNotifications: (json['push_notifications'] ?? true) as bool,
      orderUpdatesNotifications:
          (json['order_updates_notifications'] ?? true) as bool,
      promoNotifications: (json['promo_notifications'] ?? true) as bool,
      preferredCurrency: (json['preferred_currency'] ?? 'USD') as String,
    );
  }

  Map<String, dynamic> toUpdateJson() => {
        'preferred_category_ids': preferredCategoryIds,
        'preferred_brands': preferredBrands,
        'preferred_price_min': preferredPriceMin,
        'preferred_price_max': preferredPriceMax,
        'email_notifications': emailNotifications,
        'push_notifications': pushNotifications,
        'order_updates_notifications': orderUpdatesNotifications,
        'promo_notifications': promoNotifications,
        'preferred_currency': preferredCurrency,
      };
}
