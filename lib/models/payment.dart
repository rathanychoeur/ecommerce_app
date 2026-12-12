import '../core/utils/json_parsers.dart';

class PaymentModel {
  const PaymentModel({
    required this.id,
    required this.orderId,
    required this.userId,
    required this.method,
    required this.provider,
    required this.status,
    required this.amount,
    required this.currency,
    this.transactionReference,
    this.qrPayload,
    this.md5Hash,
    this.bakongTransactionHash,
    this.receiverAccount,
    this.receiverName,
    this.fromAccountId,
    this.paidAmount,
    this.paidCurrency,
    this.exchangeRate = 4100.0,
    this.expiresAt,
    this.verifiedAt,
    this.failureReason,
    this.createdAt,
    this.orderNumber,
  });

  final String id;
  final String orderId;
  final String userId;
  final String method;
  final String provider;
  final String status;
  final double amount;
  final String currency;
  final String? transactionReference;
  final String? qrPayload;
  final String? md5Hash;
  final String? bakongTransactionHash;
  final String? receiverAccount;
  final String? receiverName;
  final String? fromAccountId;
  final double? paidAmount;
  final String? paidCurrency;
  final double exchangeRate;
  final DateTime? expiresAt;
  final DateTime? verifiedAt;
  final String? failureReason;
  final DateTime? createdAt;
  final String? orderNumber;

  bool get isExpired =>
      status == 'expired' ||
      (expiresAt != null &&
          DateTime.now().isAfter(expiresAt!) &&
          (status == 'pending' || status == 'awaiting_verification'));

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    final orderObj = json['orders'] as Map?;
    return PaymentModel(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      userId: json['user_id'] as String,
      method: (json['method'] ?? 'cod') as String,
      provider: (json['provider'] ?? 'manual_cod') as String,
      status: (json['status'] ?? 'pending') as String,
      amount: parseDouble(json['amount']),
      currency: (json['currency'] ?? 'USD') as String,
      transactionReference: json['transaction_reference'] as String?,
      qrPayload: json['qr_payload'] as String?,
      md5Hash: json['md5_hash'] as String?,
      bakongTransactionHash: json['bakong_transaction_hash'] as String?,
      receiverAccount: json['receiver_account'] as String?,
      receiverName: json['receiver_name'] as String?,
      fromAccountId: json['from_account_id'] as String?,
      paidAmount: parseNullableDouble(json['paid_amount']),
      paidCurrency: json['paid_currency'] as String?,
      exchangeRate: parseDouble(json['exchange_rate'], fallback: 4100.0),
      expiresAt: parseDateTime(json['expires_at']),
      verifiedAt: parseDateTime(json['verified_at']),
      failureReason: json['failure_reason'] as String?,
      createdAt: parseDateTime(json['created_at']),
      orderNumber: orderObj?['order_number'] as String?,
    );
  }
}
