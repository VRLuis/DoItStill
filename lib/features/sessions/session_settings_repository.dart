import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../persistence/local_database.dart';

class PomodoroSettings {
  const PomodoroSettings({
    this.workDurationSeconds = 25 * 60,
    this.shortBreakDurationSeconds = 5 * 60,
    this.longBreakDurationSeconds = 15 * 60,
    this.longBreakInterval = 4,
  });

  final int workDurationSeconds;
  final int shortBreakDurationSeconds;
  final int longBreakDurationSeconds;
  final int longBreakInterval;

  factory PomodoroSettings.fromRow(Map<String, Object?> row) =>
      PomodoroSettings(
        workDurationSeconds: row['work_duration_seconds']! as int,
        shortBreakDurationSeconds: row['short_break_duration_seconds']! as int,
        longBreakDurationSeconds: row['long_break_duration_seconds']! as int,
        longBreakInterval: row['long_break_interval']! as int,
      );

  Map<String, Object?> toRow() => {
    'work_duration_seconds': workDurationSeconds,
    'short_break_duration_seconds': shortBreakDurationSeconds,
    'long_break_duration_seconds': longBreakDurationSeconds,
    'long_break_interval': longBreakInterval,
  };

  void validate() {
    if (workDurationSeconds <= 0 ||
        shortBreakDurationSeconds <= 0 ||
        longBreakDurationSeconds <= 0 ||
        longBreakInterval <= 0) {
      throw ArgumentError(
        'Pomodoro durations and cycle length must be positive.',
      );
    }
  }
}

abstract interface class SessionSettingsStore {
  Future<PomodoroSettings> load();

  Future<void> save(PomodoroSettings settings);
}

class SessionSettingsRepository implements SessionSettingsStore {
  SessionSettingsRepository({
    required LocalDatabase localDatabase,
    required Database database,
  }) : _localDatabase = localDatabase,
       _database = database;

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<PomodoroSettings> load() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'session_settings',
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('Pomodoro settings are missing from the database.');
        }
        return PomodoroSettings.fromRow(rows.single);
      });

  @override
  Future<void> save(PomodoroSettings settings) {
    settings.validate();
    return _localDatabase.write(_database, (transaction) async {
      final updated = await transaction.update(
        'session_settings',
        settings.toRow(),
        where: 'id = 1',
      );
      if (updated == 0) {
        throw StateError('Pomodoro settings are missing from the database.');
      }
    });
  }
}
