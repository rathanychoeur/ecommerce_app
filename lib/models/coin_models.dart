import '../core/utils/json_parsers.dart';

class StoreSettingsModel {
  const StoreSettingsModel({
    this.id = 1,
    this.usdToKhrRate = 4100.0,
    this.coinsPerUsd = 100,
    this.welcomeBonusEnabled = true,
    this.welcomeBonusCoins = 500,
    this.welcomeBonusTitle = 'Welcome Gift! Claim Free Aura Coins',
    this.storeName = 'AuraStore',
    this.storeEmail = 'support@aurastore.kh',
    this.storePhone = '+855 12 345 678',
    this.storeAddress = 'Phnom Penh, Cambodia',
    this.bakongAccountId = 'rathanychoeur@bkrt',
    this.bakongMerchantName = 'AuraStore',
    this.codEnabled = true,
    this.khqrEnabled = true,
    this.walletEnabled = true,
    this.flashSaleTitle = 'FLASH DEALS',
    this.flashSaleSubtitle = 'Limited-time discounts & coin drops',
    this.flashSaleActive = true,
    this.flashSaleEndsAt,
    this.flashSalePromoBadge = 'MEGA PROMO',
    this.updatedAt,
  });

  final int id;
  final double usdToKhrRate;
  final int coinsPerUsd;
  final bool welcomeBonusEnabled;
  final int welcomeBonusCoins;
  final String welcomeBonusTitle;
  final String storeName;
  final String storeEmail;
  final String storePhone;
  final String storeAddress;
  final String bakongAccountId;
  final String bakongMerchantName;
  final bool codEnabled;
  final bool khqrEnabled;
  final bool walletEnabled;
  final String flashSaleTitle;
  final String flashSaleSubtitle;
  final bool flashSaleActive;
  final DateTime? flashSaleEndsAt;
  final String flashSalePromoBadge;
  final DateTime? updatedAt;

  Duration get flashSaleRemaining {
    if (!flashSaleActive || flashSaleEndsAt == null) return Duration.zero;
    final diff = flashSaleEndsAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  factory StoreSettingsModel.fromJson(Map<String, dynamic> json) {
    return StoreSettingsModel(
      id: parseInt(json['id'], fallback: 1),
      usdToKhrRate: parseDouble(json['usd_to_khr_rate'], fallback: 4100.0),
      coinsPerUsd: parseInt(json['coins_per_usd'], fallback: 100),
      welcomeBonusEnabled: (json['welcome_bonus_enabled'] ?? true) as bool,
      welcomeBonusCoins: parseInt(json['welcome_bonus_coins'], fallback: 500),
      welcomeBonusTitle:
          (json['welcome_bonus_title'] ?? 'Welcome Gift! Claim Free Aura Coins')
              as String,
      storeName: (json['store_name'] ?? 'AuraStore') as String,
      storeEmail: (json['store_email'] ?? 'support@aurastore.kh') as String,
      storePhone: (json['store_phone'] ?? '+855 12 345 678') as String,
      storeAddress:
          (json['store_address'] ?? 'Phnom Penh, Cambodia') as String,
      bakongAccountId:
          (json['bakong_account_id'] ?? 'rathanychoeur@bkrt') as String,
      bakongMerchantName:
          (json['bakong_merchant_name'] ?? 'AuraStore') as String,
      codEnabled: (json['cod_enabled'] ?? true) as bool,
      khqrEnabled: (json['khqr_enabled'] ?? true) as bool,
      walletEnabled: (json['wallet_enabled'] ?? true) as bool,
      flashSaleTitle: (json['flash_sale_title'] ?? 'FLASH DEALS') as String,
      flashSaleSubtitle: (json['flash_sale_subtitle'] ??
              'Limited-time discounts & coin drops')
          as String,
      flashSaleActive: (json['flash_sale_active'] ?? true) as bool,
      flashSaleEndsAt: parseDateTime(json['flash_sale_ends_at']),
      flashSalePromoBadge:
          (json['flash_sale_promo_badge'] ?? 'MEGA PROMO') as String,
      updatedAt: parseDateTime(json['updated_at']),
    );
  }
}

class CoinCampaignModel {
  const CoinCampaignModel({
    required this.id,
    required this.title,
    this.description = '',
    this.campaignType = 'festival',
    required this.coinAmount,
    this.badgeText = 'FREE COINS',
    this.startsAt,
    this.endsAt,
    this.maxClaims,
    this.claimedCount = 0,
    this.isActive = true,
    this.createdAt,
  });

  final String id;
  final String title;
  final String description;
  final String campaignType;
  final int coinAmount;
  final String badgeText;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int? maxClaims;
  final int claimedCount;
  final bool isActive;
  final DateTime? createdAt;

  bool get isCurrentlyClaimable {
    if (!isActive) return false;
    final now = DateTime.now();
    if (startsAt != null && startsAt!.isAfter(now)) return false;
    if (endsAt != null && endsAt!.isBefore(now)) return false;
    if (maxClaims != null && claimedCount >= maxClaims!) return false;
    return true;
  }

  factory CoinCampaignModel.fromJson(Map<String, dynamic> json) {
    return CoinCampaignModel(
      id: json['id'] as String,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      campaignType: (json['campaign_type'] ?? 'festival') as String,
      coinAmount: parseInt(json['coin_amount']),
      badgeText: (json['badge_text'] ?? 'FREE COINS') as String,
      startsAt: parseDateTime(json['starts_at']),
      endsAt: parseDateTime(json['ends_at']),
      maxClaims:
          json['max_claims'] == null ? null : parseInt(json['max_claims']),
      claimedCount: parseInt(json['claimed_count']),
      isActive: (json['is_active'] ?? true) as bool,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class CoinClaimModel {
  const CoinClaimModel({
    required this.id,
    required this.campaignId,
    required this.userId,
    required this.coinsAwarded,
    this.claimedAt,
  });

  final String id;
  final String campaignId;
  final String userId;
  final int coinsAwarded;
  final DateTime? claimedAt;

  factory CoinClaimModel.fromJson(Map<String, dynamic> json) {
    return CoinClaimModel(
      id: json['id'] as String,
      campaignId: (json['campaign_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      coinsAwarded: parseInt(json['coins_awarded']),
      claimedAt: parseDateTime(json['claimed_at']),
    );
  }
}

class CoinTransactionModel {
  const CoinTransactionModel({
    required this.id,
    required this.userId,
    required this.amount,
    required this.balanceAfter,
    required this.txType,
    required this.title,
    this.referenceId,
    this.createdAt,
  });

  final String id;
  final String userId;
  final int amount;
  final int balanceAfter;
  final String txType;
  final String title;
  final String? referenceId;
  final DateTime? createdAt;

  bool get isCredit => amount > 0;

  factory CoinTransactionModel.fromJson(Map<String, dynamic> json) {
    return CoinTransactionModel(
      id: json['id'] as String,
      userId: (json['user_id'] ?? '') as String,
      amount: parseInt(json['amount']),
      balanceAfter: parseInt(json['balance_after']),
      txType: (json['tx_type'] ?? 'reward') as String,
      title: (json['title'] ?? '') as String,
      referenceId: json['reference_id'] as String?,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}
