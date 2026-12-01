abstract final class AppConfig {
  // در محیط آزمایشی آدرس و کلید عمومی از ورودی build گرفته می‌شوند.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xvktvjbnarrhleiidltp.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_eguv5H3UjJdzmIr3Fe-SfA_a33q7yq9',
  );
}
