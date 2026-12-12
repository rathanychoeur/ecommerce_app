import '../core/utils/json_parsers.dart';

class WalletModel {
  const WalletModel({
    required this.id,
    required this.userId,
    this.balance = 0.0,
    this.currency = 'USD',
    this.hasPin = false,
    this.isFrozen = false,
    this.ledgerBalance = 0.0,
    this.isReconciled = true,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final double balance;
  final String currency;
  final bool hasPin;
  final bool isFrozen;
  final double ledgerBalance;
  final bool isReconciled;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory WalletModel.fromJson(Map<String, dynamic> json) {
    final bal = parseDouble(json['balance']);
    return WalletModel(
      id: json['id'] as String,
      userId: (json['user_id'] ?? '') as String,
      balance: bal,
      currency: (json['currency'] ?? 'USD') as String,
      hasPin: (json['has_pin'] ?? false) as bool,
      isFrozen: (json['is_frozen'] ?? false) as bool,
      ledgerBalance: json['ledger_balance'] != null
          ? parseDouble(json['ledger_balance'])
          : bal,
      isReconciled: (json['is_reconciled'] ?? true) as bool,
      createdAt: parseDateTime(json['created_at']),
      updatedAt: parseDateTime(json['updated_at']),
    );
  }
}

class WalletTransactionModel {
  const WalletTransactionModel({
    required this.id,
    required this.walletId,
    required this.userId,
    required this.txType,
    required this.amount,
    required this.balanceAfter,
    required this.status,
    required this.title,
    this.referenceType,
    this.referenceId,
    this.idempotencyKey,
    this.createdAt,
  });

  final String id;
  final String walletId;
  final String userId;
  final String txType;
  final double amount;
  final double balanceAfter;
  final String status;
  final String title;
  final String? referenceType;
  final String? referenceId;
  final String? idempotencyKey;
  final DateTime? createdAt;

  bool get isCredit => amount >= 0;

  factory WalletTransactionModel.fromJson(Map<String, dynamic> json) {
    return WalletTransactionModel(
      id: json['id'] as String,
      walletId: (json['wallet_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      txType: (json['tx_type'] ?? 'deposit') as String,
      amount: parseDouble(json['amount']),
      balanceAfter: parseDouble(json['balance_after']),
      status: (json['status'] ?? 'completed') as String,
      title: (json['title'] ?? '') as String,
      referenceType: json['reference_type'] as String?,
      referenceId: json['reference_id'] as String?,
      idempotencyKey: json['idempotency_key'] as String?,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletDepositModel {
  const WalletDepositModel({
    required this.id,
    required this.walletId,
    required this.userId,
    required this.method,
    required this.amountUsd,
    required this.payAmount,
    required this.payCurrency,
    required this.status,
    this.qrPayload,
    this.md5Hash,
    this.bakongTransactionHash,
    this.receiverAccount,
    this.receiverName,
    this.referenceNote,
    this.expiresAt,
    this.verifiedAt,
    this.createdAt,
  });

  final String id;
  final String walletId;
  final String userId;
  final String method;
  final double amountUsd;
  final double payAmount;
  final String payCurrency;
  final String status;
  final String? qrPayload;
  final String? md5Hash;
  final String? bakongTransactionHash;
  final String? receiverAccount;
  final String? receiverName;
  final String? referenceNote;
  final DateTime? expiresAt;
  final DateTime? verifiedAt;
  final DateTime? createdAt;

  factory WalletDepositModel.fromJson(Map<String, dynamic> json) {
    return WalletDepositModel(
      id: json['id'] as String,
      walletId: (json['wallet_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      method: (json['method'] ?? 'bakong_khqr') as String,
      amountUsd: parseDouble(json['amount_usd']),
      payAmount: parseDouble(json['pay_amount']),
      payCurrency: (json['pay_currency'] ?? 'USD') as String,
      status: (json['status'] ?? 'pending') as String,
      qrPayload: json['qr_payload'] as String?,
      md5Hash: json['md5_hash'] as String?,
      bakongTransactionHash: json['bakong_transaction_hash'] as String?,
      receiverAccount: json['receiver_account'] as String?,
      receiverName: json['receiver_name'] as String?,
      referenceNote: json['reference_note'] as String?,
      expiresAt: parseDateTime(json['expires_at']),
      verifiedAt: parseDateTime(json['verified_at']),
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletWithdrawalModel {
  const WalletWithdrawalModel({
    required this.id,
    required this.walletId,
    required this.userId,
    required this.amountUsd,
    required this.destinationType,
    required this.destinationAccount,
    required this.destinationName,
    required this.status,
    this.adminNote,
    this.reviewedAt,
    this.createdAt,
  });

  final String id;
  final String walletId;
  final String userId;
  final double amountUsd;
  final String destinationType;
  final String destinationAccount;
  final String destinationName;
  final String status;
  final String? adminNote;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  factory WalletWithdrawalModel.fromJson(Map<String, dynamic> json) {
    return WalletWithdrawalModel(
      id: json['id'] as String,
      walletId: (json['wallet_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      amountUsd: parseDouble(json['amount_usd']),
      destinationType: (json['destination_type'] ?? 'BAKONG') as String,
      destinationAccount: (json['destination_account'] ?? '') as String,
      destinationName: (json['destination_name'] ?? '') as String,
      status: (json['status'] ?? 'pending_approval') as String,
      adminNote: json['admin_note'] as String?,
      reviewedAt: parseDateTime(json['reviewed_at']),
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletRequestModel {
  const WalletRequestModel({
    required this.id,
    required this.requesterId,
    required this.payerId,
    required this.amountUsd,
    this.note,
    required this.status,
    this.requesterName,
    this.requesterEmail,
    this.payerName,
    this.payerEmail,
    this.respondedAt,
    this.createdAt,
  });

  final String id;
  final String requesterId;
  final String payerId;
  final double amountUsd;
  final String? note;
  final String status;
  final String? requesterName;
  final String? requesterEmail;
  final String? payerName;
  final String? payerEmail;
  final DateTime? respondedAt;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';

  factory WalletRequestModel.fromJson(Map<String, dynamic> json) {
    final req = json['requester'] as Map?;
    final payer = json['payer'] as Map?;
    return WalletRequestModel(
      id: (json['id'] ?? '') as String,
      requesterId: (json['requester_id'] ?? '') as String,
      payerId: (json['payer_id'] ?? '') as String,
      amountUsd: parseDouble(json['amount_usd']),
      note: json['note'] as String?,
      status: (json['status'] ?? 'pending') as String,
      requesterName: req?['full_name'] as String?,
      requesterEmail: req?['email'] as String?,
      payerName: payer?['full_name'] as String?,
      payerEmail: payer?['email'] as String?,
      respondedAt: parseDateTime(json['responded_at']),
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletVoucherModel {
  const WalletVoucherModel({
    required this.id,
    required this.userId,
    this.couponId,
    required this.code,
    required this.amountUsd,
    required this.status,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String? couponId;
  final String code;
  final double amountUsd;
  final String status;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  factory WalletVoucherModel.fromJson(Map<String, dynamic> json) {
    return WalletVoucherModel(
      id: (json['id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      couponId: json['coupon_id'] as String?,
      code: (json['code'] ?? '') as String,
      amountUsd: parseDouble(json['amount_usd']),
      status: (json['status'] ?? 'active') as String,
      expiresAt: parseDateTime(json['expires_at']),
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletCardModel {
  const WalletCardModel({
    required this.id,
    required this.userId,
    required this.cardBrand,
    required this.last4,
    required this.holderName,
    required this.expiryMonth,
    required this.expiryYear,
    this.bankName,
    this.isDefault = false,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String cardBrand;
  final String last4;
  final String holderName;
  final int expiryMonth;
  final int expiryYear;
  final String? bankName;
  final bool isDefault;
  final DateTime? createdAt;

  String get formattedExpiry =>
      '${expiryMonth.toString().padLeft(2, '0')}/${expiryYear % 100}';

  factory WalletCardModel.fromJson(Map<String, dynamic> json) {
    return WalletCardModel(
      id: (json['id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      cardBrand: (json['card_brand'] ?? 'Visa') as String,
      last4: (json['last4'] ?? '0000') as String,
      holderName: (json['holder_name'] ?? '') as String,
      expiryMonth: parseInt(json['expiry_month'], fallback: 1),
      expiryYear: parseInt(json['expiry_year'], fallback: 2028),
      bankName: json['bank_name'] as String?,
      isDefault: (json['is_default'] ?? false) as bool,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class WalletUsageSummary {
  const WalletUsageSummary({
    required this.totalInflowUsd,
    required this.totalOutflowUsd,
    required this.depositsUsd,
    required this.orderSpendUsd,
    required this.transfersOutUsd,
    required this.transfersInUsd,
    required this.refundsUsd,
    required this.vouchersUsd,
    required this.withdrawalsUsd,
  });

  final double totalInflowUsd;
  final double totalOutflowUsd;
  final double depositsUsd;
  final double orderSpendUsd;
  final double transfersOutUsd;
  final double transfersInUsd;
  final double refundsUsd;
  final double vouchersUsd;
  final double withdrawalsUsd;

  static WalletUsageSummary compute(List<WalletTransactionModel> txs) {
    double inflow = 0;
    double outflow = 0;
    double deposits = 0;
    double orders = 0;
    double trfOut = 0;
    double trfIn = 0;
    double refunds = 0;
    double vouchers = 0;
    double withdrawals = 0;

    for (final tx in txs) {
      if (tx.amount >= 0) {
        inflow += tx.amount;
      } else {
        outflow += tx.amount.abs();
      }
      switch (tx.txType) {
        case 'deposit':
          deposits += tx.amount.abs();
        case 'order_payment':
          orders += tx.amount.abs();
        case 'transfer_out':
          trfOut += tx.amount.abs();
        case 'transfer_in':
          trfIn += tx.amount.abs();
        case 'order_refund':
        case 'withdrawal_refund':
          refunds += tx.amount.abs();
        case 'voucher_purchase':
          vouchers += tx.amount.abs();
        case 'withdrawal_hold':
          withdrawals += tx.amount.abs();
      }
    }

    return WalletUsageSummary(
      totalInflowUsd: inflow,
      totalOutflowUsd: outflow,
      depositsUsd: deposits,
      orderSpendUsd: orders,
      transfersOutUsd: trfOut,
      transfersInUsd: trfIn,
      refundsUsd: refunds,
      vouchersUsd: vouchers,
      withdrawalsUsd: withdrawals,
    );
  }
}
