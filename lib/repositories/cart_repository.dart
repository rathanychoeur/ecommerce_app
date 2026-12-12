import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../services/local_preferences_service.dart';

class CartRepository {
  CartRepository(this._client, {this.localPrefs});

  final SupabaseClient _client;
  final LocalPreferencesService? localPrefs;

  static const String _cartProductSelect =
      '*, categories(*), product_images(*), product_variants(*)';

  Future<String> _ensureCartId() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Please sign in to manage your shopping cart.');
    }

    final existing = await _client
        .from('carts')
        .select('id')
        .eq('user_id', user.id)
        .maybeSingle();

    if (existing != null) return existing['id'] as String;

    final inserted = await _client
        .from('carts')
        .insert({'user_id': user.id})
        .select('id')
        .single();
    return inserted['id'] as String;
  }

  Future<List<CartItem>> fetchCartItems() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return _fetchGuestCartItems();
    }
    try {
      final cartId = await _ensureCartId();
      final data = await _client
          .from('cart_items')
          .select('*, products($_cartProductSelect)')
          .eq('cart_id', cartId)
          .order('created_at', ascending: true);
      return (data as List)
          .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<CartItem>> _fetchGuestCartItems() async {
    final entries = localPrefs?.guestCartEntries ?? const [];
    if (entries.isEmpty) return const [];
    try {
      final ids = entries.map((e) => e.productId).toSet().toList();
      final data = await _client
          .from('products')
          .select(_cartProductSelect)
          .inFilter('id', ids)
          .eq('is_active', true);
      final byId = {
        for (final row in (data as List))
          (row as Map)['id'] as String:
              Product.fromJson(Map<String, dynamic>.from(row)),
      };
      return entries
          .where((e) => byId.containsKey(e.productId))
          .map(
            (e) => CartItem(
              id: e.localId,
              cartId: 'guest',
              productId: e.productId,
              quantity: e.quantity,
              selectedSize: e.selectedSize,
              selectedColor: e.selectedColor,
              product: byId[e.productId],
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> addToCart({
    required String productId,
    int quantity = 1,
    String selectedSize = '',
    String selectedColor = '',
  }) async {
    if (quantity <= 0) {
      throw const AppException('Quantity must be at least 1.');
    }
    try {
      // Check authoritative stock first for fast UX feedback
      final product = await _client
          .from('products')
          .select('stock_quantity, is_active, name')
          .eq('id', productId)
          .single();

      if (product['is_active'] != true) {
        throw const AppException('This product is currently unavailable.');
      }

      final stock = (product['stock_quantity'] as num).toInt();

      // Check per-variant stock if an active product_variants row exists
      final variant = await _client
          .from('product_variants')
          .select('stock_quantity')
          .eq('product_id', productId)
          .eq('size_name', selectedSize)
          .eq('color_name', selectedColor)
          .eq('is_active', true)
          .maybeSingle();

      final variantStock = variant == null
          ? stock
          : (variant['stock_quantity'] as num).toInt();
      final effectiveMaxStock = variantStock < stock ? variantStock : stock;

      final user = _client.auth.currentUser;
      if (user == null) {
        final prefs = localPrefs;
        if (prefs == null) {
          throw const AppException('Local storage unavailable for guest cart.');
        }
        final current = [...prefs.guestCartEntries];
        final key = GuestCartEntry(
          productId: productId,
          quantity: quantity,
          selectedSize: selectedSize,
          selectedColor: selectedColor,
        ).localId;
        final idx = current.indexWhere((e) => e.localId == key);
        final newQty = idx >= 0 ? current[idx].quantity + quantity : quantity;
        if (newQty > effectiveMaxStock) {
          throw AppException(
            variant != null
                ? 'Only $effectiveMaxStock units available for selected variant.'
                : 'Only $stock units of ${product['name']} available in stock.',
          );
        }
        if (idx >= 0) {
          current[idx] = current[idx].copyWith(quantity: newQty);
        } else {
          current.add(GuestCartEntry(
            productId: productId,
            quantity: newQty,
            selectedSize: selectedSize,
            selectedColor: selectedColor,
          ));
        }
        await prefs.saveGuestCartEntries(current);
        return;
      }

      final cartId = await _ensureCartId();
      final existing = await _client
          .from('cart_items')
          .select('id, quantity')
          .eq('cart_id', cartId)
          .eq('product_id', productId)
          .eq('selected_size', selectedSize)
          .eq('selected_color', selectedColor)
          .maybeSingle();

      final newQty = existing == null
          ? quantity
          : (existing['quantity'] as num).toInt() + quantity;

      if (newQty > effectiveMaxStock) {
        throw AppException(
          variant != null
              ? 'Only $effectiveMaxStock units available for selected variant.'
              : 'Only $stock units of ${product['name']} available in stock.',
        );
      }

      if (existing == null) {
        await _client.from('cart_items').insert({
          'cart_id': cartId,
          'product_id': productId,
          'quantity': quantity,
          'selected_size': selectedSize,
          'selected_color': selectedColor,
        });
      } else {
        await _client
            .from('cart_items')
            .update({'quantity': newQty})
            .eq('id', existing['id'] as String);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateQuantity({
    required String cartItemId,
    required int quantity,
    required int maxStock,
  }) async {
    try {
      if (quantity <= 0) {
        await removeItem(cartItemId);
        return;
      }
      if (quantity > maxStock) {
        throw AppException('Only $maxStock units available in stock.');
      }
      if (cartItemId.startsWith('guest:') || _client.auth.currentUser == null) {
        final prefs = localPrefs;
        if (prefs == null) return;
        final current = [...prefs.guestCartEntries];
        final idx = current.indexWhere((e) => e.localId == cartItemId);
        if (idx >= 0) {
          current[idx] = current[idx].copyWith(quantity: quantity);
          await prefs.saveGuestCartEntries(current);
        }
        return;
      }
      await _client
          .from('cart_items')
          .update({'quantity': quantity})
          .eq('id', cartItemId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> removeItem(String cartItemId) async {
    try {
      if (cartItemId.startsWith('guest:') || _client.auth.currentUser == null) {
        final prefs = localPrefs;
        if (prefs == null) return;
        final next =
            prefs.guestCartEntries.where((e) => e.localId != cartItemId).toList();
        await prefs.saveGuestCartEntries(next);
        return;
      }
      await _client.from('cart_items').delete().eq('id', cartItemId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> clearCart() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      await localPrefs?.clearGuestCartEntries();
      return;
    }
    try {
      final cartId = await _ensureCartId();
      await _client.from('cart_items').delete().eq('cart_id', cartId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> syncGuestCartToServer() async {
    final user = _client.auth.currentUser;
    final prefs = localPrefs;
    if (user == null || prefs == null) return 0;
    final entries = prefs.guestCartEntries;
    if (entries.isEmpty) return 0;
    int merged = 0;
    for (final entry in entries) {
      try {
        await addToCart(
          productId: entry.productId,
          quantity: entry.quantity,
          selectedSize: entry.selectedSize,
          selectedColor: entry.selectedColor,
        );
        merged++;
      } catch (_) {
        // Ignore unavailable / out-of-stock items while preserving valid ones
      }
    }
    await prefs.clearGuestCartEntries();
    return merged;
  }
}
