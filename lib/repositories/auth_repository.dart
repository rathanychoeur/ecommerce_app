import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/profile.dart';
import '../models/user_preference.dart';

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;
  User? get currentUser => _client.auth.currentUser;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    try {
      return await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    try {
      return await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      return await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : 'ecommerceapp://auth-callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    } catch (e) {
      final raw = e.toString().toLowerCase();
      if (raw.contains('unsupported provider') ||
          raw.contains('not enabled')) {
        throw const AppException(
          'Google Sign-In is not enabled in Supabase yet. Enable Google under Supabase Authentication -> Providers -> Google.',
        );
      }
      throw AppException.from(e);
    }
  }

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: kIsWeb ? null : 'ecommerceapp://auth-callback',
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updatePassword(String newPassword) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Profile?> fetchCurrentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final data = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (data == null) return null;
      return Profile.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Profile> updateProfile({
    required String fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Please sign in first.');
    }
    try {
      final data = await _client
          .from('profiles')
          .update({
            'full_name': fullName.trim(),
            'phone': phone?.trim().isEmpty == true ? null : phone?.trim(),
            'avatar_url': ?avatarUrl,
          })
          .eq('id', user.id)
          .select()
          .single();
      return Profile.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UserPreference?> fetchUserPreferences() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final data = await _client
          .from('user_preferences')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();
      if (data == null) return null;
      return UserPreference.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UserPreference> updateUserPreferences(UserPreference pref) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AppException('Authentication required.');
    try {
      final data = await _client
          .from('user_preferences')
          .upsert({
            'user_id': user.id,
            ...pref.toUpdateJson(),
          }, onConflict: 'user_id')
          .select()
          .single();
      return UserPreference.fromJson(data);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
