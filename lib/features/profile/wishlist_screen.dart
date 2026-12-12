import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../models/product.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/smart_back_button.dart';

class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUserIdProvider);
    final wishlistAsync = ref.watch(wishlistProvider);

    return Scaffold(
      appBar: AppBar(
        leading: context.canPop() ? const SmartBackButton() : null,
        title: const Text('Wishlist'),
        actions: const [
          Center(child: CurrencyTogglePill(compact: true)),
          SizedBox(width: 12),
        ],
      ),
      body: wishlistAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(wishlistProvider),
        ),
        data: (items) {
          final products = items
              .map((e) => e.product)
              .whereType<Product>()
              .toList();
          if (products.isEmpty) {
            return EmptyStateView(
              icon: Icons.favorite_outline,
              title: 'Your Wishlist Is Empty',
              subtitle: 'Tap the heart icon on any product to save it here.',
              actionLabel: 'Explore Products',
              onAction: () => context.push('/products'),
            );
          }

          return Column(
            children: [
              if (uid == null)
                Container(
                  width: double.infinity,
                  color: AppTheme.primarySeed.withValues(alpha: 0.08),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.favorite_outline,
                          size: 16, color: AppTheme.primarySeed),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Saved on this device. Sign in to sync across devices.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.push('/login'),
                        child: const Text('Sign In'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(wishlistProvider),
                  child: ResponsiveProductGrid(products: products),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
