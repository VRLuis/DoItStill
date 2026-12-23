import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../preferences/vault_location_preference.dart';
import 'local_database.dart';

class SqliteVaultLocationPreferenceStore
    implements VaultLocationPreferenceStore {
  factory SqliteVaultLocationPreferenceStore({
    required LocalDatabase localDatabase,
    required Database database,
  }) => SqliteVaultLocationPreferenceStore._(localDatabase, database);

  SqliteVaultLocationPreferenceStore._(this._localDatabase, this._database);

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<String?> loadVaultPath() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: ['vault_path'],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        return rows.single['vault_path'] as String?;
      });

  @override
  Future<bool> hasCompletedInitialSetup() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: ['vault_setup_completed'],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        return rows.single['vault_setup_completed'] == 1;
      });

  @override
  Future<void> saveVaultPath(String path) {
    final normalizedPath = path.trim();
    if (normalizedPath.isEmpty) {
      throw ArgumentError.value(path, 'path');
    }
    return _localDatabase.write<void>(_database, (transaction) async {
      final updated = await transaction.update('app_settings', {
        'vault_path': normalizedPath,
      }, where: 'id = 1');
      if (updated == 0) {
        throw const FormatException(
          'Application preferences are missing from the database.',
        );
      }
    });
  }

  @override
  Future<void> completeInitialSetup(String path) =>
      _localDatabase.completeInitialVaultSetup(_database, vaultPath: path);
}
