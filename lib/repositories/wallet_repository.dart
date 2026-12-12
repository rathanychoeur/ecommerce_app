import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/wallet_models.dart';

/// Server-authoritative Customer Wallet repository.
/// Never performs direct client writes to wallet balances or ledger records;
/// all mutations execute strictly inside atomic PostgreSQL RPCs / Edge Functions.
class WalletRepository {
  WalletRepository(this._client);

  final SupabaseClient _client;

  Future<WalletModel> fetchOrCreateMyWallet() async {
    try {
      final res = await _client.rpc('get_or_create_my_wallet');
      return WalletModel.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> setWalletPin({
    required String newPin,
    String? currentPin,
  }) async {
    try {
      await _client.rpc(
        'set_wallet_pin',
        params: {
          'p_new_pin': newPin.trim(),
          'p_current_pin':
              currentPin == null || currentPin.isEmpty ? null : currentPin.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<WalletDepositModel> createDepositRequest({
    required double amountUsd,
    required String method,
    required String currency,
    required String idempotencyKey,
    String? referenceNote,
  }) async {
    try {
      final res = await _client.rpc(
        'create_wallet_deposit_request',
        params: {
          'p_amount_usd': amountUsd,
          'p_method': method,
          'p_currency': currency,
          'p_idempotency_key': idempotencyKey,
          'p_reference_note': referenceNote?.trim(),
        },
      );
      return WalletDepositModel.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<WalletWithdrawalModel> requestWithdrawal({
    required double amountUsd,
    required String destinationType,
    required String destinationAccount,
    required String destinationName,
    required String pin,
    required String idempotencyKey,
  }) async {
    try {
      final res = await _client.rpc(
        'request_wallet_withdrawal',
        params: {
          'p_amount_usd': amountUsd,
          'p_destination_type': destinationType,
          'p_destination_account': destinationAccount.trim(),
          'p_destination_name': destinationName.trim(),
          'p_pin': pin.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      );
      return WalletWithdrawalModel.fromJson(
          Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<WalletTransactionModel>> fetchMyTransactions() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_transactions')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(60);
      return (data as List)
          .map((e) => WalletTransactionModel.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<WalletDepositModel>> fetchMyDeposits() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_deposits')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(30);
      return (data as List)
          .map((e) =>
              WalletDepositModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<WalletWithdrawalModel>> fetchMyWithdrawals() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_withdrawals')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(30);
      return (data as List)
          .map((e) => WalletWithdrawalModel.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // P2P TRANSFER
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>> transferFunds({
    required String recipientIdentifier,
    required double amountUsd,
    required String pin,
    String? note,
    String? idempotencyKey,
  }) async {
    try {
      final res = await _client.rpc(
        'transfer_wallet_funds',
        params: {
          'p_recipient_identifier': recipientIdentifier.trim(),
          'p_amount_usd': amountUsd,
          'p_pin': pin.trim(),
          'p_note': note?.trim().isEmpty == true ? null : note?.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // MONEY REQUESTS
  // -------------------------------------------------------------------------
  Future<List<WalletRequestModel>> fetchMyMoneyRequests() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_requests')
          .select(
            '*, requester:profiles!wallet_requests_requester_id_fkey(full_name, email), payer:profiles!wallet_requests_payer_id_fkey(full_name, email)',
          )
          .or('requester_id.eq.${user.id},payer_id.eq.${user.id}')
          .order('created_at', ascending: false)
          .limit(40);
      return (data as List)
          .map((e) =>
              WalletRequestModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<WalletRequestModel> createMoneyRequest({
    required String payerIdentifier,
    required double amountUsd,
    String? note,
  }) async {
    try {
      final res = await _client.rpc(
        'create_wallet_money_request',
        params: {
          'p_payer_identifier': payerIdentifier.trim(),
          'p_amount_usd': amountUsd,
          'p_note': note?.trim().isEmpty == true ? null : note?.trim(),
        },
      );
      return WalletRequestModel.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> respondMoneyRequest({
    required String requestId,
    required String action,
    String? pin,
  }) async {
    try {
      await _client.rpc(
        'respond_wallet_money_request',
        params: {
          'p_request_id': requestId,
          'p_action': action,
          'p_pin': pin?.trim().isEmpty == true ? null : pin?.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // PAY EXISTING ORDER DIRECTLY WITH WALLET
  // -------------------------------------------------------------------------
  Future<void> payOrderWithWallet({
    required String orderId,
    required String pin,
  }) async {
    try {
      await _client.rpc(
        'pay_order_with_wallet',
        params: {
          'p_order_id': orderId,
          'p_pin': pin.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // E-VOUCHERS
  // -------------------------------------------------------------------------
  Future<List<WalletVoucherModel>> fetchMyVouchers() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_vouchers')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              WalletVoucherModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<WalletVoucherModel> purchaseEVoucher({
    required double amountUsd,
    required String pin,
    String? idempotencyKey,
  }) async {
    try {
      final res = await _client.rpc(
        'purchase_wallet_evoucher',
        params: {
          'p_amount_usd': amountUsd,
          'p_pin': pin.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      );
      return WalletVoucherModel.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // LINKED CARDS
  // -------------------------------------------------------------------------
  Future<List<WalletCardModel>> fetchMyCards() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('wallet_cards')
          .select()
          .eq('user_id', user.id)
          .order('is_default', ascending: false)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) =>
              WalletCardModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<WalletCardModel> addCard({
    required String cardBrand,
    required String last4,
    required String holderName,
    required int expiryMonth,
    required int expiryYear,
    String? bankName,
    bool isDefault = false,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Authentication required.');
    }
    try {
      if (isDefault) {
        await _client
            .from('wallet_cards')
            .update({'is_default': false})
            .eq('user_id', user.id);
      }
      final data = await _client
          .from('wallet_cards')
          .insert({
            'user_id': user.id,
            'card_brand': cardBrand,
            'last4': last4,
            'holder_name': holderName.trim(),
            'expiry_month': expiryMonth,
            'expiry_year': expiryYear,
            'bank_name':
                bankName?.trim().isEmpty == true ? null : bankName?.trim(),
            'is_default': isDefault,
          })
          .select()
          .single();
      return WalletCardModel.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> setDefaultCard(String cardId) async {
    try {
      await _client.rpc(
        'set_default_wallet_card',
        params: {'p_card_id': cardId},
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteCard(String cardId) async {
    try {
      await _client.from('wallet_cards').delete().eq('id', cardId);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
