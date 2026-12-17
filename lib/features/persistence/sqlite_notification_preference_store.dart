import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../desktop_integrations/notification_preference_store.dart';
import 'local_database.dart';

class SqliteNotificationPreferenceStore implements NotificationPreferenceStore {
  SqliteNotificationPreferenceStore({
    required this._localDatabase,
    required this._database,
  });

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<bool> loadNotificationsEnabled() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: ['notifications_enabled'],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        return rows.single['notifications_enabled'] == 1;
      });

  @override
  Future<void> saveNotificationsEnabled(bool enabled) =>
      _localDatabase.write(_database, (transaction) async {
        final updated = await transaction.update('app_settings', {
          'notifications_enabled': enabled ? 1 : 0,
        }, where: 'id = 1');
        if (updated == 0) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
      });
}
