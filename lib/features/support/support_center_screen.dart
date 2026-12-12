import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/support_and_returns.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';

class SupportCenterScreen extends ConsumerStatefulWidget {
  const SupportCenterScreen({
    super.key,
    this.initialOrderId,
    this.initialOrderNumber,
  });

  final String? initialOrderId;
  final String? initialOrderNumber;

  @override
  ConsumerState<SupportCenterScreen> createState() =>
      _SupportCenterScreenState();
}

class _SupportCenterScreenState extends ConsumerState<SupportCenterScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.initialOrderId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openNewTicketDialog(
            orderId: widget.initialOrderId,
            orderNumber: widget.initialOrderNumber,
          );
        }
      });
    }
  }

  Future<void> _openNewTicketDialog({
    String? orderId,
    String? orderNumber,
  }) async {
    final subjectCtrl = TextEditingController(
      text: orderNumber != null ? 'Help with Order $orderNumber' : '',
    );
    final msgCtrl = TextEditingController();
    String category = orderId != null ? 'order_help' : 'general';
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<SupportTicketModel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Support Ticket'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: const [
                      DropdownMenuItem(
                        value: 'order_help',
                        child: Text('Order & Delivery Issue'),
                      ),
                      DropdownMenuItem(
                        value: 'payment_khqr',
                        child: Text('Payment / KHQR Verification'),
                      ),
                      DropdownMenuItem(
                        value: 'return_refund',
                        child: Text('Return / Refund Question'),
                      ),
                      DropdownMenuItem(
                        value: 'general',
                        child: Text('General Account Help'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => category = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: subjectCtrl,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    validator: (v) => AppValidators.requiredField(v, 'Subject'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: msgCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Describe how we can help',
                    ),
                    validator: (v) => AppValidators.requiredField(v, 'Message'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                try {
                  final ticket = await ref
                      .read(supportRepositoryProvider)
                      .createTicket(
                        subject: subjectCtrl.text,
                        initialMessage: msgCtrl.text,
                        category: category,
                        orderId: orderId,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, ticket);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Start Chat'),
            ),
          ],
        ),
      ),
    );

    if (created != null && mounted) {
      ref.invalidate(mySupportTicketsProvider);
      context.push('/support/ticket/${created.id}', extra: created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    final ticketsAsync = ref.watch(mySupportTicketsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/profile'),
        title: const Text(
          'Help & Support Chat',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/faqs'),
            icon: const Icon(Icons.help_outline, size: 18),
            label: const Text('FAQs'),
          ),
        ],
      ),
      floatingActionButton: uid == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openNewTicketDialog(),
              backgroundColor: AppTheme.accentColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.support_agent_rounded),
              label: const Text('New Ticket'),
            ),
      body: uid == null
          ? EmptyStateView(
              icon: Icons.support_agent_rounded,
              title: 'Sign In for Live Order Support',
              subtitle:
                  'Sign in to chat directly with our support team about orders, payments, or returns, or browse FAQs.',
              actionLabel: 'Browse FAQs',
              onAction: () => context.push('/faqs'),
            )
          : ticketsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(mySupportTicketsProvider),
              ),
              data: (tickets) {
                if (tickets.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No Support Conversations Yet',
                    subtitle:
                        'Have a question about delivery, KHQR verification, or a return? Start a live chat with our team.',
                    actionLabel: 'Open Support Ticket',
                    onAction: () => _openNewTicketDialog(),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(mySupportTicketsProvider),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                        itemCount: tickets.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final t = tickets[idx];
                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.all(14),
                              leading: CircleAvatar(
                                backgroundColor:
                                    AppTheme.accentColor.withValues(alpha: 0.12),
                                child: const Icon(
                                  Icons.support_agent_rounded,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                              title: Text(
                                t.subject,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    '${t.orderNumber != null ? 'Order ${t.orderNumber} • ' : ''}Updated ${AppFormatters.dateTime(t.lastMessageAt ?? t.createdAt)}',
                                  ),
                                ],
                              ),
                              trailing: StatusBadge(status: t.status),
                              onTap: () => context.push(
                                '/support/ticket/${t.id}',
                                extra: t,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class SupportTicketChatScreen extends ConsumerStatefulWidget {
  const SupportTicketChatScreen({
    super.key,
    required this.ticketId,
    this.initialTicket,
    this.asStaff = false,
  });

  final String ticketId;
  final SupportTicketModel? initialTicket;
  final bool asStaff;

  @override
  ConsumerState<SupportTicketChatScreen> createState() =>
      _SupportTicketChatScreenState();
}

class _SupportTicketChatScreenState
    extends ConsumerState<SupportTicketChatScreen> {
  final _msgCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(supportRepositoryProvider).sendMessage(
            ticketId: widget.ticketId,
            message: text,
            isStaff: widget.asStaff,
          );
      _msgCtrl.clear();
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgsAsync = ref.watch(supportTicketMessagesProvider(widget.ticketId));
    final uid = ref.watch(currentUserIdProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/support'),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.initialTicket?.subject ?? 'Support Chat',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            if (widget.initialTicket?.orderNumber != null)
              Text(
                'Order ${widget.initialTicket!.orderNumber}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: msgsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (messages) {
                if (messages.isEmpty) {
                  return const Center(child: Text('No messages yet.'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (_, idx) {
                    final m = messages[idx];
                    final isMine = m.senderId == uid;
                    return Align(
                      alignment:
                          isMine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: const BoxConstraints(maxWidth: 320),
                        decoration: BoxDecoration(
                          color: isMine
                              ? AppTheme.accentColor
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.isStaff ? 'AuraStore Support' : 'Customer',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: isMine
                                    ? Colors.white70
                                    : AppTheme.primarySeed,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              m.message,
                              style: TextStyle(
                                color: isMine
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppFormatters.dateTime(m.createdAt),
                              style: TextStyle(
                                fontSize: 10,
                                color: isMine
                                    ? Colors.white60
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a reply...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.accentColor,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
