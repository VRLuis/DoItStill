import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../desktop_integrations/global_shortcut_preference_store.dart';
import 'local_database.dart';

class SqliteGlobalShortcutPreferenceStore
    implements GlobalShortcutPreferenceStore {
  SqliteGlobalShortcutPreferenceStore({
    required this._localDatabase,
    required this._database,
  });

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<String?> loadShortcut() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: ['global_shortcut'],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        return rows.single['global_shortcut'] as String?;
      });

  @override
  Future<void> saveShortcut(String? accelerator) =>
      _localDatabase.write(_database, (transaction) async {
        final updated = await transaction.update('app_settings', {
          'global_shortcut': accelerator,
        }, where: 'id = 1');
        if (updated == 0) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
      });
}
