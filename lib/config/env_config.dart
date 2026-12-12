/// Environment configuration for Supabase.
/// Override via `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_PUBLISHABLE_KEY=...` in CI/CD or release builds.
/// Never store service_role keys, secret keys, or database passwords here.
class EnvConfig {
  EnvConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://dgjqjjfjhcfaxzbxvykz.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_QxPBjGgCc7437DYs0Gc9wQ_psOiEOdS',
  );

  static const String appName = 'AuraStore';
  static const String adminAppTitle = 'AuraStore Admin';

  static void validate() {
    if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
      throw StateError(
        'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY configuration.',
      );
    }
  }
}
