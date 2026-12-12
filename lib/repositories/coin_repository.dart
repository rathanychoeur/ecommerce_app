import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../core/utils/json_parsers.dart';
import '../models/coin_models.dart';

class CoinClaimResult {
  const CoinClaimResult({
    required this.coinsAwarded,
    required this.coinBalance,
  });

  final int coinsAwarded;
  final int coinBalance;

  factory CoinClaimResult.fromJson(Map<String, dynamic> json) {
    return CoinClaimResult(
      coinsAwarded: parseInt(json['coins_awarded']),
      coinBalance: parseInt(json['coin_balance']),
    );
  }
}

class DailyCheckinResult {
  const DailyCheckinResult({
    required this.coinsAwarded,
    required this.coinBalance,
    required this.streak,
  });

  final int coinsAwarded;
  final int coinBalance;
  final int streak;

  factory DailyCheckinResult.fromJson(Map<String, dynamic> json) {
    return DailyCheckinResult(
      coinsAwarded: parseInt(json['coins_awarded']),
      coinBalance: parseInt(json['coin_balance']),
      streak: parseInt(json['streak'], fallback: 1),
    );
  }
}

class CoinRepository {
  CoinRepository(this._client);

  final SupabaseClient _client;

  Future<StoreSettingsModel> fetchStoreSettings() async {
    try {
      final data = await _client
          .from('store_settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (data == null) return const StoreSettingsModel();
      return StoreSettingsModel.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      return const StoreSettingsModel();
    }
  }

  Future<List<CoinCampaignModel>> fetchActiveCampaigns() async {
    try {
      final data = await _client
          .from('coin_campaigns')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              CoinCampaignModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((c) => c.isCurrentlyClaimable)
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CoinClaimModel>> fetchMyClaims() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('coin_claims')
          .select()
          .eq('user_id', user.id)
          .order('claimed_at', ascending: false);
      return (data as List)
          .map((e) =>
              CoinClaimModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CoinTransactionModel>> fetchMyTransactions() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('coin_transactions')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(50);
      return (data as List)
          .map((e) => CoinTransactionModel.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<CoinClaimResult> claimWelcomeCoins() async {
    try {
      final res = await _client.rpc('claim_welcome_coins');
      return CoinClaimResult.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<CoinClaimResult> claimCampaign(String campaignId) async {
    try {
      final res = await _client.rpc(
        'claim_coin_campaign',
        params: {'p_campaign_id': campaignId},
      );
      return CoinClaimResult.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<DailyCheckinResult> claimDailyCheckin() async {
    try {
      final res = await _client.rpc('claim_daily_checkin');
      return DailyCheckinResult.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
