/// Application constants for business rules and storage buckets.
class AppConstants {
  AppConstants._();

  static const String productImagesBucket = 'product-images';
  static const String avatarsBucket = 'avatars';
  static const String userUploadsBucket = 'user-uploads';

  static const double freeShippingThreshold = 100.0;
  static const double standardShippingFee = 5.0;
  static const double expressShippingFee = 12.0;

  static const String onboardingSeenKey = 'aurastore_onboarding_seen';
  static const String themeModeKey = 'aurastore_theme_mode';
  static const String currencyCodeKey = 'aurastore_currency_code';
  static const String recentSearchesKey = 'aurastore_recent_searches';
  static const String quickBiometricKey = 'aurastore_quick_biometric_enabled';
  static const String guestCartKey = 'aurastore_guest_cart_v1';
  static const String guestWishlistKey = 'aurastore_guest_wishlist_v1';
  static const String walletBalanceHiddenKey = 'aurastore_wallet_balance_hidden_v1';

  static const double mobileBreakpoint = 640;
  static const double tabletBreakpoint = 1024;
  static const double desktopBreakpoint = 1280;
}
