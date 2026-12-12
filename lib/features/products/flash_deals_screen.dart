import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../models/coin_models.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/smart_back_button.dart';

class FlashDealsScreen extends ConsumerStatefulWidget {
  const FlashDealsScreen({super.key});

  @override
  ConsumerState<FlashDealsScreen> createState() => _FlashDealsScreenState();
}

class _FlashDealsScreenState extends ConsumerState<FlashDealsScreen> {
  String _segment = 'all';
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(filteredProductsProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final ends = settings.flashSaleEndsAt;
    final remaining = (settings.flashSaleActive && ends != null)
        ? (ends.isAfter(_now) ? ends.difference(_now) : Duration.zero)
        : Duration.zero;

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: Text(
          settings.flashSaleTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: const [
          Center(child: CurrencyTogglePill(compact: true)),
          SizedBox(width: 6),
          Center(child: CoinWalletPill(compact: true)),
          SizedBox(width: 10),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(gradient: AppTheme.commerceGradient),
            child: Row(
              children: [
                const Icon(Icons.bolt_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${settings.flashSaleTitle} • ${settings.flashSalePromoBadge}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                        ),
                      ),
                      Text(
                        settings.flashSaleSubtitle,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    settings.flashSaleActive && remaining > Duration.zero
                        ? '${_pad(remaining.inHours)}:${_pad(remaining.inMinutes % 60)}:${_pad(remaining.inSeconds % 60)}'
                        : 'ENDED',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All Deals'),
                  selected: _segment == 'all',
                  onSelected: (_) => setState(() => _segment = 'all'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Discounted'),
                  selected: _segment == 'discount',
                  onSelected: (_) => setState(() => _segment = 'discount'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Under \$25'),
                  selected: _segment == 'under25',
                  onSelected: (_) => setState(() => _segment = 'under25'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Top Rated'),
                  selected: _segment == 'top',
                  onSelected: (_) => setState(() => _segment = 'top'),
                ),
              ],
            ),
          ),
          Expanded(
            child: productsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (all) {
                var filtered = all.where((p) => p.isInStock).toList();
                if (_segment == 'discount') {
                  filtered = filtered.where((p) => p.hasDiscount).toList();
                } else if (_segment == 'under25') {
                  filtered = filtered.where((p) => p.price <= 25).toList();
                } else if (_segment == 'top') {
                  filtered.sort((a, b) => b.ratingAvg.compareTo(a.ratingAvg));
                } else {
                  filtered.sort((a, b) =>
                      b.discountPercent.compareTo(a.discountPercent));
                }

                if (filtered.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.flash_off,
                    title: 'No Deals In This Filter',
                    subtitle: 'Switch deal tabs above to browse more offers.',
                  );
                }
                return ResponsiveProductGrid(products: filtered);
              },
            ),
          ),
        ],
      ),
    );
  }
}
