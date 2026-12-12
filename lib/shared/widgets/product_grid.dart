import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/product.dart';
import '../../providers/cart_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import 'app_feedback.dart';
import 'product_card.dart';

class ResponsiveProductGrid extends ConsumerWidget {
  const ResponsiveProductGrid({
    super.key,
    required this.products,
    this.shrinkWrap = false,
    this.physics,
    this.badgeBuilder,
  });

  final List<Product> products;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  final String? Function(Product product)? badgeBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wishlistedIds = ref.watch(wishlistedIdsProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1100
            ? 4
            : width >= 760
                ? 3
                : 2;

        return GridView.builder(
          shrinkWrap: shrinkWrap,
          physics: physics,
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.60,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) {
            final product = products[index];
            return ProductCard(
              product: product,
              badgeText: badgeBuilder?.call(product),
              isWishlisted: wishlistedIds.contains(product.id),
              onTap: () => context.push('/products/${product.id}'),
              onToggleWishlist: () =>
                  handleToggleWishlist(context, ref, product.id),
              onAddToCart: () => handleAddToCart(context, ref, product),
            );
          },
        );
      },
    );
  }
}

Future<void> handleToggleWishlist(
  BuildContext context,
  WidgetRef ref,
  String productId,
) async {
  try {
    final added =
        await ref.read(wishlistRepositoryProvider).toggleWishlist(productId);
    ref.invalidate(wishlistProvider);
    ref.invalidate(recommendedProductsProvider);
    if (context.mounted) {
      AppSnackbars.showSuccess(
        context,
        added ? 'Saved to wishlist' : 'Removed from wishlist',
      );
    }
  } catch (e) {
    if (context.mounted) AppSnackbars.showError(context, e);
  }
}

Future<bool> handleAddToCart(
  BuildContext context,
  WidgetRef ref,
  Product product, {
  int quantity = 1,
  String? selectedSize,
  String? selectedColor,
}) async {
  final chosenSize = selectedSize ??
      (product.sizes.isNotEmpty ? product.sizes.first : '');
  final chosenColor = selectedColor ??
      (product.colors.isNotEmpty ? product.colors.first : '');
  try {
    await ref.read(cartProvider.notifier).addToCart(
          product.id,
          quantity: quantity,
          selectedSize: chosenSize,
          selectedColor: chosenColor,
        );
    if (context.mounted) {
      AppSnackbars.showSuccess(context, 'Added ${product.name} to cart');
    }
    return true;
  } catch (e) {
    if (context.mounted) AppSnackbars.showError(context, e);
    return false;
  }
}
