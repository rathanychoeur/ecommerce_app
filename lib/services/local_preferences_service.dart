import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_constants.dart';

class GuestCartEntry {
  const GuestCartEntry({
    required this.productId,
    required this.quantity,
    this.selectedSize = '',
    this.selectedColor = '',
  });

  final String productId;
  final int quantity;
  final String selectedSize;
  final String selectedColor;

  String get localId => 'guest:$productId|$selectedSize|$selectedColor';

  GuestCartEntry copyWith({int? quantity}) => GuestCartEntry(
        productId: productId,
        quantity: quantity ?? this.quantity,
        selectedSize: selectedSize,
        selectedColor: selectedColor,
      );

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity,
        'selected_size': selectedSize,
        'selected_color': selectedColor,
      };

  factory GuestCartEntry.fromJson(Map<String, dynamic> json) => GuestCartEntry(
        productId: (json['product_id'] ?? '') as String,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        selectedSize: (json['selected_size'] ?? '') as String,
        selectedColor: (json['selected_color'] ?? '') as String,
      );
}

class LocalPreferencesService {
  const LocalPreferencesService(this._prefs);

  final SharedPreferences _prefs;

  bool get hasSeenOnboarding =>
      _prefs.getBool(AppConstants.onboardingSeenKey) ?? false;

  Future<void> setOnboardingSeen() async {
    await _prefs.setBool(AppConstants.onboardingSeenKey, true);
  }

  ThemeMode get themeMode {
    final value = _prefs.getString(AppConstants.themeModeKey);
    return switch (value) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(AppConstants.themeModeKey, value);
  }

  String get currencyCode {
    final code = _prefs.getString(AppConstants.currencyCodeKey);
    return code == 'KHR' ? 'KHR' : 'USD';
  }

  Future<void> setCurrencyCode(String code) async {
    await _prefs.setString(
      AppConstants.currencyCodeKey,
      code.toUpperCase() == 'KHR' ? 'KHR' : 'USD',
    );
  }

  List<String> get recentSearches =>
      _prefs.getStringList(AppConstants.recentSearchesKey) ?? const [];

  Future<List<String>> addRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return recentSearches;
    final list = recentSearches
        .where((e) => e.toLowerCase() != clean.toLowerCase())
        .toList();
    list.insert(0, clean);
    final trimmed = list.take(8).toList();
    await _prefs.setStringList(AppConstants.recentSearchesKey, trimmed);
    return trimmed;
  }

  Future<void> clearRecentSearches() async {
    await _prefs.remove(AppConstants.recentSearchesKey);
  }

  bool get quickBiometricEnabled =>
      _prefs.getBool(AppConstants.quickBiometricKey) ?? true;

  Future<void> setQuickBiometricEnabled(bool enabled) async {
    await _prefs.setBool(AppConstants.quickBiometricKey, enabled);
  }

  List<GuestCartEntry> get guestCartEntries {
    final raw = _prefs.getString(AppConstants.guestCartKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => GuestCartEntry.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.productId.isNotEmpty && e.quantity > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveGuestCartEntries(List<GuestCartEntry> entries) async {
    if (entries.isEmpty) {
      await _prefs.remove(AppConstants.guestCartKey);
      return;
    }
    final raw = jsonEncode(entries.map((e) => e.toJson()).toList());
    await _prefs.setString(AppConstants.guestCartKey, raw);
  }

  Future<void> clearGuestCartEntries() async {
    await _prefs.remove(AppConstants.guestCartKey);
  }

  List<String> get guestWishlistProductIds =>
      _prefs.getStringList(AppConstants.guestWishlistKey) ?? const [];

  Future<void> saveGuestWishlistProductIds(List<String> productIds) async {
    if (productIds.isEmpty) {
      await _prefs.remove(AppConstants.guestWishlistKey);
      return;
    }
    await _prefs.setStringList(AppConstants.guestWishlistKey, productIds);
  }

  Future<void> clearGuestWishlistProductIds() async {
    await _prefs.remove(AppConstants.guestWishlistKey);
  }

  bool get walletBalanceHidden =>
      _prefs.getBool(AppConstants.walletBalanceHiddenKey) ?? false;

  Future<void> setWalletBalanceHidden(bool hidden) async {
    await _prefs.setBool(AppConstants.walletBalanceHiddenKey, hidden);
  }
}
