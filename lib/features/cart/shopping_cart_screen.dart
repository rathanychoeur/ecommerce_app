import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/customer_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/quantity_stepper.dart';
import '../../shared/widgets/smart_back_button.dart';

class ShoppingCartScreen extends ConsumerWidget {
  const ShoppingCartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUserIdProvider);
    final cartAsync = ref.watch(cartProvider);
    final deselected = ref.watch(cartDeselectedIdsProvider);
    final selectedItems = ref.watch(selectedCartItemsProvider);
    final subtotal = ref.watch(selectedCartSubtotalProvider);
    final selectedQtyCount = ref.watch(selectedCartItemCountProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final theme = Theme.of(context);
    final showBack = context.canPop();

    final itemCount = (cartAsync.asData?.value ?? const []).length;

    return Scaffold(
      appBar: AppBar(
        leading: showBack ? const SmartBackButton(color: Colors.white) : null,
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppTheme.commerceGradient),
        ),
        backgroundColor: AppTheme.accentColor,
        foregroundColor: Colors.white,
        title: Text(
          itemCount > 0 ? 'My Cart ($itemCount)' : 'My Cart',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Center(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const CurrencyTogglePill(compact: true),
            ),
          ),
          const SizedBox(width: 6),
          if (itemCount > 0)
            IconButton(
              tooltip: 'Clear Cart',
              onPressed: () async {
                await ref.read(cartProvider.notifier).clearCart();
                if (context.mounted) {
                  AppSnackbars.showSuccess(context, 'Cart cleared');
                }
              },
              icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white),
            ),
        ],
      ),
      body: cartAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.read(cartProvider.notifier).refresh(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.shopping_bag_outlined,
              title: 'Your Cart Is Empty',
              subtitle: 'Discover products and add items to your cart.',
              actionLabel: 'Browse Catalog',
              onAction: () => context.push('/products'),
            );
          }

          final freeRemaining =
              (AppConstants.freeShippingThreshold - subtotal).clamp(0.0, 9999.0);
          final progress =
              (subtotal / AppConstants.freeShippingThreshold).clamp(0.0, 1.0);
          final unlocked = freeRemaining == 0;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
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
                          const Icon(Icons.phonelink_setup_rounded,
                              size: 16, color: AppTheme.primarySeed),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Guest Cart saved locally. Sign in to sync & checkout.',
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

                  // Colorful Free-Shipping Goal Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: unlocked
                            ? (theme.brightness == Brightness.dark
                                ? [
                                    const Color(0xFF064E3B),
                                    const Color(0xFF065F46),
                                  ]
                                : [
                                    const Color(0xFFECFDF5),
                                    const Color(0xFFD1FAE5),
                                  ])
                            : (theme.brightness == Brightness.dark
                                ? [
                                    const Color(0xFF431407),
                                    const Color(0xFF7C2D12)
                                        .withValues(alpha: 0.45),
                                  ]
                                : [
                                    const Color(0xFFFFF4EE),
                                    const Color(0xFFFFE7D9),
                                  ]),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              unlocked
                                  ? Icons.verified_rounded
                                  : Icons.local_shipping_outlined,
                              size: 17,
                              color: unlocked
                                  ? AppTheme.successColor
                                  : AppTheme.accentColor,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                unlocked
                                    ? 'Awesome! You unlocked FREE Standard Shipping!'
                                    : 'Add ${AppFormatters.displayMoney(freeRemaining, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} more for FREE shipping',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: unlocked
                                      ? AppTheme.successColor
                                      : AppTheme.accentColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            color: unlocked
                                ? AppTheme.successColor
                                : AppTheme.accentColor,
                            backgroundColor:
                                theme.brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.14)
                                    : Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Cart Items List
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final product = item.product;
                        if (product == null) return const SizedBox.shrink();

                        return AnimatedEntrance(
                          delayMs: index * 35,
                          child: Card(
                            elevation: 0.5,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color:
                                    theme.dividerColor.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: !deselected.contains(item.id),
                                    activeColor: AppTheme.accentColor,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (_) => ref
                                        .read(cartDeselectedIdsProvider.notifier)
                                        .toggle(item.id),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        context.push('/products/${product.id}'),
                                    child: Stack(
                                      children: [
                                        AppNetworkImage(
                                          imageUrl: product.primaryImageUrl,
                                          width: 86,
                                          height: 86,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        if (product.hasDiscount)
                                          Positioned(
                                            top: 4,
                                            left: 4,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.accentColor,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '-${product.discountPercent}%',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                product.name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme.titleSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  height: 1.25,
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () => ref
                                                  .read(cartProvider.notifier)
                                                  .removeItem(item.id),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(4),
                                                child: Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (item.variantLabel.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: AppTheme.primarySeed
                                                      .withValues(alpha: 0.08),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  item.variantLabel,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppTheme.primarySeed,
                                                  ),
                                                ),
                                              ),
                                            Text(
                                              '${AppFormatters.displayMoney(item.unitPrice, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} ea',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (product.hasDiscount)
                                              Text(
                                                AppFormatters.displayMoney(
                                                  product.compareAtPrice!,
                                                  currencyCode: currencyCode,
                                                  khrRate: settings.usdToKhrRate,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.grey.shade500,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            QuantityStepper(
                                              compact: true,
                                              min: 0,
                                              max: product.effectiveStock(
                                                size: item.selectedSize,
                                                color: item.selectedColor,
                                              ),
                                              quantity: item.quantity,
                                              onChanged: (q) async {
                                                try {
                                                  await ref
                                                      .read(cartProvider
                                                          .notifier)
                                                      .updateQuantity(
                                                        cartItemId: item.id,
                                                        quantity: q,
                                                        maxStock: product
                                                            .effectiveStock(
                                                          size:
                                                              item.selectedSize,
                                                          color: item
                                                              .selectedColor,
                                                        ),
                                                      );
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    AppSnackbars.showError(
                                                        context, e);
                                                  }
                                                }
                                              },
                                            ),
                                            const Spacer(),
                                            Text(
                                              AppFormatters.displayMoney(
                                                item.lineTotal,
                                                currencyCode: currencyCode,
                                                khrRate: settings.usdToKhrRate,
                                              ),
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                                color: AppTheme.accentColor,
                                              ),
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
                        );
                      },
                    ),
                  ),

                  // Vibrant Bottom Checkout Dock
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => ref
                                .read(cartDeselectedIdsProvider.notifier)
                                .setAllSelected(
                                  items,
                                  selectedItems.length < items.length,
                                ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Checkbox(
                                  value: items.isNotEmpty &&
                                      selectedItems.length == items.length,
                                  activeColor: AppTheme.accentColor,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => ref
                                      .read(cartDeselectedIdsProvider.notifier)
                                      .setAllSelected(items, v ?? false),
                                ),
                                const Text(
                                  'All',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Selected ($selectedQtyCount ${selectedQtyCount == 1 ? 'item' : 'items'})',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  AppFormatters.displayMoney(
                                    subtotal,
                                    currencyCode: currencyCode,
                                    khrRate: settings.usdToKhrRate,
                                  ),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.accentColor,
                                  ),
                                ),
                                Text(
                                  currencyCode == 'KHR'
                                      ? AppFormatters.currency(subtotal)
                                      : '≈ ${AppFormatters.currencyKhr(subtotal, rate: settings.usdToKhrRate)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            decoration: BoxDecoration(
                              gradient: selectedItems.isEmpty
                                  ? null
                                  : AppTheme.commerceGradient,
                              color: selectedItems.isEmpty
                                  ? Colors.grey.shade400
                                  : null,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: selectedItems.isEmpty
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: AppTheme.accentColor
                                            .withValues(alpha: 0.35),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                            ),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 14,
                                ),
                              ),
                              onPressed: selectedItems.isEmpty
                                  ? null
                                  : () {
                                      if (uid == null) {
                                        AppSnackbars.showSuccess(
                                          context,
                                          'Sign in to complete checkout — your cart items will sync automatically!',
                                        );
                                        context.push('/login');
                                        return;
                                      }
                                      final partialIds =
                                          selectedItems.length < items.length
                                              ? selectedItems
                                                  .map((e) => e.id)
                                                  .toList()
                                              : null;
                                      context.push(
                                        '/checkout',
                                        extra: partialIds,
                                      );
                                    },
                              icon: const Icon(Icons.lock_outline, size: 18),
                              label: Text(
                                'Checkout (${selectedItems.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
