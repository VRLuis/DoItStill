import 'dart:io';

import 'package:do_right_now/features/desktop_integrations/mini_player_preferences.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/persistence/sqlite_mini_player_preference_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SqliteMiniPlayerPreferenceStore preferenceStore;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_mini_player_preference_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    preferenceStore = SqliteMiniPlayerPreferenceStore(
      localDatabase: localDatabase,
      database: database,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('uses compact geometry defaults with 90 percent opacity', () async {
    final preferences = await preferenceStore.load();

    expect(preferences.left, isNull);
    expect(preferences.top, isNull);
    expect(preferences.width, 380);
    expect(preferences.height, 220);
    expect(preferences.opacity, 0.9);
  });

  test('persists and restores mini-player geometry and opacity', () async {
    const preferences = MiniPlayerPreferences(
      left: -180,
      top: 96,
      width: 520,
      height: 300,
      opacity: 0.65,
    );
    await preferenceStore.save(preferences);
    await database.close();
    database = await localDatabase.open();
    preferenceStore = SqliteMiniPlayerPreferenceStore(
      localDatabase: localDatabase,
      database: database,
    );

    final restored = await preferenceStore.load();
    expect(restored.left, -180);
    expect(restored.top, 96);
    expect(restored.width, 520);
    expect(restored.height, 300);
    expect(restored.opacity, 0.65);
  });
}