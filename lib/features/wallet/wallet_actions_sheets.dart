import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/coin_models.dart';
import '../../models/profile.dart';
import '../../models/wallet_models.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/status_badge.dart';
import '../../shared/widgets/wallet_pin_verify_sheet.dart';

// -----------------------------------------------------------------------------
// 1. MY WALLET RECEIVE QR SHEET (Top-right QR Icon & Request)
// -----------------------------------------------------------------------------
Future<void> showWalletReceiveQrSheet(
  BuildContext context, {
  required Profile? profile,
}) async {
  if (profile == null) return;
  final qrValue = 'aurawallet:${profile.id}';
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'My Aura Wallet QR',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Share this QR or your email/phone so friends can Transfer or Request money cleanly.',
            textAlign: TextAlign.center,
            style: Theme.of(ctx).textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: QrImageView(
              data: qrValue,
              size: 200,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            profile.fullName.isEmpty ? 'AuraStore Member' : profile.fullName,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 4),
          SelectableText(
            profile.email,
            style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: profile.email));
                    if (ctx.mounted) {
                      AppSnackbars.showSuccess(ctx, 'Email copied for transfer!');
                    }
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copy Email'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: qrValue));
                    if (ctx.mounted) {
                      AppSnackbars.showSuccess(ctx, 'Wallet QR ID copied!');
                    }
                  },
                  icon: const Icon(Icons.qr_code, size: 16),
                  label: const Text('Copy Wallet ID'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// 2. P2P WALLET TRANSFER DIALOG
// -----------------------------------------------------------------------------
Future<void> showWalletTransferDialog(
  BuildContext context,
  WidgetRef ref, {
  required WalletModel wallet,
  required StoreSettingsModel settings,
  required String currencyCode,
  required VoidCallback onCompleted,
}) async {
  if (!wallet.hasPin) {
    AppSnackbars.showError(
      context,
      'Please set your 6-digit Wallet PIN before transferring funds.',
    );
    return;
  }

  final recipientCtrl = TextEditingController();
  final amountCtrl = TextEditingController(text: '5.00');
  final noteCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final idemKey = const Uuid().v4();

  final proceed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.send_rounded, color: Color(0xFFD81B60)),
          SizedBox(width: 8),
          Text('Transfer Funds'),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Available: ${AppFormatters.displayMoney(wallet.balance, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: recipientCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Recipient Email, Phone, or Wallet ID',
                    hintText: 'friend@example.com or aurawallet:...',
                    prefixIcon: Icon(Icons.person_search_outlined),
                  ),
                  validator: (v) =>
                      AppValidators.requiredField(v, 'Recipient account'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount (USD, min \$0.10)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  validator: (v) {
                    final parsed = double.tryParse((v ?? '').trim()) ?? 0;
                    if (parsed < 0.10) return 'Minimum transfer is \$0.10';
                    if (parsed > wallet.balance) {
                      return 'Exceeds available balance';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    prefixIcon: Icon(Icons.note_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD81B60)),
          onPressed: () {
            if (!formKey.currentState!.validate()) return;
            Navigator.pop(ctx, true);
          },
          child: const Text('Continue with PIN'),
        ),
      ],
    ),
  );

  if (proceed != true || !context.mounted) return;
  final amt = double.parse(amountCtrl.text.trim());

  final pin = await showWalletPinVerifyPopup(
    context,
    amountLabel: AppFormatters.displayMoney(
      amt,
      currencyCode: currencyCode,
      khrRate: settings.usdToKhrRate,
    ),
    balanceLabel: AppFormatters.displayMoney(
      wallet.balance,
      currencyCode: currencyCode,
      khrRate: settings.usdToKhrRate,
    ),
  );
  if (pin == null || !context.mounted) return;

  try {
    final res = await ref.read(walletRepositoryProvider).transferFunds(
          recipientIdentifier: recipientCtrl.text,
          amountUsd: amt,
          pin: pin,
          note: noteCtrl.text,
          idempotencyKey: idemKey,
        );
    onCompleted();
    if (context.mounted) {
      AppSnackbars.showSuccess(
        context,
        'Sent ${AppFormatters.currency(amt)} to ${res['recipient_name'] ?? 'recipient'}!',
      );
    }
  } catch (e) {
    if (context.mounted) AppSnackbars.showError(context, e);
  }
}

// -----------------------------------------------------------------------------
// 3. PAY SHEET (Pay Pending Orders Directly via Wallet + Checkout Shortcut)
// -----------------------------------------------------------------------------
Future<void> showWalletPayOrderSheet(
  BuildContext context,
  WidgetRef ref, {
  required WalletModel wallet,
  required StoreSettingsModel settings,
  required String currencyCode,
  required VoidCallback onCompleted,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final ordersAsync = ref.watch(myOrdersProvider);
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFE0F7FA),
                    child: Icon(Icons.receipt_long_outlined,
                        color: Color(0xFF0097A7)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pay with Aura Wallet',
                          style:
                              Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                        Text(
                          'Balance: ${AppFormatters.displayMoney(wallet.balance, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ordersAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Text(e.toString()),
                data: (orders) {
                  final unpaid = orders
                      .where((o) =>
                          o.status != 'cancelled' &&
                          o.status != 'refunded' &&
                          o.paymentStatus != 'paid')
                      .toList();
                  if (unpaid.isEmpty) {
                    return Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            'You have no unpaid orders waiting for payment.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  context.go('/cart');
                                },
                                child: const Text('Go to Cart'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  context.push('/products');
                                },
                                child: const Text('Shop Products'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: unpaid.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final o = unpaid[idx];
                        final canAfford = wallet.balance >= o.totalAmount;
                        return Card(
                          child: ListTile(
                            title: Text(
                              o.orderNumber,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              '${AppFormatters.displayMoney(o.totalAmount, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} • ${o.items.length} item(s)',
                            ),
                            trailing: FilledButton(
                              onPressed: !canAfford || !wallet.hasPin
                                  ? null
                                  : () async {
                                      final pin = await showWalletPinVerifyPopup(
                                        ctx,
                                        amountLabel: AppFormatters.displayMoney(
                                          o.totalAmount,
                                          currencyCode: currencyCode,
                                          khrRate: settings.usdToKhrRate,
                                        ),
                                        balanceLabel: AppFormatters.displayMoney(
                                          wallet.balance,
                                          currencyCode: currencyCode,
                                          khrRate: settings.usdToKhrRate,
                                        ),
                                      );
                                      if (pin == null || !ctx.mounted) return;
                                      try {
                                        await ref
                                            .read(walletRepositoryProvider)
                                            .payOrderWithWallet(
                                              orderId: o.id,
                                              pin: pin,
                                            );
                                        onCompleted();
                                        ref.invalidate(myOrdersProvider);
                                        if (ctx.mounted) {
                                          Navigator.pop(ctx);
                                          AppSnackbars.showSuccess(
                                            context,
                                            'Order ${o.orderNumber} paid via Aura Wallet!',
                                          );
                                        }
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          AppSnackbars.showError(ctx, e);
                                        }
                                      }
                                    },
                              child: Text(
                                !wallet.hasPin
                                    ? 'Need PIN'
                                    : canAfford
                                        ? 'Pay Now'
                                        : 'Low Bal',
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// 4. REQUEST MONEY DIALOG (Send Request or Show Receive QR)
// -----------------------------------------------------------------------------
Future<void> showWalletRequestDialog(
  BuildContext context,
  WidgetRef ref, {
  required Profile? profile,
  required VoidCallback onCompleted,
}) async {
  final payerCtrl = TextEditingController();
  final amountCtrl = TextEditingController(text: '5.00');
  final noteCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();
  bool submitting = false;

  final sent = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.request_quote_outlined, color: Color(0xFF2E7D32)),
            SizedBox(width: 8),
            Text('Request Money'),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: payerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Request From (Email, Phone, or Wallet ID)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) =>
                        AppValidators.requiredField(v, 'Payer account'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (USD, min \$0.10)',
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim()) ?? 0;
                      if (parsed < 0.10) return 'Minimum amount is \$0.10';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Reason / Note (optional)',
                      prefixIcon: Icon(Icons.note_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx, false);
                      showWalletReceiveQrSheet(context, profile: profile);
                    },
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Or Show My Receive QR Code'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: submitting ? null : () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32)),
            onPressed: submitting
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setDialogState(() => submitting = true);
                    try {
                      await ref
                          .read(walletRepositoryProvider)
                          .createMoneyRequest(
                            payerIdentifier: payerCtrl.text,
                            amountUsd: double.parse(amountCtrl.text.trim()),
                            note: noteCtrl.text,
                          );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setDialogState(() => submitting = false);
                      if (ctx.mounted) AppSnackbars.showError(ctx, e);
                    }
                  },
            child: Text(submitting ? 'Sending...' : 'Send Request'),
          ),
        ],
      ),
    ),
  );

  if (sent == true) {
    onCompleted();
    if (context.mounted) {
      AppSnackbars.showSuccess(
        context,
        'Payment request sent! The payer can pay or decline from their Wallet.',
      );
    }
  }
}

// -----------------------------------------------------------------------------
// 5. E-VOUCHERS SHEET (Store Vouchers + Buy Gift E-Vouchers with Wallet)
// -----------------------------------------------------------------------------
Future<void> showWalletEVouchersSheet(
  BuildContext context,
  WidgetRef ref, {
  required WalletModel wallet,
  required StoreSettingsModel settings,
  required String currencyCode,
  required VoidCallback onCompleted,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final vouchersAsync = ref.watch(myWalletVouchersProvider);
        final couponsAsync = ref.watch(activeCouponsProvider);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF0284C7).withValues(alpha: 0.14),
                    child: const Icon(Icons.confirmation_number_outlined,
                        color: Color(0xFF0284C7)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'E-Vouchers & Gift Codes',
                          style:
                              Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                        const Text(
                          'Buy shareable gift vouchers or copy promo coupons for checkout.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: !wallet.hasPin
                        ? () {
                            AppSnackbars.showError(
                              ctx,
                              'Create a Wallet PIN first to buy gift e-vouchers.',
                            );
                          }
                        : () async {
                            final amountCtrl =
                                TextEditingController(text: '10.00');
                            final amt = await showDialog<double>(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Buy Gift E-Voucher'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      children: [5, 10, 25, 50]
                                          .map(
                                            (v) => ActionChip(
                                              label: Text('\$$v'),
                                              onPressed: () => amountCtrl.text =
                                                  v.toStringAsFixed(2),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: amountCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'Voucher Amount (USD)',
                                      ),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () {
                                      final parsed = double.tryParse(
                                              amountCtrl.text.trim()) ??
                                          0;
                                      if (parsed < 1.0) {
                                        AppSnackbars.showError(
                                          dCtx,
                                          'Minimum voucher amount is \$1.00',
                                        );
                                        return;
                                      }
                                      Navigator.pop(dCtx, parsed);
                                    },
                                    child: const Text('Pay with PIN'),
                                  ),
                                ],
                              ),
                            );
                            if (amt == null || !ctx.mounted) return;
                            final pin = await showWalletPinVerifyPopup(
                              ctx,
                              amountLabel: AppFormatters.displayMoney(
                                amt,
                                currencyCode: currencyCode,
                                khrRate: settings.usdToKhrRate,
                              ),
                              balanceLabel: AppFormatters.displayMoney(
                                wallet.balance,
                                currencyCode: currencyCode,
                                khrRate: settings.usdToKhrRate,
                              ),
                            );
                            if (pin == null || !ctx.mounted) return;
                            try {
                              final voucher = await ref
                                  .read(walletRepositoryProvider)
                                  .purchaseEVoucher(
                                    amountUsd: amt,
                                    pin: pin,
                                    idempotencyKey: const Uuid().v4(),
                                  );
                              ref.invalidate(myWalletVouchersProvider);
                              onCompleted();
                              if (ctx.mounted) {
                                AppSnackbars.showSuccess(
                                  ctx,
                                  'E-Voucher ${voucher.code} created! Tap to copy code.',
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) AppSnackbars.showError(ctx, e);
                            }
                          },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Buy'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'My Purchased E-Vouchers',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              vouchersAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(e.toString()),
                data: (vouchers) {
                  if (vouchers.isEmpty) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'No gift e-vouchers purchased yet. Tap Buy above to create a redeemable checkout code from your wallet.',
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: vouchers
                        .map(
                          (v) => Card(
                            child: ListTile(
                              title: Text(
                                '${v.code} • ${AppFormatters.displayMoney(v.amountUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                'Expires: ${AppFormatters.date(v.expiresAt)}',
                              ),
                              trailing: IconButton(
                                tooltip: 'Copy Code',
                                icon: const Icon(Icons.copy),
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: v.code));
                                  if (ctx.mounted) {
                                    AppSnackbars.showSuccess(
                                      ctx,
                                      'Copied ${v.code} for checkout!',
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 16),
              const Text(
                'Active Store Promo Vouchers',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              couponsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(e.toString()),
                data: (coupons) {
                  final valid = coupons.where((c) => c.isCurrentlyValid).toList();
                  if (valid.isEmpty) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('No store promo vouchers available right now.'),
                      ),
                    );
                  }
                  return Column(
                    children: valid
                        .map(
                          (c) => Card(
                            child: ListTile(
                              title: Text(
                                '${c.code} • ${c.discountType == 'percent' ? '${c.discountValue.toStringAsFixed(0)}% OFF' : '${AppFormatters.currency(c.discountValue)} OFF'}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '${c.description.isEmpty ? 'Min spend ${AppFormatters.currency(c.minOrderAmount)}' : c.description}'
                                '${c.expiresAt != null ? ' • Exp ${AppFormatters.date(c.expiresAt)}' : ''}',
                              ),
                              trailing: OutlinedButton(
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: c.code));
                                  if (ctx.mounted) {
                                    AppSnackbars.showSuccess(
                                      ctx,
                                      'Coupon ${c.code} copied!',
                                    );
                                  }
                                },
                                child: const Text('Copy'),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// 6. TRACK USAGE SHEET (Inflow / Outflow & Spend Breakdown Chart)
// -----------------------------------------------------------------------------
Future<void> showWalletTrackUsageSheet(
  BuildContext context, {
  required List<WalletTransactionModel> transactions,
  required StoreSettingsModel settings,
  required String currencyCode,
}) async {
  final summary = WalletUsageSummary.compute(transactions);
  String money(double usd) => AppFormatters.displayMoney(
        usd,
        currencyCode: currencyCode,
        khrRate: settings.usdToKhrRate,
      );

  final allCategories = [
    (
      'Top Ups / Deposits',
      summary.depositsUsd,
      const Color(0xFF14B8A6),
      Icons.account_balance_wallet_rounded,
      true,
    ),
    (
      'Order Payments',
      summary.orderSpendUsd,
      AppTheme.accentColor,
      Icons.shopping_bag_rounded,
      false,
    ),
    (
      'Transfers Sent',
      summary.transfersOutUsd,
      const Color(0xFFEC4899),
      Icons.north_east_rounded,
      false,
    ),
    (
      'Transfers Received',
      summary.transfersInUsd,
      const Color(0xFF10B981),
      Icons.south_west_rounded,
      true,
    ),
    (
      'E-Vouchers',
      summary.vouchersUsd,
      const Color(0xFF0EA5E9),
      Icons.confirmation_number_rounded,
      false,
    ),
    (
      'Refunds Credited',
      summary.refundsUsd,
      const Color(0xFF6366F1),
      Icons.replay_rounded,
      true,
    ),
    (
      'Withdrawals Held',
      summary.withdrawalsUsd,
      const Color(0xFF8B5CF6),
      Icons.payments_rounded,
      false,
    ),
  ];

  int filterIndex = 0; // 0: All, 1: Outflow, 2: Inflow
  int touchedIndex = -1;

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        final netUsd = summary.totalInflowUsd - summary.totalOutflowUsd;

        final filteredAll = allCategories.where((c) {
          if (filterIndex == 1) return !c.$5;
          if (filterIndex == 2) return c.$5;
          return true;
        }).toList();

        final activeSlices = filteredAll.where((c) => c.$2 > 0).toList();
        final chartTotal = activeSlices.fold<double>(0, (s, c) => s + c.$2);
        final modeLabel = switch (filterIndex) {
          1 => 'Outflow',
          2 => 'Inflow',
          _ => 'Total Volume',
        };

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              // Coral/Navy AuraStore header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: isDark
                      ? AppTheme.navyGradient
                      : AppTheme.commerceGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accentColor
                          .withValues(alpha: isDark ? 0.14 : 0.24),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.pie_chart_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Track Wallet Usage',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Net flow: ${netUsd >= 0 ? '+' : '-'}${money(netUsd.abs())} across ${transactions.length} records',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.successColor
                            .withValues(alpha: isDark ? 0.18 : 0.10),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.successColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.arrow_downward_rounded,
                                  size: 14, color: AppTheme.successColor),
                              const SizedBox(width: 4),
                              Text(
                                'Total Inflow',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            money(summary.totalInflowUsd),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                              color: AppTheme.successColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.accentColor
                            .withValues(alpha: isDark ? 0.18 : 0.10),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.accentColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.arrow_upward_rounded,
                                  size: 14, color: AppTheme.accentColor),
                              const SizedBox(width: 4),
                              Text(
                                'Total Outflow',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            money(summary.totalOutflowUsd),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                              color: AppTheme.accentColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Filter switcher
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    label: Text('All Activity'),
                    icon: Icon(Icons.donut_large_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Outflows'),
                    icon: Icon(Icons.north_east_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: 2,
                    label: Text('Inflows'),
                    icon: Icon(Icons.south_west_rounded, size: 16),
                  ),
                ],
                selected: {filterIndex},
                onSelectionChanged: (sel) => setSheetState(() {
                  filterIndex = sel.first;
                  touchedIndex = -1;
                }),
              ),
              const SizedBox(height: 14),
              // Multi-color Donut Chart with centered label
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B).withValues(alpha: 0.7)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: theme.dividerColor.withValues(alpha: 0.2),
                  ),
                ),
                child: activeSlices.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          children: [
                            Icon(
                              Icons.pie_chart_outline_rounded,
                              size: 40,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No ${modeLabel.toLowerCase()} recorded yet.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : SizedBox(
                        height: 215,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PieChart(
                              PieChartData(
                                sectionsSpace: 3,
                                centerSpaceRadius: 52,
                                pieTouchData: PieTouchData(
                                  touchCallback: (event, response) {
                                    if (!event.isInterestedForInteractions ||
                                        response == null ||
                                        response.touchedSection == null) {
                                      return;
                                    }
                                    setSheetState(() {
                                      touchedIndex = response
                                          .touchedSection!.touchedSectionIndex;
                                    });
                                  },
                                ),
                                sections: List.generate(
                                  activeSlices.length,
                                  (i) {
                                    final item = activeSlices[i];
                                    final isTouched = i == touchedIndex;
                                    final pct = chartTotal > 0
                                        ? (item.$2 / chartTotal * 100)
                                        : 0.0;
                                    return PieChartSectionData(
                                      value: item.$2,
                                      color: item.$3,
                                      radius: isTouched ? 52 : 44,
                                      showTitle: pct >= 10,
                                      title: '${pct.toStringAsFixed(0)}%',
                                      titleStyle: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  touchedIndex >= 0 &&
                                          touchedIndex < activeSlices.length
                                      ? activeSlices[touchedIndex].$1
                                      : modeLabel,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  money(
                                    touchedIndex >= 0 &&
                                            touchedIndex < activeSlices.length
                                        ? activeSlices[touchedIndex].$2
                                        : chartTotal,
                                  ),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '${activeSlices.length} active',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppTheme.accentColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Breakdown',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${activeSlices.length} of ${filteredAll.length} active',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...filteredAll.map((item) {
                final share = chartTotal > 0 ? (item.$2 / chartTotal) : 0.0;
                return _UsageBreakdownTile(
                  label: item.$1,
                  amount: money(item.$2),
                  color: item.$3,
                  icon: item.$4,
                  isInflow: item.$5,
                  share: share.clamp(0.0, 1.0),
                  isActive: item.$2 > 0,
                );
              }),
            ],
          ),
        );
      },
    ),
  );
}

class _UsageBreakdownTile extends StatelessWidget {
  const _UsageBreakdownTile({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
    required this.isInflow,
    required this.share,
    required this.isActive,
  });

  final String label;
  final String amount;
  final Color color;
  final IconData icon;
  final bool isInflow;
  final double share;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pctLabel = '${(share * 100).toStringAsFixed(0)}%';
    return Opacity(
      opacity: isActive ? 1.0 : 0.52,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1E293B).withValues(alpha: 0.72)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive
                ? color.withValues(alpha: 0.35)
                : theme.dividerColor.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: (isInflow
                                      ? AppTheme.successColor
                                      : AppTheme.accentColor)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isInflow ? 'Inflow' : 'Outflow',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isInflow
                                    ? AppTheme.successColor
                                    : AppTheme.accentColor,
                              ),
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 6),
                            Text(
                              '$pctLabel share',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Text(
                  amount,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: isActive ? color : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (isActive) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: share,
                  minHeight: 5,
                  color: color,
                  backgroundColor: color.withValues(alpha: isDark ? 0.18 : 0.12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 7. MY CARDS SHEET (Manage Linked Cards Safely - Masked Last 4 Metadata Only)
// -----------------------------------------------------------------------------
Future<void> showWalletMyCardsSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final cardsAsync = ref.watch(myWalletCardsProvider);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor:
                        Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.14),
                    child: Icon(
                      Icons.credit_card_outlined,
                      color: Theme.of(ctx).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'My Cards',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openAddCardDialog(ctx, ref),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add Card'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              cardsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(e.toString()),
                data: (cards) {
                  if (cards.isEmpty) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          'No cards linked yet. Add a card for faster reference (only masked last-4 digits and expiry are saved).',
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: cards
                        .map(
                          (card) => Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: card.isDefault
                                    ? AppTheme.accentColor.withValues(alpha: 0.14)
                                    : null,
                                child: Icon(
                                  Icons.credit_card,
                                  color: card.isDefault
                                      ? AppTheme.accentColor
                                      : null,
                                ),
                              ),
                              title: Text(
                                '${card.cardBrand} •••• ${card.last4}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '${card.holderName} • Exp ${card.formattedExpiry}'
                                '${card.bankName != null ? ' • ${card.bankName}' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (card.isDefault)
                                    const StatusBadge(status: 'default')
                                  else
                                    TextButton(
                                      onPressed: () async {
                                        await ref
                                            .read(walletRepositoryProvider)
                                            .setDefaultCard(card.id);
                                        ref.invalidate(myWalletCardsProvider);
                                      },
                                      child: const Text('Set Default'),
                                    ),
                                  IconButton(
                                    tooltip: 'Remove Card',
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.redAccent),
                                    onPressed: () async {
                                      await ref
                                          .read(walletRepositoryProvider)
                                          .deleteCard(card.id);
                                      ref.invalidate(myWalletCardsProvider);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> _openAddCardDialog(BuildContext context, WidgetRef ref) async {
  final last4Ctrl = TextEditingController();
  final holderCtrl = TextEditingController();
  final bankCtrl = TextEditingController();
  final monthCtrl = TextEditingController(text: '12');
  final yearCtrl = TextEditingController(text: '2028');
  String brand = 'Visa';
  bool isDefault = true;
  final formKey = GlobalKey<FormState>();

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Link Payment Card'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: brand,
                    decoration: const InputDecoration(labelText: 'Card Brand'),
                    items: const [
                      'Visa',
                      'Mastercard',
                      'Bakong Card',
                      'UnionPay',
                      'JCB',
                    ]
                        .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => brand = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: last4Ctrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      labelText: 'Last 4 Digits',
                      hintText: '4242',
                    ),
                    validator: (v) =>
                        (v == null || !RegExp(r'^\d{4}$').hasMatch(v.trim()))
                            ? 'Enter exactly 4 digits'
                            : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: holderCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Cardholder Name'),
                    validator: (v) =>
                        AppValidators.requiredField(v, 'Cardholder name'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: monthCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'MM'),
                          validator: (v) {
                            final m = int.tryParse((v ?? '').trim()) ?? 0;
                            return (m < 1 || m > 12) ? '1-12' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: yearCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'YYYY'),
                          validator: (v) {
                            final y = int.tryParse((v ?? '').trim()) ?? 0;
                            return y < 2024 ? '2024+' : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: bankCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Bank Name (optional)'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Set as default card'),
                    value: isDefault,
                    onChanged: (v) => setDialogState(() => isDefault = v),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(walletRepositoryProvider).addCard(
                      cardBrand: brand,
                      last4: last4Ctrl.text.trim(),
                      holderName: holderCtrl.text,
                      expiryMonth: int.parse(monthCtrl.text.trim()),
                      expiryYear: int.parse(yearCtrl.text.trim()),
                      bankName: bankCtrl.text,
                      isDefault: isDefault,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Save Card'),
          ),
        ],
      ),
    ),
  );

  if (saved == true) {
    ref.invalidate(myWalletCardsProvider);
    if (context.mounted) AppSnackbars.showSuccess(context, 'Card linked!');
  }
}
