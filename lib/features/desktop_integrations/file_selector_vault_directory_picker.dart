import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../preferences/vault_location_preference.dart';

class FileSelectorVaultDirectoryPicker implements VaultDirectoryPicker {
  @override
  Future<String?> pickDirectory({String? initialDirectory}) {
    if (!Platform.isWindows && !Platform.isLinux) {
      throw UnsupportedError(
        'Vault folder selection is supported on Windows and Linux only.',
      );
    }
    return getDirectoryPath(
      initialDirectory: initialDirectory,
      confirmButtonText: 'Use this vault',
    );
  }
}
