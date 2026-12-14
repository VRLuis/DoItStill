import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

class LocalDatabase {
  LocalDatabase({
    Directory? supportDirectory,
    DatabaseFactory? databaseFactory,
  }) : _supportDirectory = supportDirectory,
       _databaseFactory = databaseFactory ?? _desktopDatabaseFactory;

  static final DatabaseFactory _desktopDatabaseFactory =
      _createDesktopDatabaseFactory();
  static const int _schemaVersion = 1;

  final Directory? _supportDirectory;
  final DatabaseFactory _databaseFactory;

  Future<Database> open() async {
    final supportDirectory =
        _supportDirectory ?? await getApplicationSupportDirectory();
    await supportDirectory.create(recursive: true);

    final databasePath = p.join(supportDirectory.path, 'do_right_now.sqlite');
    if (await File(databasePath).exists()) {
      await _upgradeExistingDatabase(databasePath);
    }

    return _databaseFactory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onConfigure: _enableForeignKeys,
        onCreate: (database, version) async {
          for (var oldVersion = 0; oldVersion < version; oldVersion++) {
            await _applyMigration(database, oldVersion);
          }
        },
      ),
    );
  }

  Future<void> _upgradeExistingDatabase(String databasePath) async {
    final existingDatabase = sqlite.sqlite3.open(databasePath);
    late final int currentVersion;
    try {
      currentVersion = existingDatabase.userVersion;
    } finally {
      existingDatabase.dispose();
    }

    if (currentVersion > _schemaVersion) {
      throw StateError(
        'Database schema version $currentVersion is newer than the '
        'supported version $_schemaVersion.',
      );
    }

    for (var oldVersion = currentVersion;
        oldVersion < _schemaVersion;
        oldVersion++) {
      await _createMigrationBackup(databasePath, oldVersion);

      final database = await _databaseFactory.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(onConfigure: _enableForeignKeys),
      );
      try {
        await database.transaction((transaction) async {
          await _applyMigration(transaction, oldVersion);
          await transaction.execute('PRAGMA user_version = ${oldVersion + 1}');
        });
      } finally {
        await database.close();
      }
    }
  }

  Future<void> _createMigrationBackup(
    String databasePath,
    int oldVersion,
  ) async {
    final newVersion = oldVersion + 1;
    var timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    var backupPath =
        '$databasePath.backup-v$oldVersion-to-v$newVersion-$timestamp.sqlite';
    while (await File(backupPath).exists()) {
      timestamp++;
      backupPath =
          '$databasePath.backup-v$oldVersion-to-v$newVersion-$timestamp.sqlite';
    }

    final source = sqlite.sqlite3.open(databasePath);
    final backup = sqlite.sqlite3.open(backupPath);
    try {
      await source.backup(backup).drain();
    } finally {
      backup.dispose();
      source.dispose();
    }
  }

  Future<void> _enableForeignKeys(Database database) async {
    await database.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _applyMigration(
    DatabaseExecutor database,
    int oldVersion,
  ) async {
    switch (oldVersion) {
      case 0:
        await _createSchemaV1(database);
      default:
        throw StateError('No migration is defined from schema $oldVersion.');
    }
  }

  Future<void> _createSchemaV1(DatabaseExecutor database) async {
    final statements = [
      '''
      CREATE TABLE task_statuses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0),
        sort_order INTEGER NOT NULL
      )
      ''',
      '''
      CREATE TABLE projects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0),
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL CHECK (length(trim(title)) > 0),
        status_id INTEGER NOT NULL REFERENCES task_statuses(id) ON DELETE RESTRICT,
        priority TEXT NOT NULL DEFAULT 'medium'
          CHECK (priority IN ('high', 'medium', 'low')),
        due_date TEXT,
        reminder_at TEXT,
        project_id INTEGER REFERENCES projects(id) ON DELETE RESTRICT,
        archived_at TEXT,
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE notes (
        task_id INTEGER PRIMARY KEY REFERENCES tasks(id) ON DELETE CASCADE,
        markdown TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE task_tags (
        task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (task_id, tag_id)
      )
      ''',
      '''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL,
        task_title TEXT NOT NULL,
        mode TEXT NOT NULL CHECK (
          mode IN ('pomodoro_work', 'short_break', 'long_break', 'stopwatch', 'countdown')
        ),
        target_seconds INTEGER,
        status TEXT NOT NULL CHECK (status IN ('running', 'paused', 'completed')),
        started_at TEXT NOT NULL,
        active_since TEXT,
        ended_at TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0 CHECK (elapsed_seconds >= 0),
        CHECK (
          (mode = 'stopwatch' AND target_seconds IS NULL) OR
          (mode <> 'stopwatch' AND target_seconds IS NOT NULL AND target_seconds > 0)
        ),
        CHECK (
          (status = 'running' AND active_since IS NOT NULL AND ended_at IS NULL) OR
          (status = 'paused' AND active_since IS NULL AND ended_at IS NULL) OR
          (status = 'completed' AND active_since IS NULL AND ended_at IS NOT NULL)
        )
      )
      ''',
    ];

    for (final statement in statements) {
      await database.execute(statement);
    }

    await database.insert('task_statuses', {'name': 'To do', 'sort_order': 0});
    await database.insert('task_statuses', {
      'name': 'In progress',
      'sort_order': 1,
    });
    await database.insert('task_statuses', {'name': 'Done', 'sort_order': 2});
  }

  static DatabaseFactory _createDesktopDatabaseFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }
}