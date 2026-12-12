import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/genz_backgrounds.dart';
import '../../shared/widgets/smart_back_button.dart';

class RewardsHubScreen extends ConsumerStatefulWidget {
  const RewardsHubScreen({super.key});

  @override
  ConsumerState<RewardsHubScreen> createState() => _RewardsHubScreenState();
}

class _RewardsHubScreenState extends ConsumerState<RewardsHubScreen> {
  bool _claimingWelcome = false;
  bool _claimingCheckin = false;
  String? _claimingCampaignId;

  Future<void> _claimDailyCheckin() async {
    setState(() => _claimingCheckin = true);
    try {
      final res = await ref.read(coinRepositoryProvider).claimDailyCheckin();
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Day ${res.streak} check-in! +${res.coinsAwarded} Coins (Balance: ${res.coinBalance})',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _claimingCheckin = false);
    }
  }

  Future<void> _claimWelcome() async {
    setState(() => _claimingWelcome = true);
    try {
      final res = await ref.read(coinRepositoryProvider).claimWelcomeCoins();
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Claimed +${res.coinsAwarded} Free Aura Coins! Balance: ${res.coinBalance}',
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
    final couponsAsync = ref.watch(activeCouponsProvider);
    final txAsync = ref.watch(myCoinTransactionsProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final theme = Theme.of(context);

    final balance = profile?.coinBalance ?? 0;
    final balanceUsd =
        AppFormatters.coinsToUsd(balance, coinsPerUsd: settings.coinsPerUsd);
    final showWelcome = uid != null &&
        settings.welcomeBonusEnabled &&
        settings.welcomeBonusCoins > 0 &&
        profile != null &&
        !profile.welcomeCoinClaimed;

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text(
          'Aura Rewards & Vouchers',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: const [
          Center(child: CurrencyTogglePill(compact: true)),
          SizedBox(width: 12),
        ],
      ),
      body: GenZAnimatedBackdrop(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(activeCoinCampaignsProvider);
            ref.invalidate(myCoinClaimsProvider);
            ref.invalidate(activeCouponsProvider);
            ref.invalidate(myCoinTransactionsProvider);
            ref.invalidate(currentProfileProvider);
          },
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AnimatedEntrance(
                    child: GenZHeroArtwork(
                      assetPath: 'assets/images/genz_rewards_drops.jpg',
                      badgeText: 'COINS • VOUCHERS • DROPS',
                      title: uid == null
                          ? 'Unlock Free Aura Coins'
                          : '$balance Aura Coins',
                      subtitle: uid == null
                          ? 'Sign in or create an account to claim welcome gifts & festival coin drops.'
                          : 'Worth ${AppFormatters.displayMoney(balanceUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} • Spend on any product at checkout!',
                      height: 192,
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (uid == null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.card_giftcard_rounded,
                                color: AppTheme.accentColor, size: 28),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Sign in to claim +${settings.welcomeBonusCoins} Welcome Coins',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Collect coins & drop gifts today',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.accentColor,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14),
                                minimumSize: const Size(0, 38),
                              ),
                              onPressed: () => context.push('/login'),
                              child: const Text('Sign In'),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (uid != null && profile != null) ...[
                    AnimatedEntrance(
                      delayMs: 35,
                      child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_month_rounded,
                                    color: AppTheme.accentColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Daily Check-In Streak (${profile.checkinStreak}d)',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: profile.hasCheckedInToday
                                          ? Colors.grey.shade400
                                          : AppTheme.accentColor,
                                    ),
                                    onPressed: profile.hasCheckedInToday ||
                                            _claimingCheckin
                                        ? null
                                        : _claimDailyCheckin,
                                    icon: Icon(
                                      profile.hasCheckedInToday
                                          ? Icons.check_circle_outline
                                          : Icons.monetization_on_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      profile.hasCheckedInToday
                                          ? 'Checked In'
                                          : _claimingCheckin
                                              ? 'Claiming...'
                                              : 'Check In',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: List.generate(7, (i) {
                                  final day = i + 1;
                                  final reward = 10 + i * 5;
                                  final completedDays = profile.checkinStreak == 0
                                      ? 0
                                      : ((profile.checkinStreak - 1) % 7) + 1;
                                  final done =
                                      profile.checkinStreak > 0 && day <= completedDays;
                                  return Expanded(
                                    child: Container(
                                      margin: EdgeInsets.only(right: i == 6 ? 0 : 4),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      decoration: BoxDecoration(
                                        color: done
                                            ? AppTheme.accentColor
                                                .withValues(alpha: 0.14)
                                            : theme.colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: done
                                              ? AppTheme.accentColor
                                              : Colors.transparent,
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            'D$day',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: done
                                                  ? AppTheme.accentColor
                                                  : null,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '+$reward',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w900,
                                              color: done
                                                  ? AppTheme.accentColor
                                                  : Colors.amber.shade700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Earn extra coins automatically: +2% Coin Cashback on delivered orders & +25 Coins per Verified Review.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (showWelcome) ...[
                    AnimatedEntrance(
                      delayMs: 50,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: AppTheme.goldGradient,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.celebration_rounded,
                                color: Color(0xFF78350F), size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    settings.welcomeBonusTitle,
                                    style: const TextStyle(
                                      color: Color(0xFF451A03),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    '+${settings.welcomeBonusCoins} Free Welcome Coins waiting for you!',
                                    style: const TextStyle(
                                      color: Color(0xFF78350F),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF451A03),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _claimingWelcome ? null : _claimWelcome,
                              child: Text(_claimingWelcome ? '...' : 'Claim'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  Text(
                    'Festival & Anniversary Coin Drops',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  campaignsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Error: $e'),
                    data: (campaigns) {
                      if (campaigns.isEmpty) {
                        return const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                                'No active festival drops right now. Check back on holidays & anniversaries!'),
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
                                        backgroundColor: AppTheme.coinGold
                                            .withValues(alpha: 0.16),
                                        child: const Icon(
                                          Icons.auto_awesome,
                                          size: 18,
                                          color: AppTheme.coinGoldDark,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              c.title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                              ),
                                            ),
                                            Text(
                                              '+${c.coinAmount} Free Coins',
                                              style: const TextStyle(
                                                color: AppTheme.accentColor,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      uid == null
                                          ? TextButton(
                                              onPressed: () =>
                                                  context.push('/login'),
                                              child: const Text('Sign In'),
                                            )
                                          : claimed
                                              ? const Chip(
                                                  label: Text('Claimed'),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                )
                                              : FilledButton(
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        AppTheme.accentColor,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 14),
                                                    minimumSize:
                                                        const Size(0, 36),
                                                  ),
                                                  onPressed: busy
                                                      ? null
                                                      : () =>
                                                          _claimCampaign(c),
                                                  child: Text(
                                                      busy ? '...' : 'Claim'),
                                                ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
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

                  const SizedBox(height: 16),
                  Text(
                    'Collectible Promo Vouchers',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  couponsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (coupons) {
                      if (coupons.isEmpty) {
                        return const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No active promo coupons right now.'),
                          ),
                        );
                      }
                      return Column(
                        children: coupons.map((c) {
                          final valueLabel = c.discountType == 'percent'
                              ? '${c.discountValue.toStringAsFixed(0)}% OFF'
                              : '${AppFormatters.displayMoney(c.discountValue, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} OFF';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      gradient: AppTheme.commerceGradient,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      valueLabel,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.code,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 15,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${c.description} • Min ${AppFormatters.displayMoney(c.minOrderAmount, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                      minimumSize: const Size(0, 36),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () async {
                                      await Clipboard.setData(
                                          ClipboardData(text: c.code));
                                      if (context.mounted) {
                                        AppSnackbars.showSuccess(
                                          context,
                                          'Copied voucher code ${c.code}!',
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.copy, size: 14),
                                    label: const Text('Copy'),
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
                    const SizedBox(height: 16),
                    Text(
                      'Coin Activity Ledger',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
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
                              child: Text('No coin transactions yet.'),
                            ),
                          );
                        }
                        return Card(
                          child: Column(
                            children: txs.map((tx) {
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
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                subtitle:
                                    Text(AppFormatters.dateTime(tx.createdAt)),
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
            ),
          ),
        ),
      ),
    );
  }
}
