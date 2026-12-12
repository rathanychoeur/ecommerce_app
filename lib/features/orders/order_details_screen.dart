import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/export_helper.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../models/order.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';

class OrderDetailsScreen extends ConsumerWidget {
  const OrderDetailsScreen({super.key, required this.orderId});

  final String orderId;

  Future<void> _reorderItems(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    int added = 0;
    for (final item in order.items) {
      if (item.productId == null) continue;
      try {
        await ref.read(cartProvider.notifier).addToCart(
              item.productId!,
              quantity: item.quantity,
              selectedSize: item.selectedSize,
              selectedColor: item.selectedColor,
            );
        added++;
      } catch (_) {
        // Continue adding other available items
      }
    }
    if (!context.mounted) return;
    if (added > 0) {
      AppSnackbars.showSuccess(
        context,
        'Added $added item(s) to cart. Ready for checkout!',
      );
      context.go('/cart');
    } else {
      AppSnackbars.showError(
        context,
        'No items from this order are currently available in stock.',
      );
    }
  }

  Future<void> _openReturnDialog(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) return;

    const reasons = [
      'Damaged or Defective Item',
      'Wrong Item / Size / Color Sent',
      'Missing Parts or Accessories',
      'Product Not as Described',
      'Changed Mind',
    ];
    String selectedReason = reasons.first;
    String refundDest = 'wallet';
    final detailsCtrl = TextEditingController();
    final photoUrls = <String>[];
    bool uploading = false;
    bool submitting = false;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Return / Refund • ${order.orderNumber}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedReason,
                    decoration: const InputDecoration(labelText: 'Return Reason'),
                    items: reasons
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedReason = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: refundDest,
                    decoration:
                        const InputDecoration(labelText: 'Refund Method'),
                    items: const [
                      DropdownMenuItem(
                        value: 'wallet',
                        child: Text('Aura Wallet (Instant upon approval)'),
                      ),
                      DropdownMenuItem(
                        value: 'original_method',
                        child: Text('Original Payment Method'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => refundDest = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: detailsCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Details / Description',
                      hintText: 'Explain the issue with the received item...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...photoUrls.asMap().entries.map(
                            (e) => Stack(
                              children: [
                                AppNetworkImage(
                                  imageUrl: e.value,
                                  width: 60,
                                  height: 60,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                Positioned(
                                  top: -6,
                                  right: -6,
                                  child: IconButton(
                                    iconSize: 16,
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.black87,
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(20, 20),
                                    ),
                                    onPressed: () => setDialogState(
                                      () => photoUrls.removeAt(e.key),
                                    ),
                                    icon: const Icon(Icons.close, size: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      if (photoUrls.length < 3)
                        OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picker = ImagePicker();
                                  final file = await picker.pickImage(
                                    source: ImageSource.gallery,
                                    maxWidth: 1024,
                                    imageQuality: 82,
                                  );
                                  if (file == null) return;
                                  setDialogState(() => uploading = true);
                                  try {
                                    final up = await ref
                                        .read(storageServiceProvider)
                                        .uploadCustomerPhoto(
                                          userId: uid,
                                          folder: 'returns/${order.id}',
                                          file: file,
                                        );
                                    setDialogState(() {
                                      photoUrls.add(up.publicUrl);
                                    });
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      AppSnackbars.showError(ctx, e);
                                    }
                                  } finally {
                                    if (ctx.mounted) {
                                      setDialogState(() => uploading = false);
                                    }
                                  }
                                },
                          icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                          label: Text(
                            uploading ? 'Uploading...' : 'Add Proof Photo',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting || uploading
                  ? null
                  : () async {
                      setDialogState(() => submitting = true);
                      try {
                        await ref
                            .read(supportRepositoryProvider)
                            .submitReturnRequest(
                              orderId: order.id,
                              reason: selectedReason,
                              details: detailsCtrl.text,
                              photoUrls: photoUrls,
                              refundDestination: refundDest,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => submitting = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(submitting ? 'Submitting...' : 'Submit Request'),
            ),
          ],
        ),
      ),
    );

    if (submitted == true) {
      ref.invalidate(orderReturnRequestProvider(order.id));
      if (context.mounted) {
        AppSnackbars.showSuccess(
          context,
          'Return request submitted! Our team will review it shortly.',
        );
      }
    }
  }

  Future<void> _cancelOrder(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order?'),
        content: const Text(
          'This will cancel your pending order and release reserved stock.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Order'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ref.read(orderRepositoryProvider).cancelMyOrder(orderId);
      ref.invalidate(orderDetailProvider(orderId));
      ref.invalidate(myOrdersProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Order cancelled.');
      }
    } catch (e) {
      if (context.mounted) AppSnackbars.showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderDetailProvider(orderId));
    final returnAsync = ref.watch(orderReturnRequestProvider(orderId));
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/orders'),
        title: const Text('Order Details'),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          IconButton(
            tooltip: 'Track Order',
            onPressed: () => context.push('/orders/$orderId/tracking'),
            icon: const Icon(Icons.local_shipping_outlined),
          ),
        ],
      ),
      body: orderAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
        data: (order) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  order.orderNumber,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              StatusBadge(status: order.status),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Placed: ${AppFormatters.dateTime(order.createdAt)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                    'Method: ${order.paymentMethod.toUpperCase()}'),
                              ),
                              StatusBadge(status: order.paymentStatus),
                              if (order.trackingNumber != null &&
                                  order.trackingNumber!.isNotEmpty)
                                Chip(
                                  label:
                                      Text('Tracking: ${order.trackingNumber}'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Delivery Snapshot',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${order.shippingAddress['recipient_name'] ?? ''} (${order.shippingAddress['phone'] ?? ''})',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(order.formattedShippingAddress),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Items (${order.items.length})',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...order.items.map(
                            (item) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: AppNetworkImage(
                                imageUrl: item.productImageUrl,
                                width: 52,
                                height: 52,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              title: Text(item.productName),
                              subtitle: Text(
                                item.variantLabel.isNotEmpty
                                    ? '${item.variantLabel}\n${AppFormatters.currency(item.unitPrice)} × ${item.quantity}'
                                    : '${AppFormatters.currency(item.unitPrice)} × ${item.quantity}',
                              ),
                              trailing: Text(
                                AppFormatters.displayMoney(
                                  item.lineTotal,
                                  currencyCode: currencyCode,
                                  khrRate: settings.usdToKhrRate,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const Divider(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Subtotal'),
                              Text(AppFormatters.displayMoney(
                                order.subtotal,
                                currencyCode: currencyCode,
                                khrRate: settings.usdToKhrRate,
                              )),
                            ],
                          ),
                          if (order.discountAmount > 0) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(order.coinsUsed > 0
                                    ? 'Discounts & ${order.coinsUsed} Coins'
                                    : 'Discount'),
                                Text(
                                  '-${AppFormatters.displayMoney(order.discountAmount, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                                  style: const TextStyle(
                                      color: AppTheme.successColor),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Shipping'),
                              Text(AppFormatters.displayMoney(
                                order.shippingFee,
                                currencyCode: currencyCode,
                                khrRate: settings.usdToKhrRate,
                              )),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Total',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                AppFormatters.displayMoney(
                                  order.totalAmount,
                                  currencyCode: currencyCode,
                                  khrRate: settings.usdToKhrRate,
                                ),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (returnAsync.asData?.value != null) ...[
                    Builder(
                      builder: (context) {
                        final ret = returnAsync.asData!.value!;
                        return Card(
                          color: Colors.amber.withValues(alpha: 0.08),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.assignment_return_outlined,
                                        size: 20, color: Colors.amber),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Return / Refund Request',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    StatusBadge(status: ret.status),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text('Reason: ${ret.reason}'),
                                if (ret.details.isNotEmpty)
                                  Text('Details: ${ret.details}'),
                                if (ret.adminNote != null &&
                                    ret.adminNote!.isNotEmpty)
                                  Text(
                                    'Admin Response: ${ret.adminNote}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            context.push('/orders/${order.id}/tracking'),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Live Order Tracking'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            await ExportHelper.shareOrPrintOrderInvoice(
                              order: order,
                              storeName: settings.storeName,
                              storeEmail: settings.storeEmail,
                              storeAddress: settings.storeAddress,
                            );
                          } catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, e);
                            }
                          }
                        },
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Invoice PDF'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _reorderItems(context, ref, order),
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Buy Again'),
                      ),
                      if (order.payments.isNotEmpty &&
                          order.paymentMethod != 'cod' &&
                          order.paymentStatus != 'paid')
                        OutlinedButton.icon(
                          onPressed: () => context.push(
                            '/payment/${order.payments.first.id}',
                          ),
                          icon: const Icon(Icons.qr_code),
                          label: const Text('Payment Verification'),
                        ),
                      if (order.canCustomerCancel)
                        OutlinedButton.icon(
                          onPressed: () => _cancelOrder(context, ref),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Cancel Order'),
                        ),
                      if (order.status == 'delivered' &&
                          returnAsync.asData?.value == null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.orange.shade800,
                          ),
                          onPressed: () =>
                              _openReturnDialog(context, ref, order),
                          icon: const Icon(Icons.assignment_return_outlined),
                          label: const Text('Request Return / Refund'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => context.push(
                          '/support',
                          extra: {
                            'orderId': order.id,
                            'orderNumber': order.orderNumber,
                          },
                        ),
                        icon: const Icon(Icons.support_agent_outlined),
                        label: const Text('Order Support'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
