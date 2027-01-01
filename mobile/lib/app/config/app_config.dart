/// Environment-based configuration passed via `--dart-define` or `--dart-define-from-file`.
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.appEnv,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      apiBaseUrl: String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://10.0.2.2:8000/api/v1',
      ),
      supabaseUrl: String.fromEnvironment('SUPABASE_URL', defaultValue: ''),
      supabaseAnonKey: String.fromEnvironment(
        'SUPABASE_ANON_KEY',
        defaultValue: '',
      ),
      appEnv: String.fromEnvironment('APP_ENV', defaultValue: 'development'),
    );
  }

  final String apiBaseUrl;
  final String supabaseUrl;
  final String supabaseAnonKey;
  final String appEnv;

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty &&
      supabaseAnonKey.trim().isNotEmpty &&
      !supabaseUrl.contains('your-project-ref');

  /// Public redirect URL for Supabase email verification & password recovery.
  /// Uses the hosted HTTPS backend confirmation page when available, or falls
  /// back to the Android app deep link.
  String get emailRedirectUrl {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
      final portPart = uri.hasPort ? ':${uri.port}' : '';
      return '${uri.scheme}://${uri.host}$portPart/auth/confirmed';
    }
    return 'bizledger://login-callback';
  }
}
