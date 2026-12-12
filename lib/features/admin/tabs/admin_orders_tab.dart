import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/order.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminOrdersTab extends ConsumerWidget {
  const AdminOrdersTab({super.key});

  static const _statuses = [
    'pending',
    'confirmed',
    'processing',
    'shipped',
    'delivered',
    'cancelled',
    'refunded',
  ];

  Future<void> _refundToWallet(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    final reasonCtrl =
        TextEditingController(text: 'Order ${order.orderNumber} refunded to wallet');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Refund ${order.orderNumber} to Wallet?'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Credits ${AppFormatters.currency(order.totalAmount)} back into customer\'s Aura Wallet atomically and restores stock.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Refund Reason'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentColor),
            onPressed: () async {
              try {
                await ref.read(adminRepositoryProvider).refundOrderToWallet(
                      orderId: order.id,
                      reason: reasonCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Refund to Wallet'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      ref.invalidate(adminOrdersProvider);
      ref.invalidate(paginatedAdminOrdersProvider);
      ref.invalidate(adminPaymentsProvider);
      ref.invalidate(adminStatsProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(
          context,
          'Order ${order.orderNumber} refunded to customer Aura Wallet.',
        );
      }
    }
  }

  Future<void> _updateOrderDialog(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    String selectedStatus = order.status;
    final trackingCtrl =
        TextEditingController(text: order.trackingNumber ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Manage ${order.orderNumber}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedStatus,
                decoration: const InputDecoration(labelText: 'Order Status'),
                items: _statuses
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.toUpperCase()),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedStatus = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: trackingCtrl,
                decoration:
                    const InputDecoration(labelText: 'Tracking Number'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(adminRepositoryProvider).updateOrderStatus(
                        orderId: order.id,
                        status: selectedStatus,
                        trackingNumber: trackingCtrl.text,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Update Order'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminOrdersProvider);
      ref.invalidate(paginatedAdminOrdersProvider);
      ref.invalidate(adminStatsProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Order updated and customer notified.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(paginatedAdminOrdersProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Order Management',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              IconButton(
                onPressed: () {
                  ref.invalidate(paginatedAdminOrdersProvider);
                  ref.invalidate(adminOrdersProvider);
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ordersAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (pageState) {
                final orders = pageState.items;
                if (orders.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No Orders Yet',
                    subtitle: 'Customer orders will appear here in real time.',
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Card(
                        child: SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Order #')),
                                DataColumn(label: Text('Customer')),
                                DataColumn(label: Text('Items')),
                                DataColumn(label: Text('Total')),
                                DataColumn(label: Text('Order Status')),
                                DataColumn(label: Text('Payment')),
                                DataColumn(label: Text('Tracking')),
                                DataColumn(label: Text('Actions')),
                              ],
                              rows: orders.map((o) {
                          return DataRow(
                            cells: [
                              DataCell(Text(o.orderNumber,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700))),
                              DataCell(Text(
                                  o.customerName ?? o.customerEmail ?? o.userId)),
                              DataCell(Text('${o.items.length}')),
                              DataCell(
                                  Text(AppFormatters.currency(o.totalAmount))),
                              DataCell(StatusBadge(status: o.status)),
                              DataCell(StatusBadge(status: o.paymentStatus)),
                              DataCell(Text(o.trackingNumber ?? '-')),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (o.status == 'pending') ...[
                                      IconButton(
                                        tooltip: 'Confirm Order',
                                        icon: const Icon(
                                          Icons.check_circle_outline,
                                          color: AppTheme.successColor,
                                        ),
                                        onPressed: () async {
                                          await ref
                                              .read(adminRepositoryProvider)
                                              .updateOrderStatus(
                                                orderId: o.id,
                                                status: 'confirmed',
                                              );
                                          ref.invalidate(adminOrdersProvider);
                                          ref.invalidate(
                                              paginatedAdminOrdersProvider);
                                          ref.invalidate(adminStatsProvider);
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Reject / Cancel Order',
                                        icon: const Icon(
                                          Icons.cancel_outlined,
                                          color: AppTheme.dangerColor,
                                        ),
                                        onPressed: () async {
                                          await ref
                                              .read(adminRepositoryProvider)
                                              .updateOrderStatus(
                                                orderId: o.id,
                                                status: 'cancelled',
                                              );
                                          ref.invalidate(adminOrdersProvider);
                                          ref.invalidate(
                                              paginatedAdminOrdersProvider);
                                          ref.invalidate(adminStatsProvider);
                                        },
                                      ),
                                    ],
                                    if (o.paymentStatus == 'paid' &&
                                        o.status != 'refunded')
                                      IconButton(
                                        tooltip: 'Refund to Customer Wallet',
                                        icon: const Icon(
                                          Icons.account_balance_wallet_outlined,
                                          color: AppTheme.accentColor,
                                        ),
                                        onPressed: () =>
                                            _refundToWallet(context, ref, o),
                                      ),
                                    FilledButton.tonal(
                                      onPressed: () =>
                                          _updateOrderDialog(context, ref, o),
                                      child: const Text('Manage'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Showing ${orders.length} order(s)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (pageState.isLoadingMore)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (pageState.hasMore)
                            OutlinedButton.icon(
                              onPressed: () => ref
                                  .read(paginatedAdminOrdersProvider.notifier)
                                  .loadMore(),
                              icon: const Icon(Icons.expand_more),
                              label: const Text('Load More Orders'),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
