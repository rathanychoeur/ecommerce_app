import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import 'coin_wallet_sheet.dart';

/// Compact USD <-> KHR Currency Switcher pill synced across the entire app.
class CurrencyTogglePill extends ConsumerWidget {
  const CurrencyTogglePill({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final isKhr = code == 'KHR';

    return Tooltip(
      message:
          'Switch Currency (\$1 = ${AppFormatters.currencyKhr(1, rate: settings.usdToKhrRate)})',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => ref.read(currencyCodeProvider.notifier).toggle(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 11,
            vertical: compact ? 4.5 : 5.5,
          ),
          decoration: BoxDecoration(
            color: isKhr
                ? AppTheme.accentColor.withValues(alpha: 0.16)
                : (Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1E293B)
                    : AppTheme.primarySeed.withValues(alpha: 0.1)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isKhr
                  ? AppTheme.accentColor.withValues(alpha: 0.45)
                  : (Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF60A5FA).withValues(alpha: 0.45)
                      : AppTheme.primarySeed.withValues(alpha: 0.25)),
            ),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Row(
              key: ValueKey('$code-$compact'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.currency_exchange_rounded,
                  size: compact ? 13 : 14,
                  color: isKhr
                      ? AppTheme.accentColor
                      : (Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF93C5FD)
                          : AppTheme.primarySeed),
                ),
                const SizedBox(width: 4),
                Text(
                  compact
                      ? (isKhr ? 'KHR' : 'USD')
                      : (isKhr ? 'KHR ៛' : 'USD \$'),
                  style: TextStyle(
                    fontSize: compact ? 11 : 11.5,
                    fontWeight: FontWeight.w800,
                    color: isKhr
                        ? AppTheme.accentColor
                        : (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF93C5FD)
                            : AppTheme.primarySeed),
                    height: 1.1,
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

/// Interactive Aura Coins pill displaying balance + unclaimed reward indicator.
class CoinWalletPill extends ConsumerWidget {
  const CoinWalletPill({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUserIdProvider);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final campaigns =
        ref.watch(activeCoinCampaignsProvider).asData?.value ?? const [];
    final claimedIds = ref.watch(claimedCampaignIdsProvider);

    final hasWelcomeToClaim = uid != null &&
        settings.welcomeBonusEnabled &&
        settings.welcomeBonusCoins > 0 &&
        profile != null &&
        !profile.welcomeCoinClaimed;
    final unclaimedDrops =
        campaigns.where((c) => !claimedIds.contains(c.id)).length;
    final hasClaimable = hasWelcomeToClaim || unclaimedDrops > 0 ||
        (uid == null && (settings.welcomeBonusEnabled || campaigns.isNotEmpty));
    final balance = profile?.coinBalance ?? 0;

    return Tooltip(
      message: 'Aura Coins & Rewards Wallet',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => showCoinWalletSheet(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 10,
                vertical: compact ? 4.5 : 5,
              ),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                ),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: AppTheme.coinGold.withValues(alpha: 0.65),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.monetization_on_rounded,
                    size: compact ? 14 : 16,
                    color: AppTheme.coinGoldDark,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    uid == null
                        ? (compact ? 'Free' : 'Free Coins')
                        : '$balance',
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF78350F),
                      height: 1.1,
                    ),
                  ),
                  if (hasClaimable && !compact) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppTheme.accentColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'CLAIM',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (hasClaimable && compact)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppTheme.accentColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
