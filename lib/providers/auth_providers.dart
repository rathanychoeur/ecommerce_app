import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/profile.dart';
import '../models/user_preference.dart';
import 'supabase_providers.dart';

final authStateStreamProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

final currentUserIdProvider = Provider<String?>((ref) {
  ref.watch(authStateStreamProvider);
  return ref.watch(authRepositoryProvider).currentUser?.id;
});

final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.watch(authRepositoryProvider).fetchCurrentProfile();
});

final isAdminProvider = Provider<bool>((ref) {
  final profile = ref.watch(currentProfileProvider).asData?.value;
  return profile?.isStaffOrAdmin ?? false;
});

final isSuperAdminProvider = Provider<bool>((ref) {
  final profile = ref.watch(currentProfileProvider).asData?.value;
  return profile?.isAdmin ?? false;
});

final userPreferencesProvider = FutureProvider<UserPreference?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.watch(authRepositoryProvider).fetchUserPreferences();
});

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    return ref.read(localPreferencesServiceProvider).themeMode;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await ref.read(localPreferencesServiceProvider).setThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Global store currency display switcher ('USD' <-> 'KHR').
class CurrencyCodeNotifier extends Notifier<String> {
  @override
  String build() {
    return ref.read(localPreferencesServiceProvider).currencyCode;
  }

  Future<void> setCurrency(String code) async {
    final normalized = code.toUpperCase() == 'KHR' ? 'KHR' : 'USD';
    state = normalized;
    await ref.read(localPreferencesServiceProvider).setCurrencyCode(normalized);
  }

  Future<void> toggle() async {
    await setCurrency(state == 'USD' ? 'KHR' : 'USD');
  }
}

final currencyCodeProvider = NotifierProvider<CurrencyCodeNotifier, String>(
  CurrencyCodeNotifier.new,
);

class RecentSearchesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    return ref.read(localPreferencesServiceProvider).recentSearches;
  }

  Future<void> add(String query) async {
    state = await ref.read(localPreferencesServiceProvider).addRecentSearch(query);
  }

  Future<void> clear() async {
    await ref.read(localPreferencesServiceProvider).clearRecentSearches();
    state = const [];
  }
}

final recentSearchesProvider =
    NotifierProvider<RecentSearchesNotifier, List<String>>(
  RecentSearchesNotifier.new,
);

class QuickBiometricNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.read(localPreferencesServiceProvider).quickBiometricEnabled;
  }

  Future<void> toggle(bool enabled) async {
    state = enabled;
    await ref
        .read(localPreferencesServiceProvider)
        .setQuickBiometricEnabled(enabled);
  }
}

final quickBiometricProvider = NotifierProvider<QuickBiometricNotifier, bool>(
  QuickBiometricNotifier.new,
);
