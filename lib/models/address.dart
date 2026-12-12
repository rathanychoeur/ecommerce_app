class Address {
  const Address({
    required this.id,
    required this.userId,
    required this.label,
    required this.recipientName,
    required this.phone,
    required this.streetLine1,
    this.streetLine2,
    required this.city,
    required this.stateProvince,
    required this.postalCode,
    required this.country,
    required this.isDefault,
  });

  final String id;
  final String userId;
  final String label;
  final String recipientName;
  final String phone;
  final String streetLine1;
  final String? streetLine2;
  final String city;
  final String stateProvince;
  final String postalCode;
  final String country;
  final bool isDefault;

  String get formattedAddress {
    final parts = [
      streetLine1,
      if (streetLine2 != null && streetLine2!.trim().isNotEmpty) streetLine2!,
      city,
      if (stateProvince.trim().isNotEmpty) stateProvince,
      if (postalCode.trim().isNotEmpty) postalCode,
      country,
    ];
    return parts.join(', ');
  }

  factory Address.fromJson(Map<String, dynamic> json) {
    return Address(
      id: (json['id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      label: (json['label'] ?? 'Home') as String,
      recipientName: (json['recipient_name'] ?? '') as String,
      phone: (json['phone'] ?? '') as String,
      streetLine1: (json['street_line_1'] ?? '') as String,
      streetLine2: json['street_line_2'] as String?,
      city: (json['city'] ?? '') as String,
      stateProvince: (json['state_province'] ?? '') as String,
      postalCode: (json['postal_code'] ?? '') as String,
      country: (json['country'] ?? 'Cambodia') as String,
      isDefault: (json['is_default'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toWriteJson(String uid) => {
        'user_id': uid,
        'label': label,
        'recipient_name': recipientName,
        'phone': phone,
        'street_line_1': streetLine1,
        'street_line_2': streetLine2,
        'city': city,
        'state_province': stateProvince,
        'postal_code': postalCode,
        'country': country,
        'is_default': isDefault,
      };
}
