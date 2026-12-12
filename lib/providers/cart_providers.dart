import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_constants.dart';
import '../models/cart_item.dart';
import 'auth_providers.dart';
import 'supabase_providers.dart';

class CartNotifier extends AsyncNotifier<List<CartItem>> {
  @override
  FutureOr<List<CartItem>> build() async {
    ref.watch(currentUserIdProvider);
    return ref.watch(cartRepositoryProvider).fetchCartItems();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(cartRepositoryProvider).fetchCartItems(),
    );
  }

  Future<int> syncGuestCartOnSignIn() async {
    final merged =
        await ref.read(cartRepositoryProvider).syncGuestCartToServer();
    await refresh();
    return merged;
  }

  Future<void> addToCart(
    String productId, {
    int quantity = 1,
    String selectedSize = '',
    String selectedColor = '',
  }) async {
    await ref.read(cartRepositoryProvider).addToCart(
          productId: productId,
          quantity: quantity,
          selectedSize: selectedSize,
          selectedColor: selectedColor,
        );
    await refresh();
  }

  Future<void> updateQuantity({
    required String cartItemId,
    required int quantity,
    required int maxStock,
  }) async {
    await ref.read(cartRepositoryProvider).updateQuantity(
          cartItemId: cartItemId,
          quantity: quantity,
          maxStock: maxStock,
        );
    await refresh();
  }

  Future<void> removeItem(String cartItemId) async {
    await ref.read(cartRepositoryProvider).removeItem(cartItemId);
    ref.read(cartDeselectedIdsProvider.notifier).removeId(cartItemId);
    await refresh();
  }

  Future<void> clearCart() async {
    await ref.read(cartRepositoryProvider).clearCart();
    ref.read(cartDeselectedIdsProvider.notifier).clear();
    state = const AsyncData([]);
  }
}

class CartDeselectedIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) {
    if (state.contains(id)) {
      state = {...state}..remove(id);
    } else {
      state = {...state, id};
    }
  }

  void setAllSelected(List<CartItem> items, bool selectAll) {
    if (selectAll) {
      state = const {};
    } else {
      state = items.map((e) => e.id).toSet();
    }
  }

  void removeId(String id) {
    if (state.contains(id)) {
      state = {...state}..remove(id);
    }
  }

  void clear() => state = const {};
}

final cartDeselectedIdsProvider =
    NotifierProvider<CartDeselectedIdsNotifier, Set<String>>(
  CartDeselectedIdsNotifier.new,
);

final cartProvider = AsyncNotifierProvider<CartNotifier, List<CartItem>>(
  CartNotifier.new,
);

final selectedCartItemsProvider = Provider<List<CartItem>>((ref) {
  final items = ref.watch(cartProvider).asData?.value ?? const [];
  final deselected = ref.watch(cartDeselectedIdsProvider);
  return items.where((item) => !deselected.contains(item.id)).toList();
});

final cartItemCountProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider).asData?.value ?? const [];
  return items.fold<int>(0, (sum, item) => sum + item.quantity);
});

final selectedCartItemCountProvider = Provider<int>((ref) {
  final items = ref.watch(selectedCartItemsProvider);
  return items.fold<int>(0, (sum, item) => sum + item.quantity);
});

final cartSubtotalProvider = Provider<double>((ref) {
  final items = ref.watch(cartProvider).asData?.value ?? const [];
  return items.fold<double>(0.0, (sum, item) => sum + item.lineTotal);
});

final selectedCartSubtotalProvider = Provider<double>((ref) {
  final items = ref.watch(selectedCartItemsProvider);
  return items.fold<double>(0.0, (sum, item) => sum + item.lineTotal);
});

/// Client preview matching the server-side shipping rules in `create_order_from_cart`.
/// Authoritative totals are always recalculated by the server during checkout.
double previewShippingFee(double subtotal, String shippingMethod) {
  if (shippingMethod == 'express') return AppConstants.expressShippingFee;
  return subtotal >= AppConstants.freeShippingThreshold
      ? 0.0
      : AppConstants.standardShippingFee;
}
