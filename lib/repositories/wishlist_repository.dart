import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/product.dart';
import '../models/wishlist_item.dart';
import '../services/local_preferences_service.dart';

class WishlistRepository {
  WishlistRepository(this._client, {this.localPrefs});

  final SupabaseClient _client;
  final LocalPreferencesService? localPrefs;

  static const String _productSelect =
      '*, categories(*), product_images(*), product_variants(*)';

  Future<List<WishlistItem>> fetchWishlist() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return _fetchGuestWishlist();
    }
    try {
      final data = await _client
          .from('wishlists')
          .select('*, products($_productSelect)')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => WishlistItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<WishlistItem>> _fetchGuestWishlist() async {
    final ids = localPrefs?.guestWishlistProductIds ?? const [];
    if (ids.isEmpty) return const [];
    try {
      final data = await _client
          .from('products')
          .select(_productSelect)
          .inFilter('id', ids)
          .eq('is_active', true);
      final byId = {
        for (final row in (data as List))
          (row as Map)['id'] as String:
              Product.fromJson(Map<String, dynamic>.from(row)),
      };
      return ids
          .where(byId.containsKey)
          .map(
            (id) => WishlistItem(
              id: 'guest:$id',
              userId: 'guest',
              productId: id,
              product: byId[id],
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> toggleWishlist(String productId) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      final prefs = localPrefs;
      if (prefs == null) {
        throw const AppException('Local storage unavailable for guest wishlist.');
      }
      final current = [...prefs.guestWishlistProductIds];
      final bool added;
      if (current.contains(productId)) {
        current.removeWhere((id) => id == productId);
        added = false;
      } else {
        current.insert(0, productId);
        added = true;
      }
      await prefs.saveGuestWishlistProductIds(current);
      return added;
    }
    try {
      final existing = await _client
          .from('wishlists')
          .select('id')
          .eq('user_id', user.id)
          .eq('product_id', productId)
          .maybeSingle();

      if (existing != null) {
        await _client
            .from('wishlists')
            .delete()
            .eq('id', existing['id'] as String);
        return false;
      } else {
        await _client.from('wishlists').insert({
          'user_id': user.id,
          'product_id': productId,
        });
        return true;
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> syncGuestWishlistToServer() async {
    final user = _client.auth.currentUser;
    final prefs = localPrefs;
    if (user == null || prefs == null) return;
    final ids = prefs.guestWishlistProductIds;
    if (ids.isEmpty) return;

    try {
      final existingRows = await _client
          .from('wishlists')
          .select('product_id')
          .eq('user_id', user.id);
      final existingIds = (existingRows as List)
          .map((e) => (e as Map)['product_id'] as String)
          .toSet();
      final missing = ids.where((id) => !existingIds.contains(id)).toList();
      if (missing.isNotEmpty) {
        await _client.from('wishlists').insert([
          for (final pid in missing) {'user_id': user.id, 'product_id': pid},
        ]);
      }
      await prefs.clearGuestWishlistProductIds();
    } catch (_) {
      // Keep local items intact if sync fails so user doesn't lose them
    }
  }
}
