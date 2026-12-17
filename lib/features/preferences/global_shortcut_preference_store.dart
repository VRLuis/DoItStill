abstract interface class GlobalShortcutPreferenceStore {
  Future<String?> loadShortcut();

  Future<void> saveShortcut(String? accelerator);
}
