import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import 'app_feedback.dart';

/// Opens the Aura Coins Wallet & Festival Drops bottom sheet.
Future<void> showCoinWalletSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _CoinWalletSheet(),
  );
}

class _CoinWalletSheet extends ConsumerStatefulWidget {
  const _CoinWalletSheet();

  @override
  ConsumerState<_CoinWalletSheet> createState() => _CoinWalletSheetState();
}

class _CoinWalletSheetState extends ConsumerState<_CoinWalletSheet> {
  bool _claimingWelcome = false;
  String? _claimingCampaignId;

  Future<void> _claimWelcome() async {
    setState(() => _claimingWelcome = true);
    try {
      final res = await ref.read(coinRepositoryProvider).claimWelcomeCoins();
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Claimed +${res.coinsAwarded} Aura Coins! Balance: ${res.coinBalance}',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _claimingWelcome = false);
    }
  }

  Future<void> _claimCampaign(CoinCampaignModel campaign) async {
    setState(() => _claimingCampaignId = campaign.id);
    try {
      final res =
          await ref.read(coinRepositoryProvider).claimCampaign(campaign.id);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinClaimsProvider);
      ref.invalidate(activeCoinCampaignsProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Claimed +${res.coinsAwarded} Coins from "${campaign.title}"!',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _claimingCampaignId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final campaignsAsync = ref.watch(activeCoinCampaignsProvider);
    final claimedIds = ref.watch(claimedCampaignIdsProvider);
    final txAsync = ref.watch(myCoinTransactionsProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final theme = Theme.of(context);

    final balance = profile?.coinBalance ?? 0;
    final valueUsd =
        AppFormatters.coinsToUsd(balance, coinsPerUsd: settings.coinsPerUsd);
    final showWelcome = uid != null &&
        settings.welcomeBonusEnabled &&
        settings.welcomeBonusCoins > 0 &&
        profile != null &&
        !profile.welcomeCoinClaimed;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      minChildSize: 0.5,
      builder: (context, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.monetization_on_rounded,
                  color: AppTheme.coinGold, size: 28),
              const SizedBox(width: 8),
              Text(
                'Aura Coins & Rewards',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Balance Hero Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppTheme.goldGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.coinGold.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'YOUR COIN BALANCE',
                  style: TextStyle(
                    color: Color(0xFF78350F),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$balance',
                      style: const TextStyle(
                        color: Color(0xFF451A03),
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Coins',
                        style: TextStyle(
                          color: Color(0xFF78350F),
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '≈ ${AppFormatters.displayMoney(valueUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF78350F),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Rate: ${settings.coinsPerUsd} Coins = \$1.00 (${AppFormatters.currencyKhr(1, rate: settings.usdToKhrRate)}). Spend coins on any order at checkout!',
                  style: const TextStyle(
                    color: Color(0xFF78350F),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          if (uid == null) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard, color: AppTheme.accentColor),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        settings.welcomeBonusEnabled
                            ? 'Sign up or Sign in to Claim +${settings.welcomeBonusCoins} Free Coins!'
                            : 'Sign in to view & spend Aura Coins',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: const Size(0, 38),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        context.push('/login');
                      },
                      child: const Text('Sign In'),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (showWelcome) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppTheme.commerceGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.celebration_rounded,
                      color: Colors.white, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.welcomeBonusTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          'First-login gift: +${settings.welcomeBonusCoins} Free Coins',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.accentColor,
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: _claimingWelcome ? null : _claimWelcome,
                    child: Text(_claimingWelcome ? 'Claiming...' : 'Claim'),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Text(
            'Festival & Anniversary Coin Drops',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          campaignsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Error loading coin drops: $e'),
            data: (campaigns) {
              if (campaigns.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No active festival coin drops right now. Check back soon!'),
                  ),
                );
              }
              return Column(
                children: campaigns.map((c) {
                  final claimed = claimedIds.contains(c.id);
                  final busy = _claimingCampaignId == c.id;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor:
                                    AppTheme.coinGold.withValues(alpha: 0.16),
                                child: const Icon(
                                  Icons.auto_awesome,
                                  size: 18,
                                  color: AppTheme.coinGoldDark,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    Text(
                                      '+${c.coinAmount} Coins',
                                      style: const TextStyle(
                                        color: AppTheme.accentColor,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              uid == null
                                  ? TextButton(
                                      onPressed: () {
                                        Navigator.pop(context);
                                        context.push('/login');
                                      },
                                      child: const Text('Sign In'),
                                    )
                                  : claimed
                                      ? const Chip(
                                          label: Text('Claimed'),
                                          visualDensity: VisualDensity.compact,
                                        )
                                      : FilledButton(
                                          onPressed: busy
                                              ? null
                                              : () => _claimCampaign(c),
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                AppTheme.accentColor,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14),
                                            minimumSize: const Size(0, 36),
                                          ),
                                          child: Text(busy ? '...' : 'Claim'),
                                        ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.description.isNotEmpty
                                ? c.description
                                : c.badgeText,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),

          if (uid != null) ...[
            const SizedBox(height: 18),
            Text(
              'Recent Coin Activity',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            txAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (txs) {
                if (txs.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No coin history yet. Claim your bonus above!'),
                    ),
                  );
                }
                return Card(
                  child: Column(
                    children: txs.take(12).map((tx) {
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          tx.isCredit
                              ? Icons.add_circle_outline
                              : Icons.remove_circle_outline,
                          color: tx.isCredit
                              ? AppTheme.successColor
                              : AppTheme.dangerColor,
                        ),
                        title: Text(
                          tx.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(AppFormatters.dateTime(tx.createdAt)),
                        trailing: Text(
                          '${tx.isCredit ? '+' : ''}${tx.amount}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: tx.isCredit
                                ? AppTheme.successColor
                                : AppTheme.dangerColor,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
