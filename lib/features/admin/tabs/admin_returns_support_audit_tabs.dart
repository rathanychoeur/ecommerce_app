import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/app_image.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../support/support_center_screen.dart';

class AdminReturnsSupportTab extends ConsumerWidget {
  const AdminReturnsSupportTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Returns, Refunds & Customer Support',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            const TabBar(
              isScrollable: true,
              tabs: [
                Tab(
                  icon: Icon(Icons.assignment_return_outlined, size: 18),
                  text: 'Return & Refund Requests',
                ),
                Tab(
                  icon: Icon(Icons.support_agent_outlined, size: 18),
                  text: 'Customer Support Tickets',
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Expanded(
              child: TabBarView(
                children: [
                  _AdminReturnRequestsView(),
                  _AdminSupportTicketsView(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminReturnRequestsView extends ConsumerWidget {
  const _AdminReturnRequestsView();

  Future<void> _resolveDialog(
    BuildContext context,
    WidgetRef ref, {
    required String requestId,
    required String orderNumber,
    required String action,
  }) async {
    final noteCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${action.toUpperCase()} Return • $orderNumber'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (action == 'refunded')
                const Text(
                  'This will also credit the customer\'s Aura Wallet atomically if paid and restore order stock.',
                ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Admin Note (sent to customer)',
                ),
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
            onPressed: () async {
              try {
                await ref.read(supportRepositoryProvider).adminResolveReturnRequest(
                      requestId: requestId,
                      action: action,
                      adminNote: noteCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: Text('Confirm ${action.toUpperCase()}'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      ref.invalidate(adminReturnRequestsProvider);
      ref.invalidate(adminOrdersProvider);
      ref.invalidate(paginatedAdminOrdersProvider);
      ref.invalidate(adminAuditLogsProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Return request updated to $action.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminReturnRequestsProvider);

    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(
        message: e.toString(),
        onRetry: () => ref.invalidate(adminReturnRequestsProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyStateView(
            icon: Icons.assignment_return_outlined,
            title: 'No Return Requests',
            subtitle: 'Customer return & dispute submissions appear here.',
          );
        }
        return Card(
          child: ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final r = list[idx];
              return Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Order ${r.orderNumber ?? r.orderId} • ${r.customerName ?? r.customerEmail ?? r.userId}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        StatusBadge(status: r.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Reason: ${r.reason} • Destination: ${r.refundDestination.toUpperCase()}'),
                    if (r.details.isNotEmpty)
                      Text('Customer Note: ${r.details}'),
                    if (r.photoUrls.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: r.photoUrls
                            .map(
                              (url) => AppNetworkImage(
                                imageUrl: url,
                                width: 64,
                                height: 64,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (r.status == 'pending')
                          OutlinedButton(
                            onPressed: () => _resolveDialog(
                              context,
                              ref,
                              requestId: r.id,
                              orderNumber: r.orderNumber ?? r.orderId,
                              action: 'approved',
                            ),
                            child: const Text('Approve Return'),
                          ),
                        if (r.status == 'pending' || r.status == 'approved')
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.successColor,
                            ),
                            onPressed: () => _resolveDialog(
                              context,
                              ref,
                              requestId: r.id,
                              orderNumber: r.orderNumber ?? r.orderId,
                              action: 'refunded',
                            ),
                            child: const Text('Refund to Wallet'),
                          ),
                        if (r.status == 'pending' || r.status == 'approved')
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                            ),
                            onPressed: () => _resolveDialog(
                              context,
                              ref,
                              requestId: r.id,
                              orderNumber: r.orderNumber ?? r.orderId,
                              action: 'rejected',
                            ),
                            child: const Text('Reject'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _AdminSupportTicketsView extends ConsumerWidget {
  const _AdminSupportTicketsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminSupportTicketsProvider);

    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(
        message: e.toString(),
        onRetry: () => ref.invalidate(adminSupportTicketsProvider),
      ),
      data: (tickets) {
        if (tickets.isEmpty) {
          return const EmptyStateView(
            icon: Icons.support_agent_outlined,
            title: 'No Support Tickets',
            subtitle: 'Customer support chats will appear here.',
          );
        }
        return Card(
          child: ListView.separated(
            itemCount: tickets.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final t = tickets[idx];
              return ListTile(
                title: Text(
                  t.subject,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${t.customerName ?? t.customerEmail ?? t.userId}'
                  '${t.orderNumber != null ? ' • Order ${t.orderNumber}' : ''}'
                  ' • ${AppFormatters.dateTime(t.lastMessageAt ?? t.createdAt)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBadge(status: t.status),
                    const SizedBox(width: 8),
                    PopupMenuButton<String>(
                      tooltip: 'Update Status',
                      onSelected: (status) async {
                        await ref.read(supportRepositoryProvider).updateTicketStatus(
                              ticketId: t.id,
                              status: status,
                            );
                        ref.invalidate(adminSupportTicketsProvider);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'open', child: Text('OPEN')),
                        PopupMenuItem(
                            value: 'in_progress', child: Text('IN PROGRESS')),
                        PopupMenuItem(value: 'resolved', child: Text('RESOLVED')),
                        PopupMenuItem(value: 'closed', child: Text('CLOSED')),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SupportTicketChatScreen(
                              ticketId: t.id,
                              initialTicket: t,
                              asStaff: true,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.chat_outlined, size: 16),
                      label: const Text('Reply'),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class AdminAuditLogsTab extends ConsumerWidget {
  const AdminAuditLogsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminAuditLogsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Admin & Staff Audit Log',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              IconButton(
                onPressed: () => ref.invalidate(adminAuditLogsProvider),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(adminAuditLogsProvider),
              ),
              data: (logs) {
                if (logs.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.history_edu_outlined,
                    title: 'No Audit Events Yet',
                    subtitle:
                        'Price edits, order updates, wallet refunds, role changes, and PIN resets are logged here automatically.',
                  );
                }
                return Card(
                  child: ListView.separated(
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final l = logs[idx];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppTheme.primarySeed.withValues(alpha: 0.1),
                          child: const Icon(Icons.security_rounded,
                              size: 18, color: AppTheme.primarySeed),
                        ),
                        title: Text(
                          '${l.action.toUpperCase()} • ${l.entityType} (${l.entityId ?? '-'})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'By: ${l.actorEmail} (${l.actorRole}) • ${AppFormatters.dateTime(l.createdAt)}'
                          '${l.details.isNotEmpty ? '\nDetails: ${l.details}' : ''}',
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
