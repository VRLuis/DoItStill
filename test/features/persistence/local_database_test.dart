import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('stores SQLite data in application support and reopens it', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_database_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    final supportDirectory = Directory(
      p.join(temporaryDirectory.path, 'application_support'),
    );
    expect(await supportDirectory.exists(), isFalse);

    final localDatabase = LocalDatabase(supportDirectory: supportDirectory);
    final database = await localDatabase.open();
    try {
      expect(
        database.path,
        p.join(supportDirectory.path, 'do_right_now.sqlite'),
      );
      await database.execute('CREATE TABLE test_data (value TEXT NOT NULL)');
      await database.insert('test_data', {'value': 'persisted'});
    } finally {
      await database.close();
    }

    final reopenedDatabase = await localDatabase.open();
    try {
      expect(await reopenedDatabase.query('test_data'), [
        {'value': 'persisted'},
      ]);
    } finally {
      await reopenedDatabase.close();
    }
  });

  test(
    'creates task and session schema while preserving deleted-task history',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_schema_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final database = await LocalDatabase(
        supportDirectory: temporaryDirectory,
      ).open();
      addTearDown(database.close);

      expect(await database.getVersion(), 1);
      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((table) => table['name']),
        containsAll([
          'task_statuses',
          'projects',
          'tags',
          'tasks',
          'notes',
          'task_tags',
          'sessions',
        ]),
      );

      final statuses = await database.query(
        'task_statuses',
        columns: ['name'],
        orderBy: 'sort_order',
      );
      expect(statuses, [
        {'name': 'To do'},
        {'name': 'In progress'},
        {'name': 'Done'},
      ]);

      final statusId = (await database.query(
        'task_statuses',
        columns: ['id'],
        where: 'name = ?',
        whereArgs: ['To do'],
      )).single['id'] as int;
      final projectId = await database.insert('projects', {'name': 'Planning'});
      final tagId = await database.insert('tags', {'name': 'Important'});
      final taskId = await database.insert('tasks', {
        'title': 'Prepare release',
        'status_id': statusId,
        'due_date': '2026-12-20',
        'reminder_at': '2026-12-19T09:30:00',
        'project_id': projectId,
      });
      await database.insert('notes', {
        'task_id': taskId,
        'markdown': '- [ ] Verify the build\n\n**Ready**',
      });
      await database.insert('task_tags', {
        'task_id': taskId,
        'tag_id': tagId,
      });
      await database.insert('sessions', {
        'task_id': taskId,
        'task_title': 'Prepare release',
        'mode': 'pomodoro_work',
        'target_seconds': 1500,
        'status': 'running',
        'started_at': '2026-12-14T09:00:00Z',
        'active_since': '2026-12-14T09:00:00Z',
      });

      await expectLater(
        database.insert('notes', {'task_id': taskId, 'markdown': 'Duplicate'}),
        throwsA(anything),
      );

      await database.delete('tasks', where: 'id = ?', whereArgs: [taskId]);
      expect(await database.query('notes'), isEmpty);
      expect(await database.query('task_tags'), isEmpty);
      expect(await database.query('sessions'), [
        {
          'id': 1,
          'task_id': taskId,
          'task_title': 'Prepare release',
          'mode': 'pomodoro_work',
          'target_seconds': 1500,
          'status': 'running',
          'started_at': '2026-12-14T09:00:00Z',
          'active_since': '2026-12-14T09:00:00Z',
          'ended_at': null,
          'elapsed_seconds': 0,
        },
      ]);
    },
  );

  test('upgrades a version-zero database without losing existing rows', () async {
    sqfliteFfiInit();
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_upgrade_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    final databasePath = p.join(
      temporaryDirectory.path,
      'do_right_now.sqlite',
    );
    final legacyDatabase = await databaseFactoryFfi.openDatabase(databasePath);
    await legacyDatabase.execute(
      'CREATE TABLE existing_data (value TEXT NOT NULL)',
    );
    await legacyDatabase.insert('existing_data', {'value': 'keep me'});
    await legacyDatabase.close();

    final upgradedDatabase = await localDatabase.open();
    try {
      expect(await upgradedDatabase.getVersion(), 1);
      expect(await upgradedDatabase.query('task_statuses'), isNotEmpty);
      expect(await upgradedDatabase.query('existing_data'), [
        {'value': 'keep me'},
      ]);
    } finally {
      await upgradedDatabase.close();
    }

    final migrationBackups = (await temporaryDirectory.list().toList())
        .whereType<File>()
        .where((file) => file.path.contains('backup-v0-to-v1-'))
        .toList();
    expect(migrationBackups, hasLength(1));

    final backupDatabase = await databaseFactoryFfi.openDatabase(
      migrationBackups.single.path,
    );
    try {
      expect(await backupDatabase.getVersion(), 0);
      expect(await backupDatabase.query('existing_data'), [
        {'value': 'keep me'},
      ]);
      expect(
        await backupDatabase.rawQuery(
          "SELECT name FROM sqlite_master WHERE name = 'task_statuses'",
        ),
        isEmpty,
      );
    } finally {
      await backupDatabase.close();
    }
  });

  test(
    'rolls back a failed migration and retains the original database',
    () async {
      sqfliteFfiInit();
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_failed_upgrade_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final databasePath = p.join(
        temporaryDirectory.path,
        'do_right_now.sqlite',
      );
      final legacyDatabase = await databaseFactoryFfi.openDatabase(
        databasePath,
      );
      await legacyDatabase.execute(
        'CREATE TABLE projects (name TEXT NOT NULL)',
      );
      await legacyDatabase.insert('projects', {'name': 'keep me'});
      await legacyDatabase.close();

      final localDatabase = LocalDatabase(
        supportDirectory: temporaryDirectory,
      );
      await expectLater(localDatabase.open(), throwsA(anything));

      final unchangedDatabase = await databaseFactoryFfi.openDatabase(
        databasePath,
      );
      try {
        expect(await unchangedDatabase.getVersion(), 0);
        expect(await unchangedDatabase.query('projects'), [
          {'name': 'keep me'},
        ]);
        expect(
          await unchangedDatabase.rawQuery(
            "SELECT name FROM sqlite_master WHERE name = 'task_statuses'",
          ),
          isEmpty,
        );
      } finally {
        await unchangedDatabase.close();
      }

      final migrationBackups = (await temporaryDirectory.list().toList())
          .whereType<File>()
          .where((file) => file.path.contains('backup-v0-to-v1-'))
          .toList();
      expect(migrationBackups, hasLength(1));

      final backupDatabase = await databaseFactoryFfi.openDatabase(
        migrationBackups.single.path,
      );
      try {
        expect(await backupDatabase.getVersion(), 0);
        expect(await backupDatabase.query('projects'), [
          {'name': 'keep me'},
        ]);
      } finally {
        await backupDatabase.close();
      }
    },
  );
}