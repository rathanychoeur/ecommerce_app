import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/coin_wallet_sheet.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/welcome_deals_sheet.dart';

class CustomerProfileScreen extends ConsumerStatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  ConsumerState<CustomerProfileScreen> createState() =>
      _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends ConsumerState<CustomerProfileScreen> {
  static bool _guestPopupAutoShown = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _maybeScheduleGuestWelcomePopup();
  }

  void _maybeScheduleGuestWelcomePopup() {
    if (_guestPopupAutoShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _guestPopupAutoShown) return;
      final uid = ref.read(currentUserIdProvider);
      if (uid == null) {
        _guestPopupAutoShown = true;
        showWelcomeDealsSheet(context);
      }
    });
  }

  Future<void> _pickAndUploadAvatar(String userId) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      imageQuality: 85,
    );
    if (picked == null) return;

    setState(() => _uploadingAvatar = true);
    try {
      final uploaded = await ref
          .read(storageServiceProvider)
          .uploadAvatar(userId: userId, file: picked);
      final current = ref.read(currentProfileProvider).asData?.value;
      await ref.read(authRepositoryProvider).updateProfile(
            fullName: current?.fullName ?? '',
            phone: current?.phone,
            avatarUrl: uploaded.publicUrl,
          );
      ref.invalidate(currentProfileProvider);
      if (mounted) AppSnackbars.showSuccess(context, 'Avatar updated');
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _editProfileDialog(
      String initialName, String? initialPhone) async {
    final nameCtrl = TextEditingController(text: initialName);
    final phoneCtrl = TextEditingController(text: initialPhone ?? '');
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) => AppValidators.requiredField(v, 'Full name'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone'),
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
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(authRepositoryProvider).updateProfile(
                      fullName: nameCtrl.text,
                      phone: phoneCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      ref.invalidate(currentProfileProvider);
      if (mounted) AppSnackbars.showSuccess(context, 'Profile saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    final profileAsync = ref.watch(currentProfileProvider);
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final orders = ref.watch(myOrdersProvider).asData?.value ?? const [];
    final wallet = ref.watch(myWalletProvider).asData?.value;
    final showBack = context.canPop();

    if (uid == null) {
      return _GuestProfileScaffold(
        showBack: showBack,
        cartCount: ref.watch(cartItemCountProvider),
        settings: settings,
        currencyCode: currencyCode,
        onOpenGuestSettings: () => _showGuestPreferencesSheet(context, settings),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: showBack ? const SmartBackButton() : null,
        title: const Text('My Account'),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          IconButton(
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
        data: (profile) {
          if (profile == null) return const LoadingView();
          final coinUsd = AppFormatters.coinsToUsd(
            profile.coinBalance,
            coinsPerUsd: settings.coinsPerUsd,
          );
          final pendingOrders = orders
              .where((o) =>
                  o.status == 'pending' || o.status == 'processing')
              .length;
          final shippedOrders =
              orders.where((o) => o.status == 'shipped').length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Shopee/Alibaba Vibrant Profile Hero
                    AnimatedEntrance(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: AppTheme.commerceGradient,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Stack(
                              children: [
                                CircleAvatar(
                                  radius: 36,
                                  backgroundColor: Colors.white,
                                  child: profile.avatarUrl != null
                                      ? ClipOval(
                                          child: AppNetworkImage(
                                            imageUrl: profile.avatarUrl,
                                            width: 70,
                                            height: 70,
                                          ),
                                        )
                                      : Text(
                                          profile.fullName.isNotEmpty
                                              ? profile.fullName[0]
                                                  .toUpperCase()
                                              : 'U',
                                          style: const TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w900,
                                            color: AppTheme.accentColor,
                                          ),
                                        ),
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Material(
                                    color: const Color(0xFF0F172A),
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: _uploadingAvatar
                                          ? null
                                          : () =>
                                              _pickAndUploadAvatar(profile.id),
                                      child: const Padding(
                                        padding: EdgeInsets.all(5),
                                        child: Icon(
                                          Icons.camera_alt,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.fullName.isEmpty
                                        ? 'Customer'
                                        : profile.fullName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    profile.email,
                                    style:
                                        const TextStyle(color: Colors.white70),
                                  ),
                                  if (profile.phone != null)
                                    Text(
                                      profile.phone!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit profile',
                              onPressed: () => _editProfileDialog(
                                profile.fullName,
                                profile.phone,
                              ),
                              icon: const Icon(Icons.edit_outlined,
                                  color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Aura Wallet (Money Balance, Top Up, Withdraw, PIN)
                    AnimatedEntrance(
                      delayMs: 40,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => context.push('/wallet'),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(
                              gradient: AppTheme.navyGradient,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.account_balance_wallet_rounded,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Aura Wallet',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            AppFormatters.displayMoney(
                                              wallet?.balance ?? 0,
                                              currencyCode: currencyCode,
                                              khrRate: settings.usdToKhrRate,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 20,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppTheme.accentColor,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        minimumSize: const Size(0, 36),
                                      ),
                                      onPressed: () => context.push('/wallet'),
                                      icon: const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Wallet',
                                        style: TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  wallet?.hasPin == true
                                      ? 'PIN Protected • Add Money, Withdraw & Instant Checkout'
                                      : 'Tap to add money & set Wallet PIN for instant checkout',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Aura Coins Wallet & Claim Banner
                    AnimatedEntrance(
                      delayMs: 60,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => showCoinWalletSheet(context),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const [
                                        Color(0xFF451A03),
                                        Color(0xFF78350F),
                                      ]
                                    : const [
                                        Color(0xFFFFFBEB),
                                        Color(0xFFFEF3C7),
                                      ],
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppTheme.coinGold.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.monetization_on_rounded,
                                        color: AppTheme.coinGoldDark,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Aura Coins',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF92400E),
                                            ),
                                          ),
                                          Text(
                                            '${profile.coinBalance} Coins',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 19,
                                              color: Color(0xFF78350F),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppTheme.coinGoldDark,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        minimumSize: const Size(0, 36),
                                      ),
                                      onPressed: () =>
                                          showCoinWalletSheet(context),
                                      icon: const Icon(
                                        Icons.card_giftcard_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Claim',
                                        style: TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Value: ${AppFormatters.displayMoney(coinUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} • Claim free gifts & festival drops',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Order Quick Status Bar (Shopee-style)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 14, horizontal: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ProfileOrderShortcut(
                                icon: Icons.payments_outlined,
                                label: 'Pending ($pendingOrders)',
                                onTap: () => context.push('/orders'),
                              ),
                            ),
                            Expanded(
                              child: _ProfileOrderShortcut(
                                icon: Icons.local_shipping_outlined,
                                label: 'Shipping ($shippedOrders)',
                                onTap: () => context.push('/orders'),
                              ),
                            ),
                            Expanded(
                              child: _ProfileOrderShortcut(
                                icon: Icons.receipt_long_outlined,
                                label: 'All (${orders.length})',
                                onTap: () => context.push('/orders'),
                              ),
                            ),
                            Expanded(
                              child: _ProfileOrderShortcut(
                                icon: Icons.favorite_outline,
                                label: 'Wishlist',
                                onTap: () => context.go('/wishlist'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    Card(
                      child: Column(
                        children: [
                          if (profile.isStaffOrAdmin) ...[
                            ListTile(
                              leading: const Icon(Icons.admin_panel_settings,
                                  color: AppTheme.accentColor),
                              title: const Text('Admin Web Dashboard',
                                  style: TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: const Text(
                                  'Manage catalog, coins, drops, orders & shipping'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.go('/admin'),
                            ),
                            const Divider(height: 1),
                          ],
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.currency_exchange_rounded,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Display Currency',
                                            style: TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            'Currently $currencyCode (\$1 = ${AppFormatters.currencyKhr(1, rate: settings.usdToKhrRate)})',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                SegmentedButton<String>(
                                  segments: const [
                                    ButtonSegment(
                                      value: 'USD',
                                      label: Text('US Dollar (\$)'),
                                    ),
                                    ButtonSegment(
                                      value: 'KHR',
                                      label: Text('Khmer Riel (៛)'),
                                    ),
                                  ],
                                  selected: {currencyCode},
                                  onSelectionChanged: (s) => ref
                                      .read(currencyCodeProvider.notifier)
                                      .setCurrency(s.first),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.card_giftcard_outlined,
                                color: AppTheme.coinGoldDark),
                            title: const Text('Rewards & Vouchers Hub'),
                            subtitle: const Text(
                                'Claim coins, festival drops & promo codes'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/rewards'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: const Text('Order History'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/orders'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.location_on_outlined),
                            title: const Text('Delivery Addresses'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/addresses'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: Badge.count(
                              count: unreadNotifs,
                              isLabelVisible: unreadNotifs > 0,
                              child: const Icon(Icons.notifications_outlined),
                            ),
                            title: const Text('Notifications'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/notifications'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.verified_user_outlined),
                            title: const Text('AuraStore Guide & Protection'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/about'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.support_agent_outlined),
                            title: const Text('Help & Support Chat'),
                            subtitle: const Text('Live order tickets & FAQs'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/support'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.settings_outlined),
                            title: const Text('Settings & Preferences'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/settings'),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                                Icons.admin_panel_settings_outlined),
                            title: const Text('Admin Portal Login'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/admin-login'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () async {
                        _guestPopupAutoShown = false;
                        await ref.read(authRepositoryProvider).signOut();
                        ref.invalidate(currentProfileProvider);
                        ref.invalidate(cartProvider);
                        if (context.mounted) context.go('/home');
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign Out'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showGuestPreferencesSheet(
    BuildContext context,
    StoreSettingsModel settings,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final themeMode = ref.watch(themeModeProvider);
          final currencyCode = ref.watch(currencyCodeProvider);
          final biometric = ref.watch(quickBiometricProvider);

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Quick Preferences',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Display Currency',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'USD', label: Text('USD (\$)', maxLines: 1)),
                      ButtonSegment(value: 'KHR', label: Text('KHR (៛)', maxLines: 1)),
                    ],
                    selected: {currencyCode},
                    onSelectionChanged: (s) =>
                        ref.read(currencyCodeProvider.notifier).setCurrency(s.first),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Appearance',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('Auto', maxLines: 1)),
                      ButtonSegment(value: ThemeMode.light, label: Text('Light', maxLines: 1)),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark', maxLines: 1)),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (s) =>
                        ref.read(themeModeProvider.notifier).setThemeMode(s.first),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Biometric / Touch ID Quick Sign-In'),
                    value: biometric,
                    onChanged: (v) =>
                        ref.read(quickBiometricProvider.notifier).toggle(v),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentColor,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      context.push('/login');
                    },
                    child: const Text('Sign In to Sync Account'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GuestProfileScaffold extends ConsumerStatefulWidget {
  const _GuestProfileScaffold({
    required this.showBack,
    required this.cartCount,
    required this.settings,
    required this.currencyCode,
    required this.onOpenGuestSettings,
  });

  final bool showBack;
  final int cartCount;
  final StoreSettingsModel settings;
  final String currencyCode;
  final VoidCallback onOpenGuestSettings;

  @override
  ConsumerState<_GuestProfileScaffold> createState() =>
      _GuestProfileScaffoldState();
}

class _GuestProfileScaffoldState extends ConsumerState<_GuestProfileScaffold> {
  late Timer _timer;
  Duration _remaining = const Duration(hours: 5, minutes: 50, seconds: 53);

  @override
  void initState() {
    super.initState();
    _syncCountdown();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _syncCountdown();
    });
  }

  void _syncCountdown() {
    final ends = widget.settings.flashSaleEndsAt;
    Duration next;
    if (ends != null && ends.isAfter(DateTime.now())) {
      next = ends.difference(DateTime.now());
    } else {
      final sec = _remaining.inSeconds - 1;
      next = Duration(seconds: sec > 0 ? sec : 5 * 3600 + 50 * 60 + 53);
    }
    if (mounted) {
      setState(() => _remaining = next);
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _pad(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final coupons = ref.watch(activeCouponsProvider).asData?.value ?? const [];
    final offer = WelcomeVoucherOffer.fromData(
      settings: widget.settings,
      coupons: coupons,
      currencyCode: widget.currencyCode,
    );

    final hours = _pad(_remaining.inHours.clamp(0, 99));
    final mins = _pad(_remaining.inMinutes % 60);
    final secs = _pad(_remaining.inSeconds % 60);

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF4F6FA),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Vibrant Shopee-style Orange/Coral Header with Login & Sign Up
                Container(
                  decoration: const BoxDecoration(
                    gradient: AppTheme.commerceGradient,
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 10, 18),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (widget.showBack)
                                const SmartBackButton(color: Colors.white),
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const CurrencyTogglePill(compact: true),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Preferences',
                                visualDensity: VisualDensity.compact,
                                onPressed: widget.onOpenGuestSettings,
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  color: Colors.white,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Shopping Cart',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => context.go('/cart'),
                                icon: Badge.count(
                                  count: widget.cartCount,
                                  isLabelVisible: widget.cartCount > 0,
                                  child: const Icon(
                                    Icons.shopping_cart_outlined,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Help & Support Chat',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => context.push('/support'),
                                icon: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.person_rounded,
                                  size: 32,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                height: 36,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppTheme.accentColor,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 18),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: () => context.push('/login'),
                                  child: const Text(
                                    'Login',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 36,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Colors.white,
                                      width: 1.3,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: () =>
                                      showWelcomeDealsSheet(context),
                                  child: const Text(
                                    'Sign Up',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 2. Welcome Gifts For You Banner Card (tapping opens Sign Up Deals Modal!)
                Container(
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => showWelcomeDealsSheet(context),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFF3E4), Color(0xFFFFE5CA)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFFED7AA),
                        ),
                      ),
                      child: Column(
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.center,
                            children: [
                              const Text(
                                'Welcome Gifts For You',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF78350F),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DigitalCountdownBox(hours),
                                  const Text(' : ',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF78350F))),
                                  DigitalCountdownBox(mins),
                                  const Text(' : ',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF78350F))),
                                  DigitalCountdownBox(secs),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          WelcomeVoucherTicket(
                            headline: offer.headline,
                            subtitle: offer.subtitle,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // 3. Seasonal / Flash Event Section (existing store features!)
                Container(
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              widget.settings.flashSaleTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => context.push('/deals'),
                            child: Text(
                              'See All ›',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _GuestFeatureSquare(
                              icon: Icons.bolt_rounded,
                              badgeText: widget.settings.flashSalePromoBadge,
                              label: 'Flash Sale',
                              gradient: const [
                                Color(0xFFEE4D2D),
                                Color(0xFFFF7337)
                              ],
                              onTap: () => context.push('/deals'),
                            ),
                          ),
                          Expanded(
                            child: _GuestFeatureSquare(
                              icon: Icons.card_giftcard_rounded,
                              badgeText: 'FREE',
                              label: 'New Friend Gift',
                              gradient: const [
                                Color(0xFFF59E0B),
                                Color(0xFFF97316)
                              ],
                              onTap: () => showWelcomeDealsSheet(context),
                            ),
                          ),
                          Expanded(
                            child: _GuestFeatureSquare(
                              icon: Icons.local_offer_rounded,
                              badgeText: 'HOT',
                              label: 'Super Deals',
                              gradient: const [
                                Color(0xFFEC4899),
                                Color(0xFFF43F5E)
                              ],
                              onTap: () => context.push('/products'),
                            ),
                          ),
                          Expanded(
                            child: _GuestFeatureSquare(
                              icon: Icons.monetization_on_rounded,
                              badgeText: '+COINS',
                              label: 'Coin Drops',
                              gradient: const [
                                Color(0xFFEAB308),
                                Color(0xFFD97706)
                              ],
                              onTap: () => showCoinWalletSheet(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // 4. My Wallet Section
                Container(
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'My Wallet',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _GuestWalletItem(
                              icon: Icons.monetization_on_outlined,
                              title: 'Aura Coins',
                              caption: 'Click to earn coins',
                              onTap: () => showCoinWalletSheet(context),
                            ),
                          ),
                          Expanded(
                            child: _GuestWalletItem(
                              icon: Icons.confirmation_number_outlined,
                              title: 'My Vouchers',
                              caption: 'Use your vouchers today',
                              onTap: () => context.push('/rewards'),
                            ),
                          ),
                          Expanded(
                            child: _GuestWalletItem(
                              icon: Icons.account_balance_wallet_outlined,
                              title: 'Aura Wallet',
                              caption: 'Sign in for KHQR Pay',
                              onTap: () => showWelcomeDealsSheet(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // 5. More Activities Section (2-column cards wired to real app features)
                Container(
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'More Activities',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, constraints) {
                          final itemWidth = (constraints.maxWidth - 10) / 2;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.mark_email_unread_outlined,
                                iconColor: AppTheme.accentColor,
                                label: 'Share & Earn',
                                onTap: () => context.push('/rewards'),
                              ),
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.favorite_outline_rounded,
                                iconColor: const Color(0xFFEF4444),
                                label: 'My Likes',
                                onTap: () => context.go('/wishlist'),
                              ),
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.schedule_rounded,
                                iconColor: const Color(0xFF2563EB),
                                label: 'Recently Viewed',
                                onTap: () => context.push('/search'),
                              ),
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.help_outline_rounded,
                                iconColor: const Color(0xFF0EA5E9),
                                label: 'Help & FAQs',
                                onTap: () => context.push('/faqs'),
                              ),
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.verified_user_outlined,
                                iconColor: const Color(0xFF10B981),
                                label: 'AuraStore Guide',
                                onTap: () => context.push('/about'),
                              ),
                              _GuestActivityTile(
                                width: itemWidth,
                                icon: Icons.storefront_outlined,
                                iconColor: const Color(0xFFF59E0B),
                                label: 'All Products',
                                onTap: () => context.push('/products'),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuestFeatureSquare extends StatelessWidget {
  const _GuestFeatureSquare({
    required this.icon,
    required this.badgeText,
    required this.label,
    required this.gradient,
    required this.onTap,
  });

  final IconData icon;
  final String badgeText;
  final String label;
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: gradient.first.withValues(alpha: 0.14),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) =>
                        LinearGradient(colors: gradient).createShader(bounds),
                    child: Icon(icon, size: 28, color: Colors.white),
                  ),
                  Positioned(
                    bottom: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: gradient),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badgeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestWalletItem extends StatelessWidget {
  const _GuestWalletItem({
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          children: [
            Icon(icon, size: 28, color: const Color(0xFF334155)),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.accentColor,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestActivityTile extends StatelessWidget {
  const _GuestActivityTile({
    required this.width,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.45)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                Icon(icon, size: 22, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileOrderShortcut extends StatelessWidget {
  const _ProfileOrderShortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          children: [
            Icon(icon, size: 24, color: AppTheme.accentColor),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
