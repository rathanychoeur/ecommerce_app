import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../models/wallet_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/status_badge.dart';
import '../../shared/widgets/wallet_pin_verify_sheet.dart';
import 'wallet_actions_sheets.dart';

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  String _txFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(myWalletProvider);
    ref.invalidate(myWalletTransactionsProvider);
    ref.invalidate(myWalletRequestsProvider);
    ref.invalidate(myWalletDepositsProvider);
    ref.invalidate(myWalletWithdrawalsProvider);
    ref.invalidate(myWalletVouchersProvider);
    ref.invalidate(myWalletCardsProvider);
  }

  Future<void> _openPinDialog(WalletModel wallet) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(wallet.hasPin ? 'Change Wallet PIN' : 'Create Wallet PIN'),
        content: Form(
          key: formKey,
          child: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Your 6-digit PIN authorizes transfers, orders, vouchers, and withdrawals.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (wallet.hasPin) ...[
                  TextFormField(
                    controller: currentCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Current PIN',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (v) =>
                        (v == null || !RegExp(r'^[0-9]{4,6}$').hasMatch(v))
                            ? 'Enter 4-6 digits'
                            : null,
                  ),
                  const SizedBox(height: 8),
                ],
                TextFormField(
                  controller: newCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'New PIN (6 digits)',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                  validator: (v) =>
                      (v == null || !RegExp(r'^[0-9]{6}$').hasMatch(v))
                          ? 'Enter exactly 6 numeric digits'
                          : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: confirmCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Confirm New PIN',
                    prefixIcon: Icon(Icons.check_circle_outline),
                  ),
                  validator: (v) =>
                      v != newCtrl.text ? 'PINs do not match' : null,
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
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(walletRepositoryProvider).setWalletPin(
                      newPin: newCtrl.text,
                      currentPin: wallet.hasPin ? currentCtrl.text : null,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );

    if (saved == true) {
      _refreshAll();
      if (mounted) AppSnackbars.showSuccess(context, 'Wallet PIN secured!');
    }
  }

  Future<void> _openDepositDialog(StoreSettingsModel settings) async {
    final amountCtrl = TextEditingController(text: '10.00');
    final refCtrl = TextEditingController();
    String method = 'bakong_khqr';
    String currency = ref.read(currencyCodeProvider);
    final idemKey = const Uuid().v4();
    bool submitting = false;

    final dep = await showDialog<WalletDepositModel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Top Up Aura Wallet'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [5, 10, 25, 50, 100]
                        .map(
                          (amt) => ActionChip(
                            label: Text('\$$amt'),
                            onPressed: () => setDialogState(
                              () => amountCtrl.text = amt.toStringAsFixed(2),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Deposit Amount (USD)',
                      prefixIcon: Icon(Icons.attach_money),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Deposit Method',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  RadioGroup<String>(
                    groupValue: method,
                    onChanged: (v) {
                      if (v != null) setDialogState(() => method = v);
                    },
                    child: const Column(
                      children: [
                        RadioListTile<String>(
                          value: 'bakong_khqr',
                          contentPadding: EdgeInsets.zero,
                          title: Text('Bakong KHQR (Instant Verify)'),
                          subtitle: Text('Verified via NBC Bakong Open API'),
                        ),
                        RadioListTile<String>(
                          value: 'bank_transfer',
                          contentPadding: EdgeInsets.zero,
                          title: Text('Bank Transfer (Admin Approval)'),
                          subtitle:
                              Text('Submit bank reference for admin credit'),
                        ),
                      ],
                    ),
                  ),
                  if (method == 'bakong_khqr') ...[
                    const SizedBox(height: 6),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'USD', label: Text('Pay USD')),
                        ButtonSegment(value: 'KHR', label: Text('Pay KHR')),
                      ],
                      selected: {currency},
                      onSelectionChanged: (s) =>
                          setDialogState(() => currency = s.first),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: refCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Bank / Reference Note',
                      ),
                    ),
                  ],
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
              onPressed: submitting
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (amt < 0.10) {
                        AppSnackbars.showError(
                          ctx,
                          'Minimum deposit is \$0.10 USD.',
                        );
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        var created = await ref
                            .read(walletRepositoryProvider)
                            .createDepositRequest(
                              amountUsd: amt,
                              method: method,
                              currency: method == 'bakong_khqr' ? currency : 'USD',
                              idempotencyKey: idemKey,
                              referenceNote: refCtrl.text,
                            );
                        if (method == 'bakong_khqr') {
                          await ref
                              .read(paymentServiceProvider)
                              .createDepositBakongKhqr(created.id);
                          final allDeps = await ref
                              .read(walletRepositoryProvider)
                              .fetchMyDeposits();
                          created = allDeps.firstWhere(
                            (d) => d.id == created.id,
                            orElse: () => created,
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx, created);
                      } catch (e) {
                        setDialogState(() => submitting = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(submitting ? 'Processing...' : 'Continue'),
            ),
          ],
        ),
      ),
    );

    if (dep != null) {
      _refreshAll();
      if (dep.method == 'bakong_khqr' && mounted) {
        await _openDepositKhqrVerifyModal(dep);
      } else if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Deposit submitted! Awaiting administrator verification.',
        );
      }
    }
  }

  Future<void> _openDepositKhqrVerifyModal(WalletDepositModel dep) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DepositKhqrDialog(
        deposit: dep,
        onSettled: _refreshAll,
      ),
    );
    _refreshAll();
  }

  Future<void> _openWithdrawDialog(WalletModel wallet) async {
    if (!wallet.hasPin) {
      AppSnackbars.showError(
        context,
        'Please set a Wallet PIN before requesting a withdrawal.',
      );
      await _openPinDialog(wallet);
      return;
    }

    final amountCtrl = TextEditingController();
    final acctCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    String destType = 'BAKONG';
    final idemKey = const Uuid().v4();
    bool submitting = false;

    final created = await showDialog<WalletWithdrawalModel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Withdraw Money'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Available Balance: ${AppFormatters.currency(wallet.balance)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Withdrawal Amount (USD, min \$1.00)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: destType,
                    decoration: const InputDecoration(labelText: 'Bank / Rail'),
                    items: const ['BAKONG', 'ABA', 'ACLEDA', 'WING']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => destType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: acctCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Destination Account ID / Number',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Recipient Account Name',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Authorize with Wallet PIN',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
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
              onPressed: submitting
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (amt < 1.0) {
                        AppSnackbars.showError(ctx, 'Minimum withdrawal is \$1.');
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        final res = await ref
                            .read(walletRepositoryProvider)
                            .requestWithdrawal(
                              amountUsd: amt,
                              destinationType: destType,
                              destinationAccount: acctCtrl.text,
                              destinationName: nameCtrl.text,
                              pin: pinCtrl.text,
                              idempotencyKey: idemKey,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, res);
                      } catch (e) {
                        setDialogState(() => submitting = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(submitting ? 'Submitting...' : 'Submit Withdrawal'),
            ),
          ],
        ),
      ),
    );

    if (created != null) {
      _refreshAll();
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Withdrawal request submitted for admin authorization.',
        );
      }
    }
  }

  List<WalletTransactionModel> _filterTransactions(
    List<WalletTransactionModel> all,
  ) {
    return switch (_txFilter) {
      'deposit' => all.where((t) => t.txType == 'deposit').toList(),
      'order_payment' => all.where((t) => t.txType == 'order_payment').toList(),
      'transfer' => all
          .where((t) => t.txType == 'transfer_out' || t.txType == 'transfer_in')
          .toList(),
      'refund' => all
          .where((t) =>
              t.txType == 'order_refund' || t.txType == 'withdrawal_refund')
          .toList(),
      'voucher' =>
        all.where((t) => t.txType == 'voucher_purchase').toList(),
      _ => all,
    };
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final walletAsync = ref.watch(myWalletProvider);
    final txAsync = ref.watch(myWalletTransactionsProvider);
    final requestsAsync = ref.watch(myWalletRequestsProvider);
    final depositsAsync = ref.watch(myWalletDepositsProvider);
    final withdrawalsAsync = ref.watch(myWalletWithdrawalsProvider);
    final balanceHidden = ref.watch(walletBalanceHiddenProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (uid == null) {
      return Scaffold(
        appBar: AppBar(
          leading: const SmartBackButton(fallbackRoute: '/home'),
          title: const Text('Aura Wallet'),
        ),
        body: EmptyStateView(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Sign In to Access Your Wallet',
          subtitle: 'Secure deposits, P2P transfers, e-vouchers & PIN protection.',
          actionLabel: 'Sign In',
          onAction: () => context.push('/login'),
        ),
      );
    }

    final pendingIncomingCount = (requestsAsync.asData?.value ?? const [])
        .where((r) => r.payerId == uid && r.isPending)
        .length;

    return Scaffold(
      backgroundColor: isDark ? null : const Color(0xFFFAFAFC),
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/profile'),
        title: const Text(
          'Aura Wallet',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          IconButton(
            tooltip: 'My Wallet QR Code',
            onPressed: () =>
                showWalletReceiveQrSheet(context, profile: profile),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: walletAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) =>
            ErrorStateView(message: e.toString(), onRetry: _refreshAll),
        data: (wallet) {
          if (wallet == null) return const LoadingView();

          final formattedBalance = AppFormatters.displayMoney(
            wallet.balance,
            currencyCode: currencyCode,
            khrRate: settings.usdToKhrRate,
          );
          final secondaryBalance = currencyCode == 'KHR'
              ? AppFormatters.currency(wallet.balance)
              : '≈ ${AppFormatters.currencyKhr(wallet.balance, rate: settings.usdToKhrRate)}';

          return RefreshIndicator(
            onRefresh: () async => _refreshAll(),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: NestedScrollView(
                  headerSliverBuilder: (_, _) => [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Signature AuraStore E-Wallet Balance Card
                            AnimatedEntrance(
                              child: Container(
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  gradient: isDark
                                      ? const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0xFF1E293B),
                                            Color(0xFF14213D),
                                            Color(0xFF4C1D24),
                                          ],
                                        )
                                      : AppTheme.commerceGradient,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: Colors.white
                                        .withValues(alpha: isDark ? 0.12 : 0.2),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.accentColor.withValues(
                                          alpha: isDark ? 0.16 : 0.28),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Stack(
                                  children: [
                                    Positioned(
                                      right: -28,
                                      top: -32,
                                      child: Container(
                                        width: 130,
                                        height: 130,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white
                                              .withValues(alpha: 0.08),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: -24,
                                      bottom: -36,
                                      child: Container(
                                        width: 110,
                                        height: 110,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AppTheme.coinGold
                                              .withValues(alpha: 0.10),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 18, 18, 18),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.16),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .account_balance_wallet_rounded,
                                                      size: 13,
                                                      color: Colors.white,
                                                    ),
                                                    SizedBox(width: 5),
                                                    Text(
                                                      'AuraPay Wallet',
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const Spacer(),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: (wallet.isReconciled
                                                          ? AppTheme
                                                              .successColor
                                                          : AppTheme
                                                              .warningColor)
                                                      .withValues(alpha: 0.25),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.3),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      wallet.isReconciled
                                                          ? Icons
                                                              .verified_rounded
                                                          : Icons
                                                              .sync_rounded,
                                                      size: 12,
                                                      color: Colors.white,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      wallet.isReconciled
                                                          ? 'Reconciled'
                                                          : 'Syncing',
                                                      style: const TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      balanceHidden
                                                          ? '••••••'
                                                          : formattedBalance,
                                                      style: theme.textTheme
                                                          .headlineMedium
                                                          ?.copyWith(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: -0.4,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      balanceHidden
                                                          ? 'Balance hidden for privacy'
                                                          : secondaryBalance,
                                                      style: theme
                                                          .textTheme.bodySmall
                                                          ?.copyWith(
                                                        color: Colors.white
                                                            .withValues(
                                                                alpha: 0.85),
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.18),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: IconButton(
                                                  tooltip: balanceHidden
                                                      ? 'Show Balance'
                                                      : 'Hide Balance',
                                                  onPressed: () => ref
                                                      .read(
                                                          walletBalanceHiddenProvider
                                                              .notifier)
                                                      .toggle(),
                                                  icon: Icon(
                                                    balanceHidden
                                                        ? Icons
                                                            .visibility_outlined
                                                        : Icons
                                                            .visibility_off_outlined,
                                                    color: Colors.white,
                                                    size: 22,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              _WalletGlassPill(
                                                icon: wallet.hasPin
                                                    ? Icons
                                                        .verified_user_outlined
                                                    : Icons.pin_outlined,
                                                label: wallet.hasPin
                                                    ? 'Change PIN'
                                                    : 'Set 6-Digit PIN',
                                                onTap: () =>
                                                    _openPinDialog(wallet),
                                              ),
                                              _WalletGlassPill(
                                                icon:
                                                    Icons.arrow_upward_rounded,
                                                label: 'Withdraw',
                                                onTap: () =>
                                                    _openWithdrawDialog(wallet),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Primary 4 Action Tiles Row matching screenshot
                            AnimatedEntrance(
                              delayMs: 50,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _WalletActionTile(
                                    label: 'Top up',
                                    icon: Icons.account_balance_wallet_outlined,
                                    bgColor: isDark
                                        ? const Color(0xFF312E81)
                                        : const Color(0xFFEDE7F6),
                                    iconColor: isDark
                                        ? const Color(0xFFC4B5FD)
                                        : const Color(0xFF4A148C),
                                    onTap: () => _openDepositDialog(settings),
                                  ),
                                  _WalletActionTile(
                                    label: 'Transfer',
                                    icon: Icons.send_outlined,
                                    bgColor: isDark
                                        ? const Color(0xFF831843)
                                        : const Color(0xFFFCE4EC),
                                    iconColor: isDark
                                        ? const Color(0xFFF9A8D4)
                                        : const Color(0xFFD81B60),
                                    onTap: () => showWalletTransferDialog(
                                      context,
                                      ref,
                                      wallet: wallet,
                                      settings: settings,
                                      currencyCode: currencyCode,
                                      onCompleted: _refreshAll,
                                    ),
                                  ),
                                  _WalletActionTile(
                                    label: 'Pay',
                                    icon: Icons.receipt_long_outlined,
                                    bgColor: isDark
                                        ? const Color(0xFF164E63)
                                        : const Color(0xFFE0F7FA),
                                    iconColor: isDark
                                        ? const Color(0xFF67E8F9)
                                        : const Color(0xFF00ACC1),
                                    onTap: () => showWalletPayOrderSheet(
                                      context,
                                      ref,
                                      wallet: wallet,
                                      settings: settings,
                                      currencyCode: currencyCode,
                                      onCompleted: _refreshAll,
                                    ),
                                  ),
                                  _WalletActionTile(
                                    label: 'Request',
                                    badgeCount: pendingIncomingCount,
                                    icon: Icons.monetization_on_outlined,
                                    bgColor: isDark
                                        ? const Color(0xFF14532D)
                                        : const Color(0xFFE8F5E9),
                                    iconColor: isDark
                                        ? const Color(0xFF86EFAC)
                                        : const Color(0xFF2E7D32),
                                    onTap: () => showWalletRequestDialog(
                                      context,
                                      ref,
                                      profile: profile,
                                      onCompleted: _refreshAll,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Divider(height: 1),
                            const SizedBox(height: 14),

                            Text(
                              'MORE...',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.9,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Secondary 4 Action Tiles Row matching screenshot
                            AnimatedEntrance(
                              delayMs: 90,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _WalletActionTile(
                                    label: 'E-voucher',
                                    icon: Icons.confirmation_number_outlined,
                                    bgColor: isDark
                                        ? const Color(0xFF1E3A8A)
                                        : const Color(0xFFE3F2FD),
                                    iconColor: isDark
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF0277BD),
                                    onTap: () => showWalletEVouchersSheet(
                                      context,
                                      ref,
                                      wallet: wallet,
                                      settings: settings,
                                      currencyCode: currencyCode,
                                      onCompleted: _refreshAll,
                                    ),
                                  ),
                                  _WalletActionTile(
                                    label: 'Track\nusage',
                                    icon: Icons.trending_up_rounded,
                                    bgColor: isDark
                                        ? theme
                                            .colorScheme.surfaceContainerHighest
                                        : const Color(0xFFF1F5F9),
                                    iconColor: theme.colorScheme.onSurface,
                                    onTap: () => showWalletTrackUsageSheet(
                                      context,
                                      transactions:
                                          txAsync.asData?.value ?? const [],
                                      settings: settings,
                                      currencyCode: currencyCode,
                                    ),
                                  ),
                                  _WalletActionTile(
                                    label: 'My Cards',
                                    icon: Icons.credit_card_outlined,
                                    bgColor: isDark
                                        ? theme
                                            .colorScheme.surfaceContainerHighest
                                        : const Color(0xFFF1F5F9),
                                    iconColor: theme.colorScheme.onSurface,
                                    onTap: () =>
                                        showWalletMyCardsSheet(context, ref),
                                  ),
                                  _WalletActionTile(
                                    label: 'Transactions',
                                    icon: Icons.receipt_outlined,
                                    bgColor: isDark
                                        ? theme
                                            .colorScheme.surfaceContainerHighest
                                        : const Color(0xFFF1F5F9),
                                    iconColor: theme.colorScheme.onSurface,
                                    onTap: () {
                                      setState(() => _txFilter = 'all');
                                      _tabCtrl.animateTo(0);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _TabHeaderDelegate(
                        backgroundColor: theme.scaffoldBackgroundColor,
                        child: TabBar(
                          controller: _tabCtrl,
                          isScrollable: true,
                          tabs: [
                            const Tab(text: 'Transactions'),
                            Tab(
                              text: pendingIncomingCount > 0
                                  ? 'Requests ($pendingIncomingCount)'
                                  : 'Requests',
                            ),
                            const Tab(text: 'Deposits'),
                            const Tab(text: 'Withdrawals'),
                          ],
                        ),
                      ),
                    ),
                  ],
                  body: TabBarView(
                    controller: _tabCtrl,
                    children: [
                      // 1. Immutable Ledger with Type Filter Chips
                      txAsync.when(
                        loading: () => const LoadingView(),
                        error: (e, _) => ErrorStateView(message: e.toString()),
                        data: (allTxs) {
                          final txs = _filterTransactions(allTxs);
                          return Column(
                            children: [
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.fromLTRB(
                                    16, 10, 16, 4),
                                child: Row(
                                  children: [
                                    for (final chip in const [
                                      ('all', 'All'),
                                      ('deposit', 'Top Up'),
                                      ('order_payment', 'Orders'),
                                      ('transfer', 'Transfers'),
                                      ('refund', 'Refunds'),
                                      ('voucher', 'E-Vouchers'),
                                    ])
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(chip.$2),
                                          selected: _txFilter == chip.$1,
                                          onSelected: (_) => setState(
                                            () => _txFilter = chip.$1,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: txs.isEmpty
                                    ? const EmptyStateView(
                                        icon: Icons.receipt_long_outlined,
                                        title: 'No Transactions Found',
                                        subtitle:
                                            'Top up, transfer, buy e-vouchers, or pay an order to see activity here.',
                                      )
                                    : ListView.separated(
                                        padding: const EdgeInsets.all(16),
                                        itemCount: txs.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(height: 8),
                                        itemBuilder: (_, i) {
                                          final tx = txs[i];
                                          return Card(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.all(14),
                                              child: Row(
                                                children: [
                                                  CircleAvatar(
                                                    backgroundColor: (tx.isCredit
                                                            ? AppTheme
                                                                .successColor
                                                            : AppTheme
                                                                .accentColor)
                                                        .withValues(
                                                            alpha: 0.14),
                                                    child: Icon(
                                                      tx.isCredit
                                                          ? Icons
                                                              .south_west_rounded
                                                          : Icons
                                                              .north_east_rounded,
                                                      color: tx.isCredit
                                                          ? AppTheme
                                                              .successColor
                                                          : AppTheme
                                                              .accentColor,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          tx.title,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            height: 2),
                                                        Text(
                                                          '${tx.txType.replaceAll('_', ' ').toUpperCase()} • Bal: ${AppFormatters.displayMoney(tx.balanceAfter, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                        Text(
                                                          AppFormatters
                                                              .dateTime(
                                                                  tx.createdAt),
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    '${tx.isCredit ? '+' : '-'}${AppFormatters.displayMoney(tx.amount.abs(), currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 14,
                                                      color: tx.isCredit
                                                          ? AppTheme
                                                              .successColor
                                                          : AppTheme
                                                              .dangerColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                              ),
                            ],
                          );
                        },
                      ),

                      // 2. Money Requests (Incoming & Outgoing)
                      requestsAsync.when(
                        loading: () => const LoadingView(),
                        error: (e, _) => ErrorStateView(message: e.toString()),
                        data: (reqs) {
                          if (reqs.isEmpty) {
                            return EmptyStateView(
                              icon: Icons.monetization_on_outlined,
                              title: 'No Money Requests',
                              subtitle:
                                  'Tap Request above to ask a friend to send money to your Aura Wallet.',
                              actionLabel: 'Request Money',
                              onAction: () => showWalletRequestDialog(
                                context,
                                ref,
                                profile: profile,
                                onCompleted: _refreshAll,
                              ),
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: reqs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final r = reqs[i];
                              final isIncoming = r.payerId == uid;
                              final peerLabel = isIncoming
                                  ? (r.requesterName ??
                                      r.requesterEmail ??
                                      'Sender')
                                  : (r.payerName ??
                                      r.payerEmail ??
                                      'Recipient');
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              isIncoming
                                                  ? 'Request from $peerLabel'
                                                  : 'Requested from $peerLabel',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          StatusBadge(status: r.status),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${AppFormatters.displayMoney(r.amountUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}'
                                        '${r.note != null ? ' • ${r.note}' : ''}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      if (r.isPending) ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            if (isIncoming) ...[
                                              FilledButton(
                                                onPressed: !wallet.hasPin
                                                    ? () => _openPinDialog(wallet)
                                                    : () async {
                                                        final pin =
                                                            await showWalletPinVerifyPopup(
                                                          context,
                                                          amountLabel:
                                                              AppFormatters
                                                                  .displayMoney(
                                                            r.amountUsd,
                                                            currencyCode:
                                                                currencyCode,
                                                            khrRate: settings
                                                                .usdToKhrRate,
                                                          ),
                                                          balanceLabel:
                                                              AppFormatters
                                                                  .displayMoney(
                                                            wallet.balance,
                                                            currencyCode:
                                                                currencyCode,
                                                            khrRate: settings
                                                                .usdToKhrRate,
                                                          ),
                                                        );
                                                        if (pin == null ||
                                                            !mounted) {
                                                          return;
                                                        }
                                                        try {
                                                          await ref
                                                              .read(
                                                                  walletRepositoryProvider)
                                                              .respondMoneyRequest(
                                                                requestId: r.id,
                                                                action: 'pay',
                                                                pin: pin,
                                                              );
                                                          _refreshAll();
                                                          if (mounted) {
                                                            AppSnackbars
                                                                .showSuccess(
                                                              this.context,
                                                              'Paid money request!',
                                                            );
                                                          }
                                                        } catch (e) {
                                                          if (mounted) {
                                                            AppSnackbars
                                                                .showError(
                                                              this.context,
                                                              e,
                                                            );
                                                          }
                                                        }
                                                      },
                                                child: const Text('Pay'),
                                              ),
                                              const SizedBox(width: 8),
                                              OutlinedButton(
                                                onPressed: () async {
                                                  await ref
                                                      .read(
                                                          walletRepositoryProvider)
                                                      .respondMoneyRequest(
                                                        requestId: r.id,
                                                        action: 'decline',
                                                      );
                                                  _refreshAll();
                                                },
                                                child: const Text('Decline'),
                                              ),
                                            ] else
                                              OutlinedButton(
                                                onPressed: () async {
                                                  await ref
                                                      .read(
                                                          walletRepositoryProvider)
                                                      .respondMoneyRequest(
                                                        requestId: r.id,
                                                        action: 'cancel',
                                                      );
                                                  _refreshAll();
                                                },
                                                child:
                                                    const Text('Cancel Request'),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),

                      // 3. Deposits
                      depositsAsync.when(
                        loading: () => const LoadingView(),
                        error: (e, _) => ErrorStateView(message: e.toString()),
                        data: (deps) {
                          if (deps.isEmpty) {
                            return const EmptyStateView(
                              icon: Icons.add_card_outlined,
                              title: 'No Deposits Yet',
                              subtitle:
                                  'Tap Top up above to deposit via Bakong KHQR or Bank Transfer.',
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: deps.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final d = deps[i];
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${AppFormatters.currency(d.amountUsd)} • ${d.method.replaceAll('_', ' ').toUpperCase()}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${d.payAmount} ${d.payCurrency} • ${AppFormatters.dateTime(d.createdAt)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      StatusBadge(status: d.status),
                                      if (d.method == 'bakong_khqr' &&
                                          (d.status == 'pending' ||
                                              d.status ==
                                                  'awaiting_verification'))
                                        IconButton(
                                          tooltip: 'Open QR & Verify',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              _openDepositKhqrVerifyModal(d),
                                          icon: const Icon(Icons.qr_code_2),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),

                      // 4. Withdrawals
                      withdrawalsAsync.when(
                        loading: () => const LoadingView(),
                        error: (e, _) => ErrorStateView(message: e.toString()),
                        data: (wds) {
                          if (wds.isEmpty) {
                            return const EmptyStateView(
                              icon: Icons.outbox_outlined,
                              title: 'No Withdrawals Yet',
                              subtitle:
                                  'PIN-authorized withdrawals appear here with admin review status.',
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: wds.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final w = wds[i];
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${AppFormatters.currency(w.amountUsd)} → ${w.destinationType} (${w.destinationAccount})',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${w.destinationName}${w.adminNote != null ? '\nNote: ${w.adminNote}' : ''}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      StatusBadge(status: w.status),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WalletActionTile extends StatelessWidget {
  const _WalletActionTile({
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.iconColor,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final Color bgColor;
  final Color iconColor;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            children: [
              Badge.count(
                count: badgeCount,
                isLabelVisible: badgeCount > 0,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _TabHeaderDelegate({
    required this.child,
    required this.backgroundColor,
  });

  final PreferredSizeWidget child;
  final Color backgroundColor;

  @override
  double get minExtent => child.preferredSize.height;

  @override
  double get maxExtent => child.preferredSize.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: backgroundColor, child: child);
  }

  @override
  bool shouldRebuild(covariant _TabHeaderDelegate oldDelegate) =>
      child != oldDelegate.child ||
      backgroundColor != oldDelegate.backgroundColor;
}

class _DepositKhqrDialog extends ConsumerStatefulWidget {
  const _DepositKhqrDialog({
    required this.deposit,
    required this.onSettled,
  });

  final WalletDepositModel deposit;
  final VoidCallback onSettled;

  @override
  ConsumerState<_DepositKhqrDialog> createState() => _DepositKhqrDialogState();
}

class _DepositKhqrDialogState extends ConsumerState<_DepositKhqrDialog> {
  bool _verifying = false;
  String? _statusMsg;

  Future<void> _verify() async {
    setState(() => _verifying = true);
    try {
      final res = await ref
          .read(paymentServiceProvider)
          .verifyDepositServerSide(widget.deposit.id);
      if (!mounted) return;
      setState(() => _statusMsg = res.message);
      if (res.status == 'completed' || res.alreadyPaid) {
        widget.onSettled();
        Navigator.pop(context);
        AppSnackbars.showSuccess(
          context,
          'Deposit verified! Aura Wallet credited.',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deposit;
    return AlertDialog(
      title: const Text('Scan KHQR to Top Up Wallet'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${d.payAmount} ${d.payCurrency}',
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              if (d.qrPayload != null && d.qrPayload!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: QrImageView(data: d.qrPayload!, size: 210),
                ),
              if (d.md5Hash != null) ...[
                const SizedBox(height: 8),
                Text(
                  'MD5: ${d.md5Hash}',
                  style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace'),
                ),
              ],
              if (_statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(_statusMsg!, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _verifying ? null : _verify,
          child: Text(_verifying ? 'Checking...' : 'Verify Deposit'),
        ),
      ],
    );
  }
}

class _WalletGlassPill extends StatelessWidget {
  const _WalletGlassPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
