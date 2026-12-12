import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/utils/formatters.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifsAsync = ref.watch(notificationsStreamProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(notificationRepositoryProvider).markAllAsRead(),
            child: const Text('Mark All Read'),
          ),
        ],
      ),
      body: notifsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.notifications_none,
              title: 'No Notifications',
              subtitle: 'Order updates and payment alerts will appear live here.',
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final n = items[index];
                  return Card(
                    color: n.isRead
                        ? null
                        : theme.colorScheme.primary.withValues(alpha: 0.05),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: n.isRead
                            ? theme.colorScheme.surfaceContainerLow
                            : theme.colorScheme.primary,
                        child: Icon(
                          n.type == 'payment'
                              ? Icons.payments_outlined
                              : n.type == 'order'
                                  ? Icons.local_shipping_outlined
                                  : Icons.notifications_outlined,
                          color: n.isRead
                              ? theme.colorScheme.onSurfaceVariant
                              : Colors.white,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        n.title,
                        style: TextStyle(
                          fontWeight:
                              n.isRead ? FontWeight.w500 : FontWeight.w800,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(n.body),
                          const SizedBox(height: 4),
                          Text(
                            AppFormatters.dateTime(n.createdAt),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      onTap: () async {
                        if (!n.isRead) {
                          await ref
                              .read(notificationRepositoryProvider)
                              .markAsRead(n.id);
                        }
                        if (n.relatedOrderId != null && context.mounted) {
                          context.push('/orders/${n.relatedOrderId}');
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
