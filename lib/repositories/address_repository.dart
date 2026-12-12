import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/address.dart';

class AddressRepository {
  AddressRepository(this._client);

  final SupabaseClient _client;

  Future<List<Address>> fetchAddresses() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('addresses')
          .select()
          .eq('user_id', user.id)
          .order('is_default', ascending: false)
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => Address.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Address> saveAddress(Address address) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AppException('Authentication required.');
    try {
      final payload = address.toWriteJson(user.id);
      if (address.id.isEmpty) {
        final data = await _client
            .from('addresses')
            .insert(payload)
            .select()
            .single();
        return Address.fromJson(data);
      } else {
        final data = await _client
            .from('addresses')
            .update(payload)
            .eq('id', address.id)
            .select()
            .single();
        return Address.fromJson(data);
      }
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteAddress(String addressId) async {
    try {
      await _client.from('addresses').delete().eq('id', addressId);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
