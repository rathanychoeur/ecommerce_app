import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/profile.dart';
import '../../../models/wallet_models.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminCustomersTab extends ConsumerStatefulWidget {
  const AdminCustomersTab({super.key});

  @override
  ConsumerState<AdminCustomersTab> createState() => _AdminCustomersTabState();
}

class _AdminCustomersTabState extends ConsumerState<AdminCustomersTab> {
  String _search = '';

  Future<void> _openResetPinDialog(
    BuildContext context,
    Profile user,
    WalletModel? wallet,
  ) async {
    final pinCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool clearOnly = false;
    bool submitting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.pin_outlined, color: AppTheme.primarySeed),
              SizedBox(width: 8),
              Expanded(child: Text('Manage User Wallet PIN')),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${user.fullName.isEmpty ? 'Customer' : user.fullName} (${user.email})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Wallet Balance: ${AppFormatters.currency(wallet?.balance ?? 0)} • PIN Status: ${wallet?.hasPin == true ? 'Active' : 'Not Set'}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Set New PIN'),
                        icon: Icon(Icons.password, size: 16),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Clear PIN'),
                        icon: Icon(Icons.lock_open_rounded, size: 16),
                      ),
                    ],
                    selected: {clearOnly},
                    onSelectionChanged: (s) => setDialogState(() {
                      clearOnly = s.first;
                      errorMsg = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (clearOnly)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.warningColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Clearing removes the forgotten PIN and unlocks any failed-attempt lock. The user can open Aura Wallet -> Set Wallet PIN to choose a new PIN themselves.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    )
                  else ...[
                    TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'New Temporary PIN (6 digits)',
                        prefixIcon: Icon(Icons.pin_outlined),
                        helperText:
                            'Clears any lockout and sets this 6-digit PIN.',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notification Note to User (optional)',
                      hintText: 'e.g. Verified identity & reset wallet PIN',
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMsg!,
                      style: const TextStyle(
                        color: AppTheme.dangerColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor:
                    clearOnly ? AppTheme.warningColor : AppTheme.accentColor,
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      final pin = pinCtrl.text.trim();
                      if (!clearOnly && !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
                        setDialogState(
                          () => errorMsg = 'Enter exactly 6 numeric digits.',
                        );
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errorMsg = null;
                      });
                      try {
                        await ref
                            .read(adminRepositoryProvider)
                            .adminResetWalletPin(
                              userId: user.id,
                              newPin: pin,
                              clearPin: clearOnly,
                              note: noteCtrl.text,
                            );
                        ref.invalidate(adminWalletsProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          AppSnackbars.showSuccess(
                            context,
                            clearOnly
                                ? 'Wallet PIN cleared for ${user.email}.'
                                : 'New Wallet PIN set for ${user.email}.',
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          errorMsg = e.toString();
                        });
                      }
                    },
              child: Text(
                submitting
                    ? 'Updating...'
                    : (clearOnly ? 'Clear Forgotten PIN' : 'Save New PIN'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(adminCustomersProvider);
    final wallets = ref.watch(adminWalletsProvider).asData?.value ?? const {};

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Customers & Wallet Accounts',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by name or email...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      setState(() => _search = v.trim().toLowerCase()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: customersAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (profiles) {
                final filtered = profiles.where((u) {
                  if (_search.isEmpty) return true;
                  return u.fullName.toLowerCase().contains(_search) ||
                      u.email.toLowerCase().contains(_search);
                }).toList();

                return Card(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final u = filtered[index];
                      final wallet = wallets[u.id];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              child: Text(
                                u.fullName.isNotEmpty
                                    ? u.fullName[0].toUpperCase()
                                    : 'U',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.fullName.isEmpty ? u.email : u.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${u.email} • ${u.role.toUpperCase()} • Joined ${AppFormatters.date(u.createdAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        'Wallet: ${AppFormatters.currency(wallet?.balance ?? 0)}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.primarySeed,
                                        ),
                                      ),
                                      Text(
                                        wallet?.hasPin == true
                                            ? '• PIN Set'
                                            : '• No PIN',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: wallet?.hasPin == true
                                              ? AppTheme.successColor
                                              : Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: const Size(0, 34),
                                  ),
                                  onPressed: () =>
                                      _openResetPinDialog(context, u, wallet),
                                  icon: const Icon(Icons.pin_outlined, size: 15),
                                  label: const Text(
                                    'Reset PIN',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                StatusBadge(
                                  status: u.isActive ? 'active' : 'inactive',
                                ),
                                if (!u.isAdmin)
                                  Switch(
                                    value: u.isActive,
                                    onChanged: (val) async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .setUserActiveStatus(
                                            userId: u.id,
                                            isActive: val,
                                          );
                                      ref.invalidate(adminCustomersProvider);
                                    },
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
            ),
          ),
        ],
      ),
    );
  }
}

class AdminReviewsTab extends ConsumerWidget {
  const AdminReviewsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(adminReviewsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reviews Moderation',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: reviewsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (reviews) {
                if (reviews.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.reviews_outlined,
                    title: 'No Reviews Yet',
                    subtitle: 'Customer product reviews will appear here.',
                  );
                }
                return Card(
                  child: ListView.separated(
                    itemCount: reviews.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final r = reviews[index];
                      return ListTile(
                        title: Text(
                          '${r.productName ?? 'Product'} • ${r.rating}★ by ${r.reviewerName ?? 'Customer'}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(r.comment),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusBadge(
                              status: r.isApproved ? 'approved' : 'inactive',
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              value: r.isApproved,
                              onChanged: (val) async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .moderateReview(
                                      reviewId: r.id,
                                      isApproved: val,
                                    );
                                ref.invalidate(adminReviewsProvider);
                              },
                            ),
                          ],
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
