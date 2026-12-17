import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/persistence/sqlite_notification_preference_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SqliteNotificationPreferenceStore preferenceStore;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_notification_preference_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    preferenceStore = SqliteNotificationPreferenceStore(
      localDatabase: localDatabase,
      database: database,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'defaults notification opt-in to off and persists the user choice',
    () async {
      expect(await preferenceStore.loadNotificationsEnabled(), isFalse);

      await preferenceStore.saveNotificationsEnabled(true);
      await database.close();
      database = await localDatabase.open();
      preferenceStore = SqliteNotificationPreferenceStore(
        localDatabase: localDatabase,
        database: database,
      );

      expect(await preferenceStore.loadNotificationsEnabled(), isTrue);
      await preferenceStore.saveNotificationsEnabled(false);
      expect(await preferenceStore.loadNotificationsEnabled(), isFalse);
    },
  );

  test(
    'reports a missing preference row as a persistence read failure',
    () async {
      await database.delete('app_settings');

      await expectLater(
        preferenceStore.loadNotificationsEnabled(),
        throwsA(
          isA<PersistenceException>().having(
            (error) => error.operation,
            'operation',
            PersistenceOperation.reading,
          ),
        ),
      );
    },
  );
}
