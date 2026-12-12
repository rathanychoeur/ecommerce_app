import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';

class OrderSuccessScreen extends ConsumerWidget {
  const OrderSuccessScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderDetailProvider(orderId));
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text('Order Confirmation'),
      ),
      body: orderAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (order) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: AnimatedEntrance(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 72,
                          color: AppTheme.successColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Order Placed!',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          order.orderNumber,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.accentColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            StatusBadge(status: order.status),
                            const SizedBox(width: 8),
                            StatusBadge(status: order.paymentStatus),
                          ],
                        ),
                        const Divider(height: 28),
                        _InfoRow(
                          'Subtotal',
                          AppFormatters.displayMoney(
                            order.subtotal,
                            currencyCode: currencyCode,
                            khrRate: settings.usdToKhrRate,
                          ),
                        ),
                        if (order.discountAmount > 0)
                          _InfoRow(
                            order.coinsUsed > 0
                                ? 'Saved (${order.coinsUsed} Coins)'
                                : 'Discount',
                            '-${AppFormatters.displayMoney(order.discountAmount, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                          ),
                        _InfoRow(
                          'Shipping',
                          AppFormatters.displayMoney(
                            order.shippingFee,
                            currencyCode: currencyCode,
                            khrRate: settings.usdToKhrRate,
                          ),
                        ),
                        _InfoRow(
                          'Total Paid / Due',
                          AppFormatters.displayMoney(
                            order.totalAmount,
                            currencyCode: currencyCode,
                            khrRate: settings.usdToKhrRate,
                          ),
                          bold: true,
                        ),
                      const SizedBox(height: 8),
                      _InfoRow('Payment Method', order.paymentMethod.toUpperCase()),
                      _InfoRow('Ship To', order.formattedShippingAddress),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: () =>
                            context.go('/orders/${order.id}/tracking'),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Track Order'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => context.go('/home'),
                        child: const Text('Continue Shopping'),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: Text(label, style: style)),
          Expanded(
            flex: 6,
            child: Text(value, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
