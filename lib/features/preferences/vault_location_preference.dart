abstract interface class VaultLocationPreferenceStore {
  Future<String?> loadVaultPath();

  Future<bool> hasCompletedInitialSetup();

  Future<void> saveVaultPath(String path);

  Future<void> completeInitialSetup(String path);
}

abstract interface class VaultDirectoryPicker {
  Future<String?> pickDirectory({String? initialDirectory});
}
