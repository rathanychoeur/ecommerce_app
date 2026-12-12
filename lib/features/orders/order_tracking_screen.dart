import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/customer_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';

class OrderTrackingScreen extends ConsumerWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final String orderId;

  static const _steps = [
    ('pending', 'Order Placed', 'Order recorded and stock reserved.'),
    ('confirmed', 'Confirmed', 'Order & payment acknowledged.'),
    ('processing', 'Preparing', 'Items are being packed.'),
    ('shipped', 'Shipped', 'Handed off to delivery carrier.'),
    ('delivered', 'Delivered', 'Order arrived at your address.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamAsync = ref.watch(orderRealtimeProvider(orderId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: SmartBackButton(fallbackRoute: '/orders/$orderId'),
        title: const Text('Live Order Tracking'),
      ),
      body: streamAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (order) {
          final isCancelled =
              order.status == 'cancelled' || order.status == 'refunded';
          final activeIdx =
              _steps.indexWhere((s) => s.$1 == order.status).clamp(0, 4);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              order.orderNumber,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            StatusBadge(status: order.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Realtime updates enabled via Supabase Realtime.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (order.trackingNumber != null &&
                            order.trackingNumber!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Chip(
                            avatar: const Icon(Icons.qr_code_2, size: 18),
                            label: Text('Tracking #: ${order.trackingNumber}'),
                          ),
                        ],
                        if (order.estimatedDeliveryAt != null && !isCancelled)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Estimated delivery: ${AppFormatters.date(order.estimatedDeliveryAt)}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        const Divider(height: 28),
                        if (isCancelled)
                          ListTile(
                            leading: const Icon(Icons.cancel,
                                color: AppTheme.dangerColor),
                            title: Text('Order ${order.status.toUpperCase()}'),
                            subtitle: Text(
                              'Updated: ${AppFormatters.dateTime(order.cancelledAt ?? order.createdAt)}',
                            ),
                          )
                        else
                          ...List.generate(_steps.length, (i) {
                            final step = _steps[i];
                            final completed = i <= activeIdx;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Column(
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: completed
                                            ? AppTheme.successColor
                                            : theme.colorScheme
                                                .surfaceContainerLow,
                                        child: Icon(
                                          completed
                                              ? Icons.check
                                              : Icons.circle_outlined,
                                          size: 16,
                                          color: completed
                                              ? Colors.white
                                              : theme.colorScheme
                                                  .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          step.$2,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: completed
                                                ? null
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          step.$3,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
