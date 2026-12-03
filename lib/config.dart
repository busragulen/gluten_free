class AppConfig {
  // flutter run --dart-define-from-file=env.json
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const _publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  // eski adla girilmişse de çalışsın
  static const _legacyAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const _offContact = String.fromEnvironment('OFF_CONTACT');

  static String get supabaseKey =>
      _publishableKey.isNotEmpty ? _publishableKey : _legacyAnonKey;

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  static String get userAgent => _offContact.isEmpty
      ? 'GlutenFree/1.0.0'
      : 'GlutenFree/1.0.0 ($_offContact)';

  static const networkTimeout = Duration(seconds: 6);
}
