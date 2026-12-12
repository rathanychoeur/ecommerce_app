import '../core/utils/json_parsers.dart';

class Profile {
  const Profile({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    this.avatarUrl,
    required this.role,
    required this.isActive,
    this.coinBalance = 0,
    this.welcomeCoinClaimed = false,
    this.preferredCurrency = 'USD',
    this.staffPermissions = const [],
    this.lastCheckinDate,
    this.checkinStreak = 0,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String email;
  final String fullName;
  final String? phone;
  final String? avatarUrl;
  final String role;
  final bool isActive;
  final int coinBalance;
  final bool welcomeCoinClaimed;
  final String preferredCurrency;
  final List<String> staffPermissions;
  final DateTime? lastCheckinDate;
  final int checkinStreak;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAdmin => role == 'admin' && isActive;
  bool get isManager => role == 'manager' && isActive;
  bool get isStaffOrAdmin =>
      (role == 'admin' || role == 'staff' || role == 'manager') && isActive;
  bool get isCustomer => role == 'customer';

  bool get hasCheckedInToday {
    if (lastCheckinDate == null) return false;
    final phnomPenhToday = DateTime.now().toUtc().add(const Duration(hours: 7));
    return lastCheckinDate!.year == phnomPenhToday.year &&
        lastCheckinDate!.month == phnomPenhToday.month &&
        lastCheckinDate!.day == phnomPenhToday.day;
  }

  /// Granular staff/manager/admin permission check.
  bool hasPermission(String? permission) {
    if (!isStaffOrAdmin) return false;
    if (isAdmin || isManager) return true;
    if (permission == null) return true;
    if (permission == '__super_admin__') return false;
    return staffPermissions.contains(permission);
  }

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      email: (json['email'] ?? '') as String,
      fullName: (json['full_name'] ?? '') as String,
      phone: json['phone'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      role: (json['role'] ?? 'customer') as String,
      isActive: (json['is_active'] ?? true) as bool,
      coinBalance: parseInt(json['coin_balance']),
      welcomeCoinClaimed: (json['welcome_coin_claimed'] ?? false) as bool,
      preferredCurrency: (json['preferred_currency'] ?? 'USD') as String,
      staffPermissions: parseStringList(json['staff_permissions']),
      lastCheckinDate: parseDateTime(json['last_checkin_date']),
      checkinStreak: parseInt(json['checkin_streak']),
      createdAt: parseDateTime(json['created_at']),
      updatedAt: parseDateTime(json['updated_at']),
    );
  }

  Profile copyWith({
    String? fullName,
    String? phone,
    String? avatarUrl,
    String? role,
    bool? isActive,
    int? coinBalance,
    bool? welcomeCoinClaimed,
    String? preferredCurrency,
    List<String>? staffPermissions,
    DateTime? lastCheckinDate,
    int? checkinStreak,
  }) {
    return Profile(
      id: id,
      email: email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      coinBalance: coinBalance ?? this.coinBalance,
      welcomeCoinClaimed: welcomeCoinClaimed ?? this.welcomeCoinClaimed,
      preferredCurrency: preferredCurrency ?? this.preferredCurrency,
      staffPermissions: staffPermissions ?? this.staffPermissions,
      lastCheckinDate: lastCheckinDate ?? this.lastCheckinDate,
      checkinStreak: checkinStreak ?? this.checkinStreak,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
