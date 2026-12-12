import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/payment.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';

class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key, required this.paymentId});

  final String paymentId;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  PaymentModel? _payment;
  bool _loading = true;
  bool _generatingQr = false;
  bool _verifying = false;
  bool _cancelling = false;
  String? _error;
  String? _statusMessage;

  Timer? _countdownTimer;
  Timer? _pollTimer;
  StreamSubscription<List<Map<String, dynamic>>>? _realtimeSub;
  Duration _remaining = Duration.zero;

  static final NumberFormat _khrNum = NumberFormat('#,##0', 'en_US');

  @override
  void initState() {
    super.initState();
    _loadPayment();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    _realtimeSub?.cancel();
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeSub = Supabase.instance.client
        .from('payments')
        .stream(primaryKey: ['id'])
        .eq('id', widget.paymentId)
        .listen((rows) {
          if (!mounted || rows.isEmpty) return;
          final status = (rows.first['status'] ?? '') as String;
          if (status == 'paid') {
            _pollTimer?.cancel();
            _countdownTimer?.cancel();
            final orderId = (rows.first['order_id'] ?? _payment?.orderId) as String?;
            ref.invalidate(myOrdersProvider);
            if (orderId != null) {
              ref.invalidate(orderDetailProvider(orderId));
              AppSnackbars.showSuccess(
                context,
                'Bakong KHQR payment verified! Order confirmed.',
              );
              context.go('/order-success/$orderId');
            }
          }
        });
  }

  String _formatPaymentAmount(PaymentModel p) {
    if (p.currency.toUpperCase() == 'KHR') {
      return '${_khrNum.format(p.amount.round())} ៛ (KHR)';
    }
    return '${AppFormatters.currency(p.amount)} USD';
  }

  Future<void> _loadPayment() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var p = await ref
          .read(orderRepositoryProvider)
          .fetchPaymentById(widget.paymentId);

      // Ensure dynamic Bakong KHQR is generated if missing and not expired/terminal
      if (p.method == 'bakong_khqr' &&
          (p.qrPayload == null ||
              p.qrPayload!.isEmpty ||
              p.qrPayload!.startsWith('PENDING_') ||
              p.md5Hash == null) &&
          !p.isExpired &&
          (p.status == 'pending' || p.status == 'awaiting_verification')) {
        if (mounted) setState(() => _generatingQr = true);
        await ref.read(paymentServiceProvider).createBakongKhqr(p.id);
        p = await ref
            .read(orderRepositoryProvider)
            .fetchPaymentById(widget.paymentId);
      }

      if (!mounted) return;
      setState(() {
        _payment = p;
        _loading = false;
        _generatingQr = false;
      });

      _startCountdown(p.expiresAt);
      _configureAutoPolling(p);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
          _generatingQr = false;
        });
      }
    }
  }

  void _startCountdown(DateTime? expiresAt) {
    _countdownTimer?.cancel();
    if (expiresAt == null) return;
    void tick() {
      final diff = expiresAt.difference(DateTime.now());
      if (!mounted) return;
      setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
      if (diff.isNegative) {
        _countdownTimer?.cancel();
        _pollTimer?.cancel();
        // Trigger server-side expiry check once countdown hits zero
        _verifyWithServer(silent: true);
      }
    }

    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _configureAutoPolling(PaymentModel p) {
    _pollTimer?.cancel();
    if (p.method == 'bakong_khqr' &&
        (p.status == 'pending' || p.status == 'awaiting_verification') &&
        !p.isExpired) {
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || _verifying) return;
        _verifyWithServer(silent: true);
      });
    }
  }

  Future<void> _verifyWithServer({bool silent = false}) async {
    if (_payment == null || _verifying) return;
    setState(() => _verifying = true);
    try {
      final res = await ref
          .read(paymentServiceProvider)
          .verifyPaymentServerSide(_payment!.id);
      if (!mounted) return;
      setState(() => _statusMessage = res.message);

      final refreshed = await ref
          .read(orderRepositoryProvider)
          .fetchPaymentById(widget.paymentId);

      if (!mounted) return;
      setState(() => _payment = refreshed);
      ref.invalidate(myOrdersProvider);
      ref.invalidate(orderDetailProvider(refreshed.orderId));

      if (res.status == 'paid') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        AppSnackbars.showSuccess(
          context,
          'Bakong KHQR payment verified! Order confirmed.',
        );
        context.go('/order-success/${refreshed.orderId}');
        return;
      }

      if (res.bakongBlocked) {
        _pollTimer?.cancel();
        return;
      }

      if (['expired', 'failed', 'cancelled', 'refunded'].contains(res.status)) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        if (!silent) {
          AppSnackbars.showError(context, res.message);
        }
      } else if (!silent) {
        AppSnackbars.showSuccess(context, res.message);
      }
    } catch (e) {
      if (mounted && !silent) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _cancelPendingOrder() async {
    if (_payment == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Payment & Order?'),
        content: const Text(
          'This will cancel your pending order and release reserved stock.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Waiting'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _cancelling = true);
    try {
      _pollTimer?.cancel();
      _countdownTimer?.cancel();
      await ref.read(orderRepositoryProvider).cancelMyOrder(_payment!.orderId);
      ref.invalidate(myOrdersProvider);
      await _loadPayment();
      if (mounted) {
        AppSnackbars.showSuccess(context, 'Order and payment cancelled.');
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/orders'),
        title: const Text('Bakong KHQR Payment'),
        actions: [
          if (_payment != null)
            IconButton(
              tooltip: 'Refresh status',
              onPressed: _verifying ? null : () => _verifyWithServer(),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: _loading || _generatingQr
          ? LoadingView(
              message: _generatingQr
                  ? 'Generating official NBC dynamic KHQR...'
                  : 'Loading payment session...',
            )
          : _error != null
              ? ErrorStateView(message: _error!, onRetry: _loadPayment)
              : _payment == null
                  ? const EmptyStateView(
                      icon: Icons.payments_outlined,
                      title: 'Payment Not Found',
                      subtitle: 'Could not locate payment record.',
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_payment!.method == 'bakong_khqr')
                                _KhqrOfficialCard(
                                  payment: _payment!,
                                  formattedAmount:
                                      _formatPaymentAmount(_payment!),
                                  remaining: _remaining,
                                )
                              else
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      children: [
                                        Text(
                                          _payment!.orderNumber ??
                                              'Order Payment',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        StatusBadge(status: _payment!.status),
                                        const SizedBox(height: 12),
                                        Text(
                                          _formatPaymentAmount(_payment!),
                                          style: theme.textTheme.headlineMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 14),
                              if (_statusMessage != null ||
                                  _payment!.failureReason != null)
                                Card(
                                  color: _payment!.status == 'paid'
                                      ? AppTheme.successColor
                                          .withValues(alpha: 0.1)
                                      : (_payment!.status == 'failed' ||
                                              _payment!.status == 'expired' ||
                                              _payment!.status == 'cancelled')
                                          ? AppTheme.dangerColor
                                              .withValues(alpha: 0.1)
                                          : AppTheme.warningColor
                                              .withValues(alpha: 0.1),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _payment!.status == 'paid'
                                              ? Icons.check_circle_outline
                                              : Icons.info_outline,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _payment!.failureReason ??
                                                _statusMessage ??
                                                '',
                                            style: const TextStyle(fontSize: 13),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (_payment!.status == 'paid' &&
                                  _payment!.bakongTransactionHash != null) ...[
                                const SizedBox(height: 10),
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Verified NBC Bakong Settlement',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                            'Tx Hash: ${_payment!.bakongTransactionHash}'),
                                        if (_payment!.fromAccountId != null)
                                          Text(
                                              'From Account: ${_payment!.fromAccountId}'),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (_payment!.status == 'pending' ||
                                  _payment!.status == 'awaiting_verification')
                                FilledButton.icon(
                                  onPressed: _verifying
                                      ? null
                                      : () => _verifyWithServer(),
                                  icon: _verifying
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.verified_outlined),
                                  label: Text(
                                    _verifying
                                        ? 'Verifying with Bakong API...'
                                        : 'Refresh Payment Status',
                                  ),
                                ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    context.go('/orders/${_payment!.orderId}'),
                                icon: const Icon(Icons.receipt_long_outlined),
                                label: const Text('View Order Details'),
                              ),
                              if (_payment!.status == 'pending' ||
                                  _payment!.status ==
                                      'awaiting_verification') ...[
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed:
                                      _cancelling ? null : _cancelPendingOrder,
                                  icon: const Icon(Icons.cancel_outlined,
                                      color: AppTheme.dangerColor),
                                  label: Text(
                                    _cancelling
                                        ? 'Cancelling...'
                                        : 'Cancel Order',
                                    style: const TextStyle(
                                        color: AppTheme.dangerColor),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
    );
  }
}

class _KhqrOfficialCard extends StatelessWidget {
  const _KhqrOfficialCard({
    required this.payment,
    required this.formattedAmount,
    required this.remaining,
  });

  final PaymentModel payment;
  final String formattedAmount;
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final isActive =
        payment.status == 'pending' || payment.status == 'awaiting_verification';
    final hasValidQr = payment.qrPayload != null &&
        payment.qrPayload!.isNotEmpty &&
        !payment.qrPayload!.startsWith('PENDING_');

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Official KHQR Red Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            color: const Color(0xFFE1232E),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'KHQR',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                  ),
                ),
                StatusBadge(status: payment.status),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payment.receiverName ?? 'AuraStore',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Official Bakong KHQR',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          payment.orderNumber ?? '',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          payment.currency.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFE1232E),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  formattedAmount,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 16),
                if (hasValidQr && isActive && !payment.isExpired)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: QrImageView(
                      data: payment.qrPayload!,
                      size: 230,
                      backgroundColor: Colors.white,
                    ),
                  )
                else
                  Container(
                    height: 180,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          payment.status == 'paid'
                              ? Icons.check_circle
                              : Icons.qr_code_2,
                          size: 56,
                          color: payment.status == 'paid'
                              ? AppTheme.successColor
                              : Colors.grey,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          payment.status == 'paid'
                              ? 'Payment Complete'
                              : 'QR ${payment.status.toUpperCase()}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                if (payment.expiresAt != null && isActive)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: remaining > Duration.zero
                          ? AppTheme.warningColor.withValues(alpha: 0.12)
                          : AppTheme.dangerColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      remaining > Duration.zero
                          ? 'Expires in ${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')} • Auto-checking every 5s'
                          : 'QR expired',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: remaining > Duration.zero
                            ? AppTheme.warningColor
                            : AppTheme.dangerColor,
                      ),
                    ),
                  ),
                if (payment.md5Hash != null) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      await Clipboard.setData(
                          ClipboardData(text: payment.md5Hash!));
                      if (context.mounted) {
                        AppSnackbars.showSuccess(
                            context, 'MD5 hash copied to clipboard');
                      }
                    },
                    child: Text(
                      'MD5: ${payment.md5Hash}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Scan with Bakong, ABA, ACLEDA, Wing, or any KHQR-supported banking app.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
