import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/recommended_product.dart';

class RecommendationRepository {
  RecommendationRepository(this._client);

  final SupabaseClient _client;

  Future<List<RecommendedProduct>> fetchRecommendations({int limit = 10}) async {
    try {
      final data = await _client.rpc(
        'get_recommended_products',
        params: {'p_limit': limit},
      );
      return (data as List)
          .map((e) =>
              RecommendedProduct.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
