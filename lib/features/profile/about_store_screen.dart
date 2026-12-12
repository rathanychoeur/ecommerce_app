import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/catalog_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/genz_backgrounds.dart';
import '../../shared/widgets/smart_back_button.dart';

class StoreAboutScreen extends ConsumerWidget {
  const StoreAboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicesAsync = ref.watch(storeServicesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text(
          'AuraStore Guide & Protection',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: GenZAnimatedBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AnimatedEntrance(
                  child: GenZHeroArtwork(
                    assetPath: 'assets/images/genz_signin_hero.jpg',
                    badgeText: 'SHOP WITH CONFIDENCE',
                    title: 'How AuraStore Works',
                    subtitle:
                        'Dynamic Bakong KHQR in USD or KHR, Aura Coins rewards, and live Supabase tracking.',
                    height: 185,
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppTheme.accentColor.withValues(alpha: 0.14),
                          child: const Icon(Icons.qr_code_2_rounded,
                              color: AppTheme.accentColor),
                        ),
                        title: const Text('1. Official NBC Bakong KHQR',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text(
                            'Pay in USD or Khmer Riel (KHR) via Bakong, ABA, ACLEDA, or Wing with server-locked totals.'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppTheme.coinGoldDark.withValues(alpha: 0.16),
                          child: const Icon(Icons.monetization_on_rounded,
                              color: AppTheme.coinGoldDark),
                        ),
                        title: const Text('2. Earn & Spend Aura Coins',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text(
                            'Claim Welcome Bonus coins and Festival/Anniversary drops to discount or pay 100% of any order.'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppTheme.successColor.withValues(alpha: 0.14),
                          child: const Icon(Icons.local_shipping_outlined,
                              color: AppTheme.successColor),
                        ),
                        title: const Text('3. Live Order Tracking & Support',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text(
                            'Every status change updates in real time on your tracking timeline.'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Store Guarantees',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                servicesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (services) => Column(
                    children: services
                        .map(
                          (s) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const Icon(Icons.verified_outlined,
                                  color: AppTheme.accentColor),
                              title: Text(s.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(s.content),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.accentColor),
                      onPressed: () => context.push('/rewards'),
                      icon: const Icon(Icons.monetization_on_rounded),
                      label: const Text('Open Rewards Hub'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/faqs'),
                      icon: const Icon(Icons.help_outline),
                      label: const Text('Read FAQs'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
