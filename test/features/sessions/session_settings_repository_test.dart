import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SessionSettingsRepository settingsRepository;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_session_settings_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    settingsRepository = SessionSettingsRepository(
      localDatabase: localDatabase,
      database: database,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('loads defaults and persists configurable Pomodoro settings', () async {
    final defaults = await settingsRepository.load();
    expect(defaults.workDurationSeconds, 25 * 60);
    expect(defaults.shortBreakDurationSeconds, 5 * 60);
    expect(defaults.longBreakDurationSeconds, 15 * 60);
    expect(defaults.longBreakInterval, 4);

    await settingsRepository.save(
      const PomodoroSettings(
        workDurationSeconds: 40 * 60,
        shortBreakDurationSeconds: 7 * 60,
        longBreakDurationSeconds: 20 * 60,
        longBreakInterval: 3,
      ),
    );
    await database.close();
    database = await localDatabase.open();
    settingsRepository = SessionSettingsRepository(
      localDatabase: localDatabase,
      database: database,
    );

    final persisted = await settingsRepository.load();
    expect(persisted.workDurationSeconds, 40 * 60);
    expect(persisted.shortBreakDurationSeconds, 7 * 60);
    expect(persisted.longBreakDurationSeconds, 20 * 60);
    expect(persisted.longBreakInterval, 3);
  });

  test('rejects non-positive durations and cycle lengths', () async {
    await expectLater(
      () => settingsRepository.save(
        const PomodoroSettings(workDurationSeconds: 0),
      ),
      throwsArgumentError,
    );
    await expectLater(
      () =>
          settingsRepository.save(const PomodoroSettings(longBreakInterval: 0)),
      throwsArgumentError,
    );
  });
}
