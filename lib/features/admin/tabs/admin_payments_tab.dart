import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/payment.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminPaymentsTab extends ConsumerStatefulWidget {
  const AdminPaymentsTab({super.key});

  @override
  ConsumerState<AdminPaymentsTab> createState() => _AdminPaymentsTabState();
}

class _AdminPaymentsTabState extends ConsumerState<AdminPaymentsTab>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _verifyDialog(
    BuildContext parentCtx,
    PaymentModel payment,
  ) async {
    String status = payment.status;
    final refCtrl =
        TextEditingController(text: payment.transactionReference ?? '');
    final reasonCtrl =
        TextEditingController(text: payment.failureReason ?? '');

    final saved = await showDialog<bool>(
      context: parentCtx,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Payment ${payment.orderNumber ?? payment.id}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Payment Status'),
                items: const [
                  'pending',
                  'awaiting_verification',
                  'paid',
                  'failed',
                  'expired',
                  'refunded',
                  'cancelled',
                ]
                    .map((s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.toUpperCase()),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => status = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: refCtrl,
                decoration:
                    const InputDecoration(labelText: 'Transaction Reference'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                    labelText: 'Failure / Audit Note (optional)'),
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
                  await ref.read(adminRepositoryProvider).verifyPayment(
                        paymentId: payment.id,
                        status: status,
                        transactionReference: refCtrl.text,
                        failureReason: reasonCtrl.text,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Verification'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminPaymentsProvider);
      ref.invalidate(adminOrdersProvider);
      ref.invalidate(adminStatsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(context, 'Payment status updated.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final paymentsAsync = ref.watch(adminPaymentsProvider);
    final depositsAsync = ref.watch(adminWalletDepositsProvider);
    final withdrawalsAsync = ref.watch(adminWalletWithdrawalsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Payments, Wallet Deposits & Withdrawals',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              IconButton(
                onPressed: () {
                  ref.invalidate(adminPaymentsProvider);
                  ref.invalidate(adminWalletDepositsProvider);
                  ref.invalidate(adminWalletWithdrawalsProvider);
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabs: const [
              Tab(text: 'Order Payments & KHQR'),
              Tab(text: 'Wallet Deposits'),
              Tab(text: 'Wallet Withdrawals'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                // 1. Order Payments
                paymentsAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (payments) {
                    if (payments.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.payments_outlined,
                        title: 'No Payments Recorded',
                        subtitle: 'Checkout payment records appear here.',
                      );
                    }
                    return Card(
                      child: SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columns: const [
                              DataColumn(label: Text('Order #')),
                              DataColumn(label: Text('Method')),
                              DataColumn(label: Text('Amount')),
                              DataColumn(label: Text('Status')),
                              DataColumn(label: Text('Reference / MD5')),
                              DataColumn(label: Text('Bakong Tx / Sender')),
                              DataColumn(label: Text('Created')),
                              DataColumn(label: Text('Action')),
                            ],
                            rows: payments.map((p) {
                              return DataRow(
                                cells: [
                                  DataCell(Text(p.orderNumber ?? p.orderId)),
                                  DataCell(Text(p.method.toUpperCase())),
                                  DataCell(Text('${p.amount} ${p.currency}')),
                                  DataCell(StatusBadge(status: p.status)),
                                  DataCell(Text(
                                      p.md5Hash ?? p.transactionReference ?? '-')),
                                  DataCell(
                                    Text(
                                      p.bakongTransactionHash != null
                                          ? '${p.bakongTransactionHash!.substring(0, 10)}... (${p.fromAccountId ?? ''})'
                                          : (p.receiverAccount ?? '-'),
                                    ),
                                  ),
                                  DataCell(
                                      Text(AppFormatters.dateTime(p.createdAt))),
                                  DataCell(
                                    FilledButton.tonal(
                                      onPressed: () =>
                                          _verifyDialog(context, p),
                                      child: const Text('Verify'),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    );
                  },
                ),

                // 2. Wallet Deposits Approval
                depositsAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (deps) {
                    if (deps.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'No Wallet Deposits',
                        subtitle: 'Customer wallet top-up requests appear here.',
                      );
                    }
                    return Card(
                      child: ListView.separated(
                        itemCount: deps.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final d = deps[i];
                          final canReview = d.status == 'pending_approval';
                          return ListTile(
                            title: Text(
                              '${AppFormatters.currency(d.amountUsd)} (${d.method.toUpperCase()}) • ${d.payAmount} ${d.payCurrency}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              'Ref: ${d.referenceNote ?? d.md5Hash ?? d.id}\n${AppFormatters.dateTime(d.createdAt)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusBadge(status: d.status),
                                if (canReview) ...[
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Approve & Credit Wallet',
                                    icon: const Icon(Icons.check_circle,
                                        color: AppTheme.successColor),
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .reviewWalletDeposit(
                                            depositId: d.id,
                                            approve: true,
                                          );
                                      ref.invalidate(adminWalletDepositsProvider);
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Decline Deposit',
                                    icon: const Icon(Icons.cancel,
                                        color: AppTheme.dangerColor),
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .reviewWalletDeposit(
                                            depositId: d.id,
                                            approve: false,
                                          );
                                      ref.invalidate(adminWalletDepositsProvider);
                                    },
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),

                // 3. Wallet Withdrawals Authorization
                withdrawalsAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (wds) {
                    if (wds.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.outbox_outlined,
                        title: 'No Wallet Withdrawals',
                        subtitle:
                            'PIN-verified customer withdrawal requests appear here.',
                      );
                    }
                    return Card(
                      child: ListView.separated(
                        itemCount: wds.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final w = wds[i];
                          final pending = w.status == 'pending_approval';
                          return ListTile(
                            title: Text(
                              '${AppFormatters.currency(w.amountUsd)} → ${w.destinationType}: ${w.destinationAccount}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              'Recipient: ${w.destinationName} • ${AppFormatters.dateTime(w.createdAt)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusBadge(status: w.status),
                                if (pending) ...[
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Authorize & Mark Sent',
                                    icon: const Icon(Icons.check_circle,
                                        color: AppTheme.successColor),
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .reviewWalletWithdrawal(
                                            withdrawalId: w.id,
                                            approve: true,
                                            note: 'Authorized by admin',
                                          );
                                      ref.invalidate(
                                          adminWalletWithdrawalsProvider);
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Reject & Refund to Wallet',
                                    icon: const Icon(Icons.cancel,
                                        color: AppTheme.dangerColor),
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .reviewWalletWithdrawal(
                                            withdrawalId: w.id,
                                            approve: false,
                                            note: 'Rejected by admin',
                                          );
                                      ref.invalidate(
                                          adminWalletWithdrawalsProvider);
                                    },
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
