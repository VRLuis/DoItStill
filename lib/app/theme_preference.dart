enum AppThemePreference {
  system,
  light,
  dark;

  String get label => switch (this) {
    AppThemePreference.system => 'System',
    AppThemePreference.light => 'Light',
    AppThemePreference.dark => 'Dark',
  };

  static AppThemePreference fromStorageValue(String value) => switch (value) {
    'system' => AppThemePreference.system,
    'light' => AppThemePreference.light,
    'dark' => AppThemePreference.dark,
    _ => throw FormatException('Unknown theme preference: $value'),
  };
}

abstract interface class ThemePreferenceStore {
  Future<AppThemePreference> load();

  Future<void> save(AppThemePreference preference);
}
