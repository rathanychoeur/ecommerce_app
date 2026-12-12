import '../core/utils/json_parsers.dart';

class CouponModel {
  const CouponModel({
    required this.id,
    required this.code,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.minOrderAmount,
    this.maxUses,
    required this.usedCount,
    this.startsAt,
    this.expiresAt,
    required this.isActive,
  });

  final String id;
  final String code;
  final String description;
  final String discountType; // 'percent' | 'fixed'
  final double discountValue;
  final double minOrderAmount;
  final int? maxUses;
  final int usedCount;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final bool isActive;

  bool get isCurrentlyValid {
    if (!isActive) return false;
    final now = DateTime.now();
    if (startsAt != null && startsAt!.isAfter(now)) return false;
    if (expiresAt != null && expiresAt!.isBefore(now)) return false;
    if (maxUses != null && usedCount >= maxUses!) return false;
    return true;
  }

  double computeDiscount(double subtotal) {
    if (subtotal < minOrderAmount) return 0;
    if (discountType == 'percent') {
      final val = (subtotal * discountValue) / 100.0;
      return val > subtotal ? subtotal : val;
    }
    return discountValue > subtotal ? subtotal : discountValue;
  }

  factory CouponModel.fromJson(Map<String, dynamic> json) {
    return CouponModel(
      id: (json['id'] ?? '') as String,
      code: (json['code'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      discountType: (json['discount_type'] ?? 'percent') as String,
      discountValue: parseDouble(json['discount_value']),
      minOrderAmount: parseDouble(json['min_order_amount']),
      maxUses: json['max_uses'] == null ? null : parseInt(json['max_uses']),
      usedCount: parseInt(json['used_count']),
      startsAt: parseDateTime(json['starts_at']),
      expiresAt: parseDateTime(json['expires_at']),
      isActive: (json['is_active'] ?? true) as bool,
    );
  }
}

class SubscriberModel {
  const SubscriberModel({
    required this.id,
    required this.email,
    required this.isActive,
    this.createdAt,
  });

  final String id;
  final String email;
  final bool isActive;
  final DateTime? createdAt;

  factory SubscriberModel.fromJson(Map<String, dynamic> json) {
    return SubscriberModel(
      id: (json['id'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      isActive: (json['is_active'] ?? true) as bool,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class ShippingRateModel {
  const ShippingRateModel({
    required this.id,
    this.countryId,
    required this.countryName,
    required this.amount,
    required this.isDefaultFallback,
  });

  final String id;
  final int? countryId;
  final String countryName;
  final double amount;
  final bool isDefaultFallback;

  factory ShippingRateModel.fromJson(Map<String, dynamic> json) {
    return ShippingRateModel(
      id: (json['id'] ?? '') as String,
      countryId: json['country_id'] == null ? null : parseInt(json['country_id']),
      countryName: (json['country_name'] ?? '') as String,
      amount: parseDouble(json['amount']),
      isDefaultFallback: (json['is_default_fallback'] ?? false) as bool,
    );
  }
}

class AttributeOption {
  const AttributeOption({required this.id, required this.name});

  final int id;
  final String name;

  factory AttributeOption.fromJson(Map<String, dynamic> json) {
    return AttributeOption(
      id: parseInt(json['id']),
      name: (json['name'] ?? '') as String,
    );
  }
}

class ShippingMethodModel {
  const ShippingMethodModel({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.price,
    this.freeOverAmount,
    required this.estimatedDaysMin,
    required this.estimatedDaysMax,
    required this.sortOrder,
    required this.isActive,
  });

  final String id;
  final String code;
  final String name;
  final String description;
  final double price;
  final double? freeOverAmount;
  final int estimatedDaysMin;
  final int estimatedDaysMax;
  final int sortOrder;
  final bool isActive;

  double computeFee(double subtotal) {
    if (freeOverAmount != null && subtotal >= freeOverAmount!) {
      return 0.0;
    }
    return price;
  }

  double computeFeeWithCountryRate(
    double subtotal, {
    double? countryRateAmount,
  }) {
    if (freeOverAmount != null && subtotal >= freeOverAmount!) {
      return 0.0;
    }
    if (price == 0) return 0.0;
    if (countryRateAmount == null) return price;
    if (code.toLowerCase() == 'standard') return countryRateAmount;
    return countryRateAmount > price ? countryRateAmount : price;
  }

  factory ShippingMethodModel.fromJson(Map<String, dynamic> json) {
    return ShippingMethodModel(
      id: (json['id'] ?? '') as String,
      code: (json['code'] ?? 'standard') as String,
      name: (json['name'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      price: parseDouble(json['price']),
      freeOverAmount: parseNullableDouble(json['free_over_amount']),
      estimatedDaysMin: parseInt(json['estimated_days_min'], fallback: 1),
      estimatedDaysMax: parseInt(json['estimated_days_max'], fallback: 3),
      sortOrder: parseInt(json['sort_order']),
      isActive: (json['is_active'] ?? true) as bool,
    );
  }
}
