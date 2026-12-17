import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/persistence/sqlite_global_shortcut_preference_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SqliteGlobalShortcutPreferenceStore store;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_global_shortcut_store_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    store = SqliteGlobalShortcutPreferenceStore(
      localDatabase: localDatabase,
      database: database,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('loads defaults and persists shortcut changes or disablement', () async {
    expect(await store.loadShortcut(), 'Ctrl+Shift+N');

    await store.saveShortcut('Alt+Shift+N');
    expect(await store.loadShortcut(), 'Alt+Shift+N');

    await store.saveShortcut(null);
    expect(await store.loadShortcut(), isNull);
  });
}
