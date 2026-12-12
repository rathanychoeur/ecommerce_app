import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'config/env_config.dart';
import 'providers/supabase_providers.dart';

/// Dedicated Flutter Web Admin Dashboard entry point.
/// Launch with: `flutter run -d chrome -t lib/main_admin.dart`
/// Build with:  `flutter build web -t lib/main_admin.dart`
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  EnvConfig.validate();

  await Supabase.initialize(
    url: EnvConfig.supabaseUrl,
    publishableKey: EnvConfig.supabasePublishableKey,
  );

  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const EcommerceApp(adminEntry: true),
    ),
  );
}
