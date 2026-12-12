import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/coin_models.dart';
import '../../../models/profile.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/customer_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminCoinsTab extends ConsumerStatefulWidget {
  const AdminCoinsTab({super.key});

  @override
  ConsumerState<AdminCoinsTab> createState() => _AdminCoinsTabState();
}

class _AdminCoinsTabState extends ConsumerState<AdminCoinsTab> {
  final _rateCtrl = TextEditingController();
  final _coinsPerUsdCtrl = TextEditingController();
  final _welcomeCoinsCtrl = TextEditingController();
  final _welcomeTitleCtrl = TextEditingController();
  bool _welcomeEnabled = true;
  bool _settingsLoaded = false;
  bool _savingSettings = false;

  void _syncControllers(StoreSettingsModel s) {
    if (_settingsLoaded) return;
    _settingsLoaded = true;
    _rateCtrl.text = s.usdToKhrRate.toStringAsFixed(0);
    _coinsPerUsdCtrl.text = s.coinsPerUsd.toString();
    _welcomeCoinsCtrl.text = s.welcomeBonusCoins.toString();
    _welcomeTitleCtrl.text = s.welcomeBonusTitle;
    _welcomeEnabled = s.welcomeBonusEnabled;
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _coinsPerUsdCtrl.dispose();
    _welcomeCoinsCtrl.dispose();
    _welcomeTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 4100;
    final perUsd = int.tryParse(_coinsPerUsdCtrl.text.trim()) ?? 100;
    final welcomeCoins = int.tryParse(_welcomeCoinsCtrl.text.trim()) ?? 500;
    setState(() => _savingSettings = true);
    try {
      await ref.read(adminRepositoryProvider).updateStoreSettings(
            usdToKhrRate: rate,
            coinsPerUsd: perUsd,
            welcomeBonusEnabled: _welcomeEnabled,
            welcomeBonusCoins: welcomeCoins,
            welcomeBonusTitle: _welcomeTitleCtrl.text,
          );
      ref.invalidate(adminStoreSettingsProvider);
      ref.invalidate(storeSettingsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Currency exchange rate & coin settings saved!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _openCampaignDialog(
    BuildContext parentCtx, {
    CoinCampaignModel? existing,
    String? presetTitle,
    String? presetType,
    String? presetBadge,
    int? presetCoins,
  }) async {
    final titleCtrl = TextEditingController(
      text: existing?.title ?? presetTitle ?? '',
    );
    final descCtrl = TextEditingController(
      text: existing?.description ??
          'Celebration gift! Claim free Aura Coins and redeem at checkout.',
    );
    final amountCtrl = TextEditingController(
      text: (existing?.coinAmount ?? presetCoins ?? 300).toString(),
    );
    final badgeCtrl = TextEditingController(
      text: existing?.badgeText ?? presetBadge ?? 'FESTIVAL DROP',
    );
    final maxClaimsCtrl = TextEditingController(
      text: existing?.maxClaims?.toString() ?? '',
    );
    String type = existing?.campaignType ?? presetType ?? 'festival';
    bool isActive = existing?.isActive ?? true;

    final saved = await showDialog<bool>(
      context: parentCtx,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? 'New Festival / Anniversary Coin Drop'
              : 'Edit Coin Drop'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Campaign Title'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amountCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Free Coins'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: type,
                          decoration: const InputDecoration(labelText: 'Type'),
                          items: const [
                            DropdownMenuItem(
                                value: 'anniversary', child: Text('Anniversary')),
                            DropdownMenuItem(
                                value: 'festival', child: Text('Festival')),
                            DropdownMenuItem(
                                value: 'flash', child: Text('Flash Drop')),
                            DropdownMenuItem(
                                value: 'reward', child: Text('Reward')),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => type = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: badgeCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Badge Label'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxClaimsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Max Claims (optional)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active (Visible for Users to Claim)'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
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
                final coins = int.tryParse(amountCtrl.text.trim()) ?? 0;
                if (titleCtrl.text.trim().isEmpty || coins <= 0) {
                  AppSnackbars.showError(
                    ctx,
                    'Enter a title and coin amount > 0.',
                  );
                  return;
                }
                try {
                  await ref.read(adminRepositoryProvider).upsertCoinCampaign(
                        id: existing?.id,
                        title: titleCtrl.text,
                        description: descCtrl.text,
                        campaignType: type,
                        coinAmount: coins,
                        badgeText: badgeCtrl.text,
                        maxClaims: int.tryParse(maxClaimsCtrl.text.trim()),
                        isActive: isActive,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Campaign'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminCoinCampaignsProvider);
      ref.invalidate(activeCoinCampaignsProvider);
      if (mounted) AppSnackbars.showSuccess(context, 'Coin campaign saved!');
    }
  }

  Future<void> _broadcastDropDialog(BuildContext parentCtx) async {
    final titleCtrl = TextEditingController(
      text: 'AuraStore Celebration Free Coin Gift',
    );
    final coinsCtrl = TextEditingController(text: '250');

    final sent = await showDialog<int>(
      context: parentCtx,
      builder: (ctx) => AlertDialog(
        title: const Text('Instant Free Coin Drop to All Users'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Immediately credits coins and sends a notification to every active customer.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration:
                    const InputDecoration(labelText: 'Festival / Drop Reason'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: coinsCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Coins per User'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentColor),
            onPressed: () async {
              final c = int.tryParse(coinsCtrl.text.trim()) ?? 0;
              if (c <= 0) {
                AppSnackbars.showError(ctx, 'Enter a positive coin amount.');
                return;
              }
              try {
                final count =
                    await ref.read(adminRepositoryProvider).dropCoinsToAllUsers(
                          coins: c,
                          title: titleCtrl.text,
                        );
                if (ctx.mounted) Navigator.pop(ctx, count);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            icon: const Icon(Icons.celebration),
            label: const Text('Drop Coins Now'),
          ),
        ],
      ),
    );

    if (sent != null) {
      ref.invalidate(adminCustomersProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Dropped coins directly to $sent active user(s)!',
        );
      }
    }
  }

  Future<void> _grantSingleCustomerDialog(
    BuildContext parentCtx,
    Profile customer,
  ) async {
    final coinsCtrl = TextEditingController(text: '100');
    final reasonCtrl = TextEditingController(text: 'VIP / Customer Coin Bonus');

    final saved = await showDialog<bool>(
      context: parentCtx,
      builder: (ctx) => AlertDialog(
        title: Text('Adjust Coins for ${customer.fullName}'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Current balance: ${customer.coinBalance} Coins'),
              const SizedBox(height: 10),
              TextField(
                controller: coinsCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true),
                decoration: const InputDecoration(
                  labelText: 'Coins (+ to add, - to deduct)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Reason'),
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
              final amount = int.tryParse(coinsCtrl.text.trim()) ?? 0;
              if (amount == 0) {
                AppSnackbars.showError(ctx, 'Enter a non-zero coin amount.');
                return;
              }
              try {
                await ref.read(adminRepositoryProvider).grantUserCoins(
                      userId: customer.id,
                      coins: amount,
                      reason: reasonCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (saved == true) {
      ref.invalidate(adminCustomersProvider);
      if (mounted) AppSnackbars.showSuccess(context, 'Customer coins updated!');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(adminStoreSettingsProvider);
    final campaignsAsync = ref.watch(adminCoinCampaignsProvider);
    final customersAsync = ref.watch(adminCustomersProvider);

    return settingsAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(message: e.toString()),
      data: (settings) {
        _syncControllers(settings);
        return SingleChildScrollView(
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aura Coins, Festival Drops & Currency Exchange',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const Text(
                        'Control welcome bonus coins, USD ↔ KHR rate, and drop free coins for festivals/anniversaries.',
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.coinGoldDark,
                        ),
                        onPressed: () => _broadcastDropDialog(context),
                        icon: const Icon(Icons.celebration_rounded),
                        label: const Text('Instant Drop to All Users'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _openCampaignDialog(context),
                        icon: const Icon(Icons.add),
                        label: const Text('New Coin Drop'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 1. Exchange Rate & Welcome Bonus Settings
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Currency Exchange & Welcome Bonus Rules',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 14,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 220,
                            child: TextField(
                              controller: _rateCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                labelText: '1 USD = ? KHR (Riel)',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: TextField(
                              controller: _coinsPerUsdCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Coins per \$1.00 USD',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: TextField(
                              controller: _welcomeCoinsCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'First Login Welcome Coins',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 320,
                            child: TextField(
                              controller: _welcomeTitleCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Welcome Banner Title',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                            'Enable Free Coins on First Login / Sign Up'),
                        value: _welcomeEnabled,
                        onChanged: (v) => setState(() => _welcomeEnabled = v),
                      ),
                      const SizedBox(height: 6),
                      FilledButton.icon(
                        onPressed: _savingSettings ? null : _saveSettings,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(
                            _savingSettings ? 'Saving...' : 'Save Settings'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Quick Festival Presets + Campaigns List
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.cake_outlined, size: 16),
                    label: const Text('+ Anniversary Drop (500)'),
                    onPressed: () => _openCampaignDialog(
                      context,
                      presetTitle: 'Store Anniversary Celebration',
                      presetType: 'anniversary',
                      presetBadge: 'ANNIVERSARY',
                      presetCoins: 500,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.celebration_outlined, size: 16),
                    label: const Text('+ Khmer New Year (300)'),
                    onPressed: () => _openCampaignDialog(
                      context,
                      presetTitle: 'Khmer New Year Gift Drop',
                      presetType: 'festival',
                      presetBadge: 'KHMER NEW YEAR',
                      presetCoins: 300,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.bolt_outlined, size: 16),
                    label: const Text('+ Flash Bonus (150)'),
                    onPressed: () => _openCampaignDialog(
                      context,
                      presetTitle: 'Weekend Flash Coin Drop',
                      presetType: 'flash',
                      presetBadge: 'FLASH DROP',
                      presetCoins: 150,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              campaignsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Error: $e'),
                data: (campaigns) => Card(
                  child: campaigns.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('No coin campaigns yet.'),
                        )
                      : Column(
                          children: campaigns.map((c) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppTheme.coinGold
                                        .withValues(alpha: 0.16),
                                    child: const Icon(
                                      Icons.monetization_on_rounded,
                                      color: AppTheme.coinGoldDark,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${c.title} (+${c.coinAmount} Coins)',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${c.campaignType.toUpperCase()} • ${c.badgeText} • Claimed: ${c.claimedCount}${c.maxClaims != null ? '/${c.maxClaims}' : ''}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusBadge(
                                      status:
                                          c.isActive ? 'active' : 'inactive'),
                                  IconButton(
                                    onPressed: () => _openCampaignDialog(
                                      context,
                                      existing: c,
                                    ),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .deleteCoinCampaign(c.id);
                                      ref.invalidate(adminCoinCampaignsProvider);
                                      ref.invalidate(
                                          activeCoinCampaignsProvider);
                                    },
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.redAccent),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                ),
              ),
              const SizedBox(height: 18),

              // 3. Direct Customer Coin Wallet Management
              const Text(
                'Customer Coin Balances (Click to Adjust / Gift)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              customersAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Error: $e'),
                data: (customers) => Card(
                  child: Column(
                    children: customers.map((cust) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              child: Text(
                                cust.fullName.isNotEmpty
                                    ? cust.fullName[0].toUpperCase()
                                    : 'U',
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cust.fullName.isEmpty
                                        ? cust.email
                                        : cust.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    cust.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10),
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () =>
                                  _grantSingleCustomerDialog(context, cust),
                              icon: const Icon(Icons.monetization_on_outlined,
                                  size: 15),
                              label: Text('${cust.coinBalance} Coins'),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
