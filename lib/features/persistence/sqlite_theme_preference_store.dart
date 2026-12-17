import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../preferences/theme_preference.dart';
import 'local_database.dart';

class SqliteThemePreferenceStore implements ThemePreferenceStore {
  SqliteThemePreferenceStore({
    required LocalDatabase localDatabase,
    required Database database,
  }) : _localDatabase = localDatabase,
       _database = database;

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<AppThemePreference> load() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: ['theme_preference'],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        return AppThemePreference.fromStorageValue(
          rows.single['theme_preference']! as String,
        );
      });

  @override
  Future<void> save(AppThemePreference preference) =>
      _localDatabase.write(_database, (transaction) async {
        final updated = await transaction.update('app_settings', {
          'theme_preference': preference.name,
        }, where: 'id = 1');
        if (updated == 0) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
      });
}
