import 'dart:convert';
import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/persistence/sqlite_vault_location_preference_store.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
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
    'reports read failures with a safe message and preserves stored data',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_read_failure_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      addTearDown(database.close);
      await database.execute(
        'CREATE TABLE recovery_data (value TEXT NOT NULL)',
      );
      await database.insert('recovery_data', {'value': 'keep me'});

      await expectLater(
        localDatabase.read(
          database,
          (executor) => executor.query('missing_table'),
        ),
        throwsA(
          isA<PersistenceException>()
              .having(
                (error) => error.operation,
                'operation',
                PersistenceOperation.reading,
              )
              .having(
                (error) => error.userMessage,
                'user message',
                contains('could not be read'),
              ),
        ),
      );
      expect(await database.query('recovery_data'), [
        {'value': 'keep me'},
      ]);
    },
  );

  test(
    'rolls back failed writes and reports that no partial changes were applied',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_write_failure_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      addTearDown(database.close);
      await database.execute(
        'CREATE TABLE recovery_data (value TEXT NOT NULL)',
      );
      await database.insert('recovery_data', {'value': 'original'});

      await expectLater(
        localDatabase.write(database, (transaction) async {
          await transaction.update('recovery_data', {'value': 'partial'});
          await transaction.execute('INSERT INTO missing_table VALUES (1)');
        }),
        throwsA(
          isA<PersistenceException>()
              .having(
                (error) => error.operation,
                'operation',
                PersistenceOperation.writing,
              )
              .having(
                (error) => error.userMessage,
                'user message',
                contains('No partial changes'),
              ),
        ),
      );
      expect(await database.query('recovery_data'), [
        {'value': 'original'},
      ]);
    },
  );

  test(
    'creates task and session schema while preserving deleted-task history',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_schema_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final database = await LocalDatabase(supportDirectory: temporaryDirectory)
          .open();
      addTearDown(database.close);

      expect(await database.getVersion(), 11);
      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((table) => table['name']),
        containsAll([
          'task_statuses',
          'projects',
          'project_sections',
          'tags',
          'tasks',
          'notes',
          'task_tags',
          'sessions',
          'session_settings',
          'app_settings',
        ]),
      );
      expect(
        (await database.rawQuery('PRAGMA table_info(projects)'))
            .map((column) => column['name']),
        contains('view_mode'),
      );
      expect(await database.query('session_settings'), [
        {
          'id': 1,
          'work_duration_seconds': 1500,
          'short_break_duration_seconds': 300,
          'long_break_duration_seconds': 900,
          'long_break_interval': 4,
        },
      ]);
      expect(await database.query('app_settings'), [
        {
          'id': 1,
          'theme_preference': 'system',
          'notifications_enabled': 0,
          'mini_player_left': null,
          'mini_player_top': null,
          'mini_player_width': 380,
          'mini_player_height': 220,
          'mini_player_opacity': 0.9,
          'global_shortcut': 'Ctrl+Shift+N',
          'vault_path': null,
          'vault_setup_completed': 0,
        },
      ]);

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

      final statusId =
          (await database.query(
                'task_statuses',
                columns: ['id'],
                where: 'name = ?',
                whereArgs: ['To do'],
              )).single['id']
              as int;
      final projectId = await database.insert('projects', {'name': 'Planning'});
      expect(
        (await database.query(
          'projects',
          columns: ['view_mode'],
          where: 'id = ?',
          whereArgs: [projectId],
        )).single['view_mode'],
        'list',
      );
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
      await database.insert('task_tags', {'task_id': taskId, 'tag_id': tagId});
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
          'task_id': taskId.toString(),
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

  test(
    'upgrades a version-zero database without losing existing rows',
    () async {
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
      final legacyDatabase = await databaseFactoryFfi.openDatabase(
        databasePath,
      );
      await legacyDatabase.execute(
        'CREATE TABLE existing_data (value TEXT NOT NULL)',
      );
      await legacyDatabase.insert('existing_data', {'value': 'keep me'});
      await legacyDatabase.close();

      final upgradedDatabase = await localDatabase.open();
      try {
        expect(await upgradedDatabase.getVersion(), 11);
        expect(await upgradedDatabase.query('task_statuses'), isNotEmpty);
        expect(await upgradedDatabase.query('existing_data'), [
          {'value': 'keep me'},
        ]);
      } finally {
        await upgradedDatabase.close();
      }

      final migrationBackups = (await temporaryDirectory.list().toList())
          .whereType<File>()
          .where((file) => file.path.contains('.backup-v'))
          .toList();
      expect(migrationBackups, isEmpty);
    },
  );

  test('migrates integer session task links to stable text IDs', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_session_task_id_migration_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    var database = await localDatabase.open();
    await database.execute('DROP TABLE sessions');
    await database.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title TEXT NOT NULL,
        mode TEXT NOT NULL,
        target_seconds INTEGER,
        status TEXT NOT NULL,
        started_at TEXT NOT NULL,
        active_since TEXT,
        ended_at TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await database.insert('sessions', {
      'task_id': 42,
      'task_title': 'Historical task',
      'mode': 'stopwatch',
      'status': 'completed',
      'started_at': '2026-12-14T09:00:00Z',
      'ended_at': '2026-12-14T09:25:00Z',
      'elapsed_seconds': 1500,
    });
    await database.insert('sessions', {
      'task_id': null,
      'task_title': 'Standalone session',
      'mode': 'stopwatch',
      'status': 'completed',
      'started_at': '2026-12-14T10:00:00Z',
      'ended_at': '2026-12-14T10:10:00Z',
      'elapsed_seconds': 600,
    });
    await database.execute('PRAGMA user_version = 9');
    await database.close();

    database = await localDatabase.open();
    try {
      expect(await database.getVersion(), 11);
      final sessions = await database.query('sessions', orderBy: 'id');
      expect(sessions.map((row) => row['task_id']), ['42', null]);
      expect(sessions.map((row) => row['task_title']), [
        'Historical task',
        'Standalone session',
      ]);
      final sessionColumns = await database.rawQuery(
        'PRAGMA table_info(sessions)',
      );
      expect(
        sessionColumns.singleWhere(
          (column) => column['name'] == 'task_id',
        )['type'],
        'TEXT',
      );
    } finally {
      await database.close();
    }
  });

  test(
    'clears task and session data once while retaining app settings',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_initial_vault_cleanup_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      addTearDown(database.close);
      final tasks = TaskRepository(
        localDatabase: localDatabase,
        database: database,
      );
      final task = await tasks.createTask(
        title: 'Old SQLite task',
        note: 'This will be cleared.',
      );
      final sessions = SessionRepository(
        localDatabase: localDatabase,
        database: database,
      );
      await sessions.startSession(
        taskId: task.id,
        taskTitle: task.title,
        mode: SessionMode.stopwatch,
      );
      await database.update('app_settings', {
        'theme_preference': 'dark',
        'notifications_enabled': 1,
      }, where: 'id = 1');
      await database.update('session_settings', {
        'work_duration_seconds': 1800,
      }, where: 'id = 1');

      final vaultPreferences = SqliteVaultLocationPreferenceStore(
        localDatabase: localDatabase,
        database: database,
      );
      expect(await vaultPreferences.loadVaultPath(), isNull);
      expect(await vaultPreferences.hasCompletedInitialSetup(), isFalse);
      await vaultPreferences.completeInitialSetup('/vault');

      expect(await vaultPreferences.loadVaultPath(), '/vault');
      expect(await vaultPreferences.hasCompletedInitialSetup(), isTrue);
      expect(await database.query('sessions'), isEmpty);
      expect((await database.query('app_settings')).single, {
        'id': 1,
        'theme_preference': 'dark',
        'notifications_enabled': 1,
        'mini_player_left': null,
        'mini_player_top': null,
        'mini_player_width': 380,
        'mini_player_height': 220,
        'mini_player_opacity': 0.9,
        'global_shortcut': 'Ctrl+Shift+N',
        'vault_path': '/vault',
        'vault_setup_completed': 1,
      });
      expect(
        (await database.query('session_settings'))
            .single['work_duration_seconds'],
        1800,
      );
      final remainingTableNames = (await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((row) => row['name']).toSet();
      expect(
        remainingTableNames.intersection({
          'tasks',
          'notes',
          'tags',
          'projects',
          'project_sections',
          'task_tags',
          'task_statuses',
        }),
        isEmpty,
      );

      await sessions.startSession(
        taskId: 'markdown-task-id',
        taskTitle: 'New Markdown task',
        mode: SessionMode.stopwatch,
      );
      await expectLater(
        vaultPreferences.completeInitialSetup('/another-vault'),
        throwsA(isA<StateError>()),
      );
      expect(await database.query('sessions'), hasLength(1));
      final migrationBackups = (await temporaryDirectory.list().toList())
          .whereType<File>()
          .where((file) => file.path.contains('.backup-v'));
      expect(migrationBackups, isEmpty);

      final exportPath = p.join(temporaryDirectory.path, 'active-data.json');
      await localDatabase.exportJson(database, exportPath);
      final export = jsonDecode(
        await File(exportPath).readAsString(),
      ) as Map<String, dynamic>;
      expect((export['tables'] as Map<String, dynamic>).keys.toSet(), {
        'sessions',
        'session_settings',
        'app_settings',
      });
      await database.update('app_settings', {
        'theme_preference': 'system',
      }, where: 'id = 1');
      await localDatabase.importJson(exportPath, database: database);
      expect(
        (await database.query('app_settings')).single['theme_preference'],
        'dark',
      );
      expect(
        await database.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'tasks'",
        ),
        isEmpty,
      );
    },
  );

  test(
    'adds timer settings to version-one data without losing session history',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_timer_settings_migration_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      var database = await localDatabase.open();
      final taskId = await _insertTask(database, 'Existing task');
      await database.insert('sessions', {
        'task_id': taskId,
        'task_title': 'Existing task',
        'mode': 'pomodoro_work',
        'target_seconds': 1500,
        'status': 'completed',
        'started_at': '2026-12-14T09:00:00Z',
        'ended_at': '2026-12-14T09:25:00Z',
        'elapsed_seconds': 1500,
      });
      await database.execute('DROP TABLE session_settings');
      await database.execute('DROP TABLE app_settings');
      await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
      await database.execute('PRAGMA user_version = 1');
      await database.close();

      database = await localDatabase.open();
      try {
        expect(await database.getVersion(), 11);
        expect(
          (await database.query('tasks', columns: ['title'])).single['title'],
          'Existing task',
        );
        expect(
          (await database.query(
            'sessions',
            columns: ['elapsed_seconds'],
          )).single['elapsed_seconds'],
          1500,
        );
        expect((await database.query('session_settings')).single, {
          'id': 1,
          'work_duration_seconds': 1500,
          'short_break_duration_seconds': 300,
          'long_break_duration_seconds': 900,
          'long_break_interval': 4,
        });
        expect((await database.query('app_settings')).single, {
          'id': 1,
          'theme_preference': 'system',
          'notifications_enabled': 0,
          'mini_player_left': null,
          'mini_player_top': null,
          'mini_player_width': 380,
          'mini_player_height': 220,
          'mini_player_opacity': 0.9,
          'global_shortcut': 'Ctrl+Shift+N',
          'vault_path': null,
          'vault_setup_completed': 0,
        });
      } finally {
        await database.close();
      }
    },
  );

  test(
    'upgrades version-six data for optional task links and zero priority',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_optional_session_migration_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      var database = await localDatabase.open();
      final taskId = await _insertTask(database, 'Preserved task');
      final projectId = await database.insert('projects', {
        'name': 'Preserved project',
      });
      await database.update(
        'tasks',
        {'project_id': projectId},
        where: 'id = ?',
        whereArgs: [taskId],
      );
      final tagId = await database.insert('tags', {'name': 'Focus'});
      await database.insert('notes', {
        'task_id': taskId,
        'markdown': 'Preserve this note.',
      });
      await database.insert('task_tags', {'task_id': taskId, 'tag_id': tagId});
      await database.insert('sessions', {
        'task_id': taskId,
        'task_title': 'Preserved task',
        'mode': 'pomodoro_work',
        'target_seconds': 1500,
        'status': 'completed',
        'started_at': '2026-12-14T09:00:00Z',
        'ended_at': '2026-12-14T09:25:00Z',
        'elapsed_seconds': 1500,
      });
      await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
      await database.execute('PRAGMA user_version = 6');
      await database.close();

      database = await localDatabase.open();
      try {
        expect(await database.getVersion(), 11);
        expect(
          (await database.query('notes')).single['markdown'],
          'Preserve this note.',
        );
        expect(await database.query('task_tags'), [
          {'task_id': taskId, 'tag_id': tagId},
        ]);
        expect(
          (await database.query('sessions')).single['elapsed_seconds'],
          1500,
        );
        final projectSections = await database.query(
          'project_sections',
          where: 'project_id = ?',
          whereArgs: [projectId],
          orderBy: 'sort_order',
        );
        expect(projectSections.map((section) => section['name']), [
          'To do',
          'In progress',
          'Done',
        ]);
        final migratedTask = (await database.query(
          'tasks',
          where: 'id = ?',
          whereArgs: [taskId],
        )).single;
        expect(migratedTask['project_id'], projectId);
        expect(migratedTask['project_section_id'], projectSections.first['id']);
        expect(
          (await database.query(
            'projects',
            columns: ['view_mode'],
          )).single['view_mode'],
          'list',
        );

        await database.update(
          'tasks',
          {'priority': 'none'},
          where: 'id = ?',
          whereArgs: [taskId],
        );
        await database.insert('sessions', {
          'task_title': 'No task',
          'mode': 'pomodoro_work',
          'target_seconds': 1500,
          'status': 'running',
          'started_at': '2026-12-14T10:00:00Z',
          'active_since': '2026-12-14T10:00:00Z',
        });
        expect((await database.query('tasks')).single['priority'], 'none');
        expect(
          (await database.query(
            'sessions',
            where: 'task_id IS NULL',
          )).single['task_title'],
          'No task',
        );
      } finally {
        await database.close();
      }
    },
  );

  test(
    'adds app preferences to version-two data without losing user data',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_theme_migration_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      var database = await localDatabase.open();
      final taskId = await _insertTask(database, 'Version-two task');
      await database.insert('sessions', {
        'task_id': taskId,
        'task_title': 'Version-two task',
        'mode': 'stopwatch',
        'status': 'completed',
        'started_at': '2026-12-14T09:00:00Z',
        'ended_at': '2026-12-14T09:10:00Z',
        'elapsed_seconds': 600,
      });
      await database.update('session_settings', {
        'work_duration_seconds': 40 * 60,
      }, where: 'id = 1');
      await database.execute('DROP TABLE app_settings');
      await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
      await database.execute('PRAGMA user_version = 2');
      final versionTwoBackupPath = p.join(
        temporaryDirectory.path,
        'version-two-before-upgrade.sqlite',
      );
      final legacyDatabasePath = database.path;
      await database.close();
      await File(legacyDatabasePath).copy(versionTwoBackupPath);

      database = await localDatabase.open();
      try {
        expect(await database.getVersion(), 11);
        expect(
          (await database.query('tasks', columns: ['title'])).single['title'],
          'Version-two task',
        );
        expect(
          (await database.query(
            'sessions',
            columns: ['elapsed_seconds'],
          )).single['elapsed_seconds'],
          600,
        );
        expect(
          (await database.query('session_settings'))
              .single['work_duration_seconds'],
          40 * 60,
        );
        expect((await database.query('app_settings')).single, {
          'id': 1,
          'theme_preference': 'system',
          'notifications_enabled': 0,
          'mini_player_left': null,
          'mini_player_top': null,
          'mini_player_width': 380,
          'mini_player_height': 220,
          'mini_player_opacity': 0.9,
          'global_shortcut': 'Ctrl+Shift+N',
          'vault_path': null,
          'vault_setup_completed': 0,
        });
        expect(
          (await temporaryDirectory.list().toList()).whereType<File>().where(
            (file) => file.path.contains('backup-v2-to-v3-'),
          ),
          isEmpty,
        );

        await database.update('app_settings', {
          'theme_preference': 'dark',
        }, where: 'id = 1');
        await localDatabase.restoreBackup(
          versionTwoBackupPath,
          database: database,
        );
        expect(
          (await database.query('app_settings')).single['theme_preference'],
          'system',
        );

        const schemaTwoTables = [
          'task_statuses',
          'projects',
          'tags',
          'tasks',
          'notes',
          'task_tags',
          'sessions',
          'session_settings',
        ];
        final versionTwoTables = <String, Object?>{
          for (final table in schemaTwoTables)
            table: await database.query(table),
        };
        await database.update('app_settings', {
          'theme_preference': 'dark',
        }, where: 'id = 1');
        final versionTwoJsonPath = p.join(
          temporaryDirectory.path,
          'version-two.json',
        );
        await File(versionTwoJsonPath).writeAsString(
          jsonEncode({
            'format': 'do_right_now_database',
            'schemaVersion': 2,
            'tables': versionTwoTables,
          }),
        );
        await localDatabase.importJson(versionTwoJsonPath, database: database);
        expect(
          (await database.query('app_settings')).single['theme_preference'],
          'system',
        );
      } finally {
        await database.close();
      }
    },
  );

  test('adds notification opt-in to version-three app settings', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_notification_settings_migration_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    var database = await localDatabase.open();
    await database.update('app_settings', {
      'theme_preference': 'dark',
    }, where: 'id = 1');
    for (final column in [
      'global_shortcut',
      'mini_player_opacity',
      'mini_player_height',
      'mini_player_width',
      'mini_player_top',
      'mini_player_left',
      'notifications_enabled',
    ]) {
      await database.execute('ALTER TABLE app_settings DROP COLUMN $column');
    }
    await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
    await database.execute('PRAGMA user_version = 3');
    await database.close();

    database = await localDatabase.open();
    try {
      expect(await database.getVersion(), 11);
      expect((await database.query('app_settings')).single, {
        'id': 1,
        'theme_preference': 'dark',
        'notifications_enabled': 0,
        'mini_player_left': null,
        'mini_player_top': null,
        'mini_player_width': 380,
        'mini_player_height': 220,
        'mini_player_opacity': 0.9,
        'global_shortcut': 'Ctrl+Shift+N',
        'vault_path': null,
        'vault_setup_completed': 0,
      });
      final migrationBackups = (await temporaryDirectory.list().toList())
          .whereType<File>()
          .where((file) => file.path.contains('backup-v3-to-v4-'));
      expect(migrationBackups, isEmpty);
      expect(
        (await temporaryDirectory.list().toList()).whereType<File>().where(
          (file) => file.path.contains('backup-v4-to-v5-'),
        ),
        isEmpty,
      );
    } finally {
      await database.close();
    }
  });

  test('adds a default global shortcut to version-five app settings', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_global_shortcut_migration_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    var database = await localDatabase.open();
    await database.update('app_settings', {
      'theme_preference': 'dark',
      'notifications_enabled': 1,
      'mini_player_left': 140.0,
      'mini_player_top': 220.0,
      'mini_player_opacity': 0.75,
    }, where: 'id = 1');
    await database.execute(
      'ALTER TABLE app_settings DROP COLUMN global_shortcut',
    );
    await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
    await database.execute('PRAGMA user_version = 5');
    await database.close();

    database = await localDatabase.open();
    try {
      expect(await database.getVersion(), 11);
      expect((await database.query('app_settings')).single, {
        'id': 1,
        'theme_preference': 'dark',
        'notifications_enabled': 1,
        'mini_player_left': 140,
        'mini_player_top': 220,
        'mini_player_width': 380,
        'mini_player_height': 220,
        'mini_player_opacity': 0.75,
        'global_shortcut': 'Ctrl+Shift+N',
        'vault_path': null,
        'vault_setup_completed': 0,
      });
    } finally {
      await database.close();
    }
  });

  test(
    'restores version-one backups and JSON exports with timer defaults',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_legacy_session_settings_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      var database = await localDatabase.open();
      await _insertTask(database, 'Version-one task');
      final databasePath = database.path;
      await database.execute('DROP TABLE session_settings');
      await database.execute('DROP TABLE app_settings');
      await database.execute('ALTER TABLE projects DROP COLUMN view_mode');
      await database.execute('PRAGMA user_version = 1');
      await database.close();

      final backupPath = p.join(temporaryDirectory.path, 'version-one.sqlite');
      await File(databasePath).copy(backupPath);
      database = await localDatabase.open();
      try {
        await localDatabase.restoreBackup(backupPath, database: database);
        expect(
          (await database.query('tasks', columns: ['title'])).single['title'],
          'Version-one task',
        );
        expect((await database.query('session_settings')).single, {
          'id': 1,
          'work_duration_seconds': 1500,
          'short_break_duration_seconds': 300,
          'long_break_duration_seconds': 900,
          'long_break_interval': 4,
        });
        expect((await database.query('app_settings')).single, {
          'id': 1,
          'theme_preference': 'system',
          'notifications_enabled': 0,
          'mini_player_left': null,
          'mini_player_top': null,
          'mini_player_width': 380,
          'mini_player_height': 220,
          'mini_player_opacity': 0.9,
          'global_shortcut': 'Ctrl+Shift+N',
          'vault_path': null,
          'vault_setup_completed': 0,
        });

        const schemaOneTables = [
          'task_statuses',
          'projects',
          'tags',
          'tasks',
          'notes',
          'task_tags',
          'sessions',
        ];
        final tables = <String, Object?>{
          for (final table in schemaOneTables)
            table: await database.query(table),
        };
        final jsonPath = p.join(temporaryDirectory.path, 'version-one.json');
        await File(jsonPath).writeAsString(
          jsonEncode({
            'format': 'do_right_now_database',
            'schemaVersion': 1,
            'tables': tables,
          }),
        );

        await localDatabase.importJson(jsonPath, database: database);
        expect(
          (await database.query('tasks', columns: ['title'])).single['title'],
          'Version-one task',
        );
        expect((await database.query('session_settings')).single, {
          'id': 1,
          'work_duration_seconds': 1500,
          'short_break_duration_seconds': 300,
          'long_break_duration_seconds': 900,
          'long_break_interval': 4,
        });
        expect((await database.query('app_settings')).single, {
          'id': 1,
          'theme_preference': 'system',
          'notifications_enabled': 0,
          'mini_player_left': null,
          'mini_player_top': null,
          'mini_player_width': 380,
          'mini_player_height': 220,
          'mini_player_opacity': 0.9,
          'global_shortcut': 'Ctrl+Shift+N',
          'vault_path': null,
          'vault_setup_completed': 0,
        });
      } finally {
        await database.close();
      }
    },
  );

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

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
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
      expect(migrationBackups, isEmpty);
    },
  );

  test(
    'creates a restorable user backup and restores it transactionally',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_user_backup_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      addTearDown(database.close);
      await _insertTask(database, 'Before backup');
      await database.update('app_settings', {
        'theme_preference': 'dark',
      }, where: 'id = 1');
      final backupPath = p.join(temporaryDirectory.path, 'user-backup.sqlite');

      await localDatabase.createBackup(database, backupPath);
      expect(await File(backupPath).exists(), isTrue);

      await database.update('tasks', {'title': 'Changed after backup'});
      await database.update('app_settings', {
        'theme_preference': 'light',
      }, where: 'id = 1');
      await localDatabase.restoreBackup(backupPath, database: database);

      expect(
        (await database.query('tasks', columns: ['title'])).single['title'],
        'Before backup',
      );
      expect(
        (await database.query('app_settings')).single['theme_preference'],
        'dark',
      );
    },
  );

  test(
    'exports and imports JSON without partial changes on invalid input',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_json_transfer_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));

      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      addTearDown(database.close);
      await _insertTask(database, 'Exported task');
      await database.update('app_settings', {
        'theme_preference': 'light',
      }, where: 'id = 1');
      final exportPath = p.join(temporaryDirectory.path, 'tasks.json');

      await localDatabase.exportJson(database, exportPath);
      await database.update('tasks', {'title': 'Changed after export'});
      await database.update('app_settings', {
        'theme_preference': 'dark',
      }, where: 'id = 1');
      await localDatabase.importJson(exportPath, database: database);

      expect(
        (await database.query('tasks', columns: ['title'])).single['title'],
        'Exported task',
      );
      expect(
        (await database.query('app_settings')).single['theme_preference'],
        'light',
      );

      final invalidExportPath = p.join(temporaryDirectory.path, 'invalid.json');
      final invalidExport = jsonDecode(
        await File(exportPath).readAsString(),
      ) as Map<String, dynamic>;
      final invalidTables = invalidExport['tables'] as Map<String, dynamic>;
      final invalidTasks = invalidTables['tasks'] as List<dynamic>;
      (invalidTasks.single as Map<String, dynamic>)['title'] = '';
      await File(invalidExportPath).writeAsString(jsonEncode(invalidExport));
      await expectLater(
        localDatabase.importJson(invalidExportPath, database: database),
        throwsA(isA<PersistenceException>()),
      );
      expect(
        (await database.query('tasks', columns: ['title'])).single['title'],
        'Exported task',
      );
    },
  );

  test('preserves a damaged database and exports recoverable rows', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_corruption_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    final databasePath = p.join(temporaryDirectory.path, 'do_right_now.sqlite');
    final damagedBytes = 'not a sqlite database'.codeUnits;
    await File(databasePath).writeAsBytes(damagedBytes);

    await expectLater(
      localDatabase.open(),
      throwsA(isA<DatabaseRecoveryRequired>()),
    );
    final preservedFiles = (await temporaryDirectory.list().toList())
        .whereType<File>()
        .where((file) => file.path.contains('.damaged-'))
        .toList();
    expect(preservedFiles, hasLength(1));
    expect(await File(databasePath).readAsBytes(), damagedBytes);
    expect(await preservedFiles.single.readAsBytes(), damagedBytes);

    final exportPath = p.join(temporaryDirectory.path, 'recoverable.json');
    await localDatabase.exportRecoverableData(databasePath, exportPath);
    expect(await File(exportPath).exists(), isTrue);
  });

  test(
    'restores a known-good backup after corruption without losing the source',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_recovery_restore_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));
      final localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
      final database = await localDatabase.open();
      await _insertTask(database, 'Recoverable task');
      final backupPath = p.join(temporaryDirectory.path, 'known-good.sqlite');
      await localDatabase.createBackup(database, backupPath);
      await database.close();

      final databasePath = p.join(
        temporaryDirectory.path,
        'do_right_now.sqlite',
      );
      final damagedBytes = 'damaged original'.codeUnits;
      await File(databasePath).writeAsBytes(damagedBytes);
      await expectLater(
        localDatabase.open(),
        throwsA(isA<DatabaseRecoveryRequired>()),
      );

      await localDatabase.restoreBackup(backupPath);
      final restoredDatabase = await localDatabase.open();
      addTearDown(restoredDatabase.close);
      expect(
        (await restoredDatabase.query(
          'tasks',
          columns: ['title'],
        )).single['title'],
        'Recoverable task',
      );
      expect(
        (await temporaryDirectory.list().toList()).whereType<File>().where(
          (file) => file.path.contains('.pre-restore-'),
        ),
        isNotEmpty,
      );
    },
  );
}

Future<int> _insertTask(Database database, String title) async {
  final statuses = await database.query(
    'task_statuses',
    columns: ['id'],
    where: 'name = ?',
    whereArgs: ['To do'],
  );
  return database.insert('tasks', {
    'title': title,
    'status_id': statuses.single['id'],
  });
}
