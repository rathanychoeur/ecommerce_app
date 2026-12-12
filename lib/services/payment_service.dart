import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';

class PaymentMethodDescriptor {
  const PaymentMethodDescriptor({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.requiresGatewayVerification,
    required this.isGatewayConfigured,
  });

  final String code;
  final String title;
  final String subtitle;
  final bool requiresGatewayVerification;
  final bool isGatewayConfigured;
}

class KhqrGenerationResult {
  const KhqrGenerationResult({
    required this.paymentId,
    required this.orderNumber,
    required this.qrString,
    required this.md5,
    required this.amount,
    required this.currency,
    required this.receiverAccount,
    required this.receiverName,
    required this.status,
    this.expiresAt,
  });

  final String paymentId;
  final String orderNumber;
  final String qrString;
  final String md5;
  final double amount;
  final String currency;
  final String receiverAccount;
  final String receiverName;
  final String status;
  final DateTime? expiresAt;
}

class PaymentVerificationResult {
  const PaymentVerificationResult({
    required this.paymentId,
    required this.status,
    required this.gatewayConfigured,
    required this.message,
    this.transactionHash,
    this.fromAccountId,
    this.paidAmount,
    this.paidCurrency,
    this.alreadyPaid = false,
    this.bakongBlocked = false,
  });

  final String paymentId;
  final String status;
  final bool gatewayConfigured;
  final String message;
  final String? transactionHash;
  final String? fromAccountId;
  final double? paidAmount;
  final String? paidCurrency;
  final bool alreadyPaid;
  final bool bakongBlocked;
}

/// Extensible payment service.
/// Dynamic Bakong KHQR generation and Open API verification run exclusively in
/// Supabase Edge Functions (`create-khqr` & `verify-payment`) using server secrets.
class PaymentService {
  PaymentService(this._client);

  final SupabaseClient _client;

  static const List<PaymentMethodDescriptor> supportedMethods = [
    PaymentMethodDescriptor(
      code: 'bakong_khqr',
      title: 'Bakong KHQR (NBC Official)',
      subtitle:
          'Pay instantly via any Cambodian banking app in USD or KHR. Verified live with National Bank of Cambodia Open API.',
      requiresGatewayVerification: true,
      isGatewayConfigured: true,
    ),
    PaymentMethodDescriptor(
      code: 'wallet',
      title: 'Aura Wallet (Instant + PIN)',
      subtitle:
          'Pay immediately using your Aura Wallet balance secured by your Wallet PIN.',
      requiresGatewayVerification: false,
      isGatewayConfigured: true,
    ),
    PaymentMethodDescriptor(
      code: 'cod',
      title: 'Cash on Delivery',
      subtitle: 'Pay in cash when your order arrives. Verified upon delivery.',
      requiresGatewayVerification: false,
      isGatewayConfigured: true,
    ),
    PaymentMethodDescriptor(
      code: 'online_gateway',
      title: 'Online Card / Gateway',
      subtitle:
          'Extensible gateway adapter (30 min expiry). Requires server-side gateway secret to settle.',
      requiresGatewayVerification: true,
      isGatewayConfigured: false,
    ),
  ];

  static PaymentMethodDescriptor describe(String code) {
    return supportedMethods.firstWhere(
      (m) => m.code == code,
      orElse: () => supportedMethods.first,
    );
  }

  /// Generates an official NBC dynamic KHQR + MD5 hash on the trusted backend.
  Future<KhqrGenerationResult> createBakongKhqr(String paymentId) async {
    try {
      final response = await _client.functions.invoke(
        'create-khqr',
        body: {'payment_id': paymentId},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      if (data['error'] != null) {
        throw AppException(data['error'].toString());
      }

      return KhqrGenerationResult(
        paymentId: (data['payment_id'] ?? paymentId) as String,
        orderNumber: (data['order_number'] ?? '') as String,
        qrString: (data['qr_string'] ?? '') as String,
        md5: (data['md5'] ?? '') as String,
        amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
        currency: (data['currency'] ?? 'USD') as String,
        receiverAccount: (data['receiver_account'] ?? '') as String,
        receiverName: (data['receiver_name'] ?? 'AuraStore') as String,
        status: (data['status'] ?? 'awaiting_verification') as String,
        expiresAt: data['expires_at'] != null
            ? DateTime.tryParse(data['expires_at'].toString())
            : null,
      );
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map && details['error'] != null) {
        throw AppException(details['error'].toString());
      }
      throw AppException.from(e);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Calls `verify-payment` Edge Function to check settlement against NBC Bakong Open API.
  Future<PaymentVerificationResult> verifyPaymentServerSide(
    String paymentId,
  ) async {
    try {
      final response = await _client.functions.invoke(
        'verify-payment',
        body: {'payment_id': paymentId},
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      return PaymentVerificationResult(
        paymentId: (data['payment_id'] ?? paymentId) as String,
        status: (data['status'] ?? 'awaiting_verification') as String,
        gatewayConfigured: (data['gateway_configured'] ?? false) as bool,
        message: (data['message'] ??
                'Payment verification checked with server.')
            as String,
        transactionHash: data['transaction_hash'] as String?,
        fromAccountId: data['from_account_id'] as String?,
        paidAmount: (data['paid_amount'] as num?)?.toDouble(),
        paidCurrency: data['paid_currency'] as String?,
        alreadyPaid: (data['already_paid'] ?? false) as bool,
        bakongBlocked: (data['bakong_blocked'] ?? false) as bool,
      );
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map) {
        return PaymentVerificationResult(
          paymentId: paymentId,
          status: (details['status'] ?? 'awaiting_verification') as String,
          gatewayConfigured: (details['gateway_configured'] ?? false) as bool,
          message: (details['message'] ??
                  details['error'] ??
                  'Gateway credentials are not configured on the server.')
              as String,
        );
      }
      throw AppException.from(e);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Generates an official NBC dynamic KHQR for a Customer Wallet Top-Up Deposit.
  Future<KhqrGenerationResult> createDepositBakongKhqr(String depositId) async {
    try {
      final response = await _client.functions.invoke(
        'create-khqr',
        body: {'deposit_id': depositId},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      if (data['error'] != null) {
        throw AppException(data['error'].toString());
      }

      return KhqrGenerationResult(
        paymentId: (data['payment_id'] ?? depositId) as String,
        orderNumber: (data['order_number'] ?? '') as String,
        qrString: (data['qr_string'] ?? '') as String,
        md5: (data['md5'] ?? '') as String,
        amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
        currency: (data['currency'] ?? 'USD') as String,
        receiverAccount: (data['receiver_account'] ?? '') as String,
        receiverName: (data['receiver_name'] ?? 'AuraStore') as String,
        status: (data['status'] ?? 'awaiting_verification') as String,
        expiresAt: data['expires_at'] != null
            ? DateTime.tryParse(data['expires_at'].toString())
            : null,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Verifies a Bakong KHQR Wallet Deposit server-side via NBC Bakong Open API.
  Future<PaymentVerificationResult> verifyDepositServerSide(
    String depositId,
  ) async {
    try {
      final response = await _client.functions.invoke(
        'verify-payment',
        body: {'deposit_id': depositId},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      return PaymentVerificationResult(
        paymentId: (data['payment_id'] ?? depositId) as String,
        status: (data['status'] ?? 'awaiting_verification') as String,
        gatewayConfigured: (data['gateway_configured'] ?? false) as bool,
        message: (data['message'] ?? 'Deposit checked with server.') as String,
        transactionHash: data['transaction_hash'] as String?,
        fromAccountId: data['from_account_id'] as String?,
        paidAmount: (data['paid_amount'] as num?)?.toDouble(),
        paidCurrency: data['paid_currency'] as String?,
        alreadyPaid: (data['already_paid'] ?? false) as bool,
        bakongBlocked: (data['bakong_blocked'] ?? false) as bool,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
