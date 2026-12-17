import 'dart:io';

import 'package:do_right_now/features/preferences/theme_preference.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/persistence/sqlite_theme_preference_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SqliteThemePreferenceStore themePreferenceStore;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_theme_preference_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    themePreferenceStore = SqliteThemePreferenceStore(
      localDatabase: localDatabase,
      database: database,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'loads system by default and persists a fixed theme across reopen',
    () async {
      expect(await themePreferenceStore.load(), AppThemePreference.system);

      await themePreferenceStore.save(AppThemePreference.dark);
      await database.close();
      database = await localDatabase.open();
      themePreferenceStore = SqliteThemePreferenceStore(
        localDatabase: localDatabase,
        database: database,
      );

      expect(await themePreferenceStore.load(), AppThemePreference.dark);
    },
  );

  test(
    'reports a missing preference row as a persistence read failure',
    () async {
      await database.delete('app_settings');

      await expectLater(
        themePreferenceStore.load(),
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
