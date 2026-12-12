import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/coin_models.dart';
import '../../../models/profile.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/customer_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

// ---------------------------------------------------------------------------
// 1. NOTIFICATIONS BROADCASTER TAB
// ---------------------------------------------------------------------------
class AdminNotificationsTab extends ConsumerStatefulWidget {
  const AdminNotificationsTab({super.key});

  @override
  ConsumerState<AdminNotificationsTab> createState() =>
      _AdminNotificationsTabState();
}

class _AdminNotificationsTabState extends ConsumerState<AdminNotificationsTab> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  String _type = 'promo';
  String? _targetUserId; // null = All active customers
  bool _sending = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_titleCtrl.text.trim().isEmpty || _bodyCtrl.text.trim().isEmpty) {
      AppSnackbars.showError(context, 'Enter notification title and message.');
      return;
    }
    setState(() => _sending = true);
    try {
      final count = await ref.read(adminRepositoryProvider).sendNotification(
            title: _titleCtrl.text,
            body: _bodyCtrl.text,
            type: _type,
            targetUserId: _targetUserId,
          );
      _titleCtrl.clear();
      _bodyCtrl.clear();
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Notification delivered to $count customer(s)!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(adminCustomersProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Send Notifications to Customers',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Broadcast Flash Sale promos, festival drops, or direct updates straight to customer notifications.',
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    customersAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (customers) => DropdownButtonFormField<String?>(
                        initialValue: _targetUserId,
                        decoration:
                            const InputDecoration(labelText: 'Audience'),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All Active Customers (Broadcast)'),
                          ),
                          ...customers.map(
                            (c) => DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(
                                  '${c.fullName.isEmpty ? c.email : c.fullName} (${c.email})'),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _targetUserId = v),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _type,
                      decoration:
                          const InputDecoration(labelText: 'Notification Type'),
                      items: const ['promo', 'system', 'order', 'payment']
                          .map((t) => DropdownMenuItem(
                                value: t,
                                child: Text(t.toUpperCase()),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _type = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title (e.g. Mega Flash Sale Starts Now!)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _bodyCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Message Body',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.accentColor),
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                      label:
                          Text(_sending ? 'Sending...' : 'Send Notification'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. STAFF & ROLES MANAGEMENT TAB
// ---------------------------------------------------------------------------
class AdminStaffRolesTab extends ConsumerWidget {
  const AdminStaffRolesTab({super.key});

  static const _availablePermissions = [
    'orders',
    'products',
    'inventory',
    'payments',
    'promotions',
    'customers',
    'support',
  ];

  Future<void> _editRoleDialog(
    BuildContext context,
    WidgetRef ref,
    Profile user,
  ) async {
    String role = user.role;
    bool isActive = user.isActive;
    final perms = Set<String>.from(user.staffPermissions);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Manage Role: ${user.fullName.isEmpty ? user.email : user.fullName}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Account Role'),
                    items: const ['customer', 'staff', 'manager', 'admin']
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.toUpperCase()),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => role = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Account Active'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Staff Permissions',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _availablePermissions.map((p) {
                      final selected = perms.contains(p);
                      return FilterChip(
                        label: Text(p.toUpperCase()),
                        selected: selected,
                        onSelected: (v) => setDialogState(() {
                          if (v) {
                            perms.add(p);
                          } else {
                            perms.remove(p);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ],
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
                try {
                  await ref.read(adminRepositoryProvider).updateUserRole(
                        userId: user.id,
                        role: role,
                        permissions: perms.toList(),
                        isActive: isActive,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Role'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminCustomersProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Staff role & permissions updated.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(adminCustomersProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Staff & Role Permissions',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Assign Admin, Manager, Staff, or Customer roles and control staff access permissions.',
          ),
          const SizedBox(height: 16),
          Expanded(
            child: usersAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (users) => Card(
                child: ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final u = users[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: u.isAdmin
                            ? AppTheme.accentColor.withValues(alpha: 0.16)
                            : null,
                        child: Icon(
                          u.isAdmin
                              ? Icons.admin_panel_settings
                              : u.isStaffOrAdmin
                                  ? Icons.badge_outlined
                                  : Icons.person_outline,
                        ),
                      ),
                      title: Text(
                        '${u.fullName.isEmpty ? u.email : u.fullName} • ${u.role.toUpperCase()}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        u.staffPermissions.isEmpty
                            ? u.email
                            : '${u.email} • Permissions: ${u.staffPermissions.join(', ')}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusBadge(status: u.isActive ? 'active' : 'inactive'),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () => _editRoleDialog(context, ref, u),
                            child: const Text('Role & Access'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. STORE INFO, PAYMENT CONFIG & GLOBAL FLASH SALE SETTINGS TAB
// ---------------------------------------------------------------------------
class AdminStoreSettingsTab extends ConsumerStatefulWidget {
  const AdminStoreSettingsTab({super.key});

  @override
  ConsumerState<AdminStoreSettingsTab> createState() =>
      _AdminStoreSettingsTabState();
}

class _AdminStoreSettingsTabState extends ConsumerState<AdminStoreSettingsTab> {
  final _storeNameCtrl = TextEditingController();
  final _storeEmailCtrl = TextEditingController();
  final _storePhoneCtrl = TextEditingController();
  final _storeAddrCtrl = TextEditingController();
  final _bakongAcctCtrl = TextEditingController();
  final _bakongNameCtrl = TextEditingController();
  final _flashTitleCtrl = TextEditingController();
  final _flashSubtitleCtrl = TextEditingController();
  final _flashBadgeCtrl = TextEditingController();
  bool _codEnabled = true;
  bool _khqrEnabled = true;
  bool _walletEnabled = true;
  bool _flashActive = true;
  DateTime _flashEndsAt = DateTime.now().add(const Duration(hours: 12));
  bool _loaded = false;
  bool _saving = false;

  void _sync(StoreSettingsModel s) {
    if (_loaded) return;
    _loaded = true;
    _storeNameCtrl.text = s.storeName;
    _storeEmailCtrl.text = s.storeEmail;
    _storePhoneCtrl.text = s.storePhone;
    _storeAddrCtrl.text = s.storeAddress;
    _bakongAcctCtrl.text = s.bakongAccountId;
    _bakongNameCtrl.text = s.bakongMerchantName;
    _flashTitleCtrl.text = s.flashSaleTitle;
    _flashSubtitleCtrl.text = s.flashSaleSubtitle;
    _flashBadgeCtrl.text = s.flashSalePromoBadge;
    _codEnabled = s.codEnabled;
    _khqrEnabled = s.khqrEnabled;
    _walletEnabled = s.walletEnabled;
    _flashActive = s.flashSaleActive;
    _flashEndsAt =
        s.flashSaleEndsAt ?? DateTime.now().add(const Duration(hours: 12));
  }

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _storeEmailCtrl.dispose();
    _storePhoneCtrl.dispose();
    _storeAddrCtrl.dispose();
    _bakongAcctCtrl.dispose();
    _bakongNameCtrl.dispose();
    _flashTitleCtrl.dispose();
    _flashSubtitleCtrl.dispose();
    _flashBadgeCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(StoreSettingsModel base) async {
    setState(() => _saving = true);
    try {
      await ref.read(adminRepositoryProvider).updateStoreSettings(
            usdToKhrRate: base.usdToKhrRate,
            coinsPerUsd: base.coinsPerUsd,
            welcomeBonusEnabled: base.welcomeBonusEnabled,
            welcomeBonusCoins: base.welcomeBonusCoins,
            welcomeBonusTitle: base.welcomeBonusTitle,
            storeName: _storeNameCtrl.text,
            storeEmail: _storeEmailCtrl.text,
            storePhone: _storePhoneCtrl.text,
            storeAddress: _storeAddrCtrl.text,
            bakongAccountId: _bakongAcctCtrl.text,
            bakongMerchantName: _bakongNameCtrl.text,
            codEnabled: _codEnabled,
            khqrEnabled: _khqrEnabled,
            walletEnabled: _walletEnabled,
            flashSaleTitle: _flashTitleCtrl.text,
            flashSaleSubtitle: _flashSubtitleCtrl.text,
            flashSaleActive: _flashActive,
            flashSaleEndsAt: _flashEndsAt,
            flashSalePromoBadge: _flashBadgeCtrl.text,
          );
      ref.invalidate(adminStoreSettingsProvider);
      ref.invalidate(storeSettingsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Store settings, payments & global Flash Sale timer saved!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(adminStoreSettingsProvider);

    return settingsAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(message: e.toString()),
      data: (s) {
        _sync(s);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Store Settings, Payments & Flash Sale Timer',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 16),

              // 1. Global Flash Sales Configuration
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Global Flash Sale Countdown & Special Promo',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Flash Sale Active on Storefront'),
                        value: _flashActive,
                        onChanged: (v) => setState(() => _flashActive = v),
                      ),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 260,
                            child: TextField(
                              controller: _flashTitleCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Flash Sale Title'),
                            ),
                          ),
                          SizedBox(
                            width: 300,
                            child: TextField(
                              controller: _flashSubtitleCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Special Promo Subtitle'),
                            ),
                          ),
                          SizedBox(
                            width: 200,
                            child: TextField(
                              controller: _flashBadgeCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Promo Badge'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Ends at: ${AppFormatters.dateTime(_flashEndsAt)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [2, 6, 12, 24, 72]
                            .map(
                              (hrs) => ActionChip(
                                avatar: const Icon(Icons.timer_outlined, size: 16),
                                label: Text('Set +$hrs Hours from Now'),
                                onPressed: () => setState(
                                  () => _flashEndsAt =
                                      DateTime.now().add(Duration(hours: hrs)),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 2. Store Info & Payment Configuration
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Store Information & Payment Configuration',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 260,
                            child: TextField(
                              controller: _storeNameCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Store Name'),
                            ),
                          ),
                          SizedBox(
                            width: 260,
                            child: TextField(
                              controller: _storeEmailCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Support Email'),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: TextField(
                              controller: _storePhoneCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Support Phone'),
                            ),
                          ),
                          SizedBox(
                            width: 300,
                            child: TextField(
                              controller: _storeAddrCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Store Address'),
                            ),
                          ),
                          SizedBox(
                            width: 260,
                            child: TextField(
                              controller: _bakongAcctCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Bakong Receiver ID'),
                            ),
                          ),
                          SizedBox(
                            width: 260,
                            child: TextField(
                              controller: _bakongNameCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Bakong Merchant Name'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Bakong KHQR Checkout'),
                        value: _khqrEnabled,
                        onChanged: (v) => setState(() => _khqrEnabled = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Aura Wallet Checkout'),
                        value: _walletEnabled,
                        onChanged: (v) => setState(() => _walletEnabled = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Cash on Delivery (COD)'),
                        value: _codEnabled,
                        onChanged: (v) => setState(() => _codEnabled = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentColor),
                onPressed: _saving ? null : () => _save(s),
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving
                    ? 'Saving...'
                    : 'Save All Store & Flash Sale Settings'),
              ),
            ],
          ),
        );
      },
    );
  }
}
