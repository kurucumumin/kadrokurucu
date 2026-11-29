class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get hasUrl {
    final value = url.trim().toLowerCase();
    return value.isNotEmpty &&
        value.startsWith('https://') &&
        value.endsWith('.supabase.co') &&
        !value.contains('your-project') &&
        !value.contains('your_project');
  }

  static bool get hasPublishableKey {
    final value = publishableKey.trim().toLowerCase();
    return value.isNotEmpty &&
        value != 'sb_publishable_xxx' &&
        !value.contains('your-key') &&
        !value.contains('your_key');
  }

  static bool get isConfigured => hasUrl && hasPublishableKey;

  static String? get configurationError {
    if (!hasUrl && !hasPublishableKey) {
      return 'Supabase ayarları bulunamadı. Uygulamayı '
          '--dart-define-from-file=supabase.dev.json ile başlat.';
    }
    if (!hasUrl) {
      return 'SUPABASE_URL geçersiz veya örnek değer olarak bırakılmış.';
    }
    if (!hasPublishableKey) {
      return 'SUPABASE_PUBLISHABLE_KEY geçersiz veya örnek değer olarak bırakılmış.';
    }
    return null;
  }
}
