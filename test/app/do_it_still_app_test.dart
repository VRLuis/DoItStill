import 'dart:io';

import 'package:do_it_still/app/do_it_still_app.dart';
import 'package:do_it_still/app/main_shell.dart';
import 'package:do_it_still/features/desktop_integrations/unavailable_desktop_integration_adapters.dart';
import 'package:do_it_still/features/persistence/local_database.dart';
import 'package:do_it_still/features/sessions/session_coordinator.dart';
import 'package:do_it_still/features/sessions/session_repository.dart';
import 'package:do_it_still/features/sessions/session_settings_repository.dart';
import 'package:do_it_still/features/tasks/task_repository.dart';
import 'package:do_it_still/features/preferences/theme_preference.dart';
import 'package:do_it_still/features/preferences/vault_location_preference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('shows a safe banner when the database cannot open', (
    tester,
  ) async {
    await tester.pumpWidget(
      DoItStillApp(localDatabase: _FailingLocalDatabase()),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'DoItStill',
    );
    expect(find.text('DoItStill'), findsOneWidget);
    expect(find.text('Inbox view'), findsOneWidget);
    expect(find.text(_openError.userMessage), findsOneWidget);
    expect(find.textContaining('private database details'), findsNothing);
  });

  testWidgets('uses a pointer cursor for themed buttons', (tester) async {
    await tester.pumpWidget(
      DoItStillApp(localDatabase: _FailingLocalDatabase()),
    );
    final theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;
    final buttonStyles = [
      theme.textButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.elevatedButtonTheme.style,
      theme.filledButtonTheme.style,
      theme.iconButtonTheme.style,
    ];

    for (final style in buttonStyles) {
      expect(
        style?.mouseCursor?.resolve(const <WidgetState>{}),
        SystemMouseCursors.click,
      );
    }
  });

  testWidgets('uses pointer cursors for clickable controls and sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      DoItStillApp(localDatabase: _FailingLocalDatabase()),
    );
    final theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;

    expect(
      theme.checkboxTheme.mouseCursor?.resolve(const <WidgetState>{}),
      SystemMouseCursors.click,
    );
    expect(
      theme.switchTheme.mouseCursor?.resolve(const <WidgetState>{}),
      SystemMouseCursors.click,
    );
    expect(theme.listTileTheme.mouseCursor, WidgetStateMouseCursor.clickable);

    await tester.pumpWidget(const MaterialApp(home: MainShell()));
    expect(find.byKey(const Key('doitstill-logo')), findsOneWidget);
    final inboxCursor = tester.widget<MouseRegion>(
      find.byKey(const Key('navigation-destination-cursor-Inbox')),
    );
    expect(inboxCursor.cursor, SystemMouseCursors.click);
  });

  testWidgets('shows unavailable desktop integration fallbacks', (
    tester,
  ) async {
    late Directory temporaryDirectory;
    await tester.runAsync(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_integrations_app_test_',
      );
      await _rememberVault(temporaryDirectory);
    });
    addTearDown(() async {
      await tester.runAsync(() => temporaryDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
        systemTrayPort: UnavailableSystemTrayPort(),
        globalShortcutPort: UnavailableGlobalShortcutPort(),
      ),
    );
    await _pumpAppUntil(tester, find.byTooltip('Desktop integration status'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Desktop integration status'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Mini-player'), findsNothing);
    expect(find.text('System tray'), findsOneWidget);
    expect(find.text('Global shortcut'), findsOneWidget);
    expect(
      find.text('This desktop integration is not configured on this platform.'),
      findsNWidgets(2),
    );
    expect(
      find.text(
        'Desktop notifications are supported on Windows and Linux only.',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  testWidgets('cancelling initial vault setup preserves SQLite work data', (
    tester,
  ) async {
    late Directory supportDirectory;
    late Directory vaultDirectory;
    late _FixedVaultPicker picker;
    await tester.runAsync(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_cancel_vault_setup_test_',
      );
      vaultDirectory = await _seedLegacyData(supportDirectory);
      await Directory(p.join(vaultDirectory.path, 'Tasks'))
          .delete(recursive: true);
      await Directory(p.join(vaultDirectory.path, 'Projects'))
          .delete(recursive: true);
      picker = _FixedVaultPicker(vaultDirectory.path);
    });
    addTearDown(() async {
      await tester.runAsync(() => supportDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: supportDirectory),
        vaultDirectoryPicker: picker,
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
      ),
    );
    await _pumpAppUntil(
      tester,
      find.byKey(const Key('vault-choose-folder-button')),
    );
    expect(find.text('Connect a Markdown vault'), findsOneWidget);
    expect(find.byKey(const Key('doitstill-logo')), findsOneWidget);
    expect(find.textContaining('without a backup'), findsOneWidget);

    final chooseVaultButton = find.byKey(
      const Key('vault-choose-folder-button'),
    );
    await tester.ensureVisible(chooseVaultButton);
    await tester.tap(chooseVaultButton);
    await tester.pump();
    expect(picker.callCount, 1);
    await _pumpAppUntil(
      tester,
      find.byKey(const Key('vault-cleanup-confirmation')),
    );
    await tester.tap(find.byKey(const Key('vault-cancel-cleanup-button')));
    await tester.pumpAndSettle();
    expect(find.text('Connect a Markdown vault'), findsOneWidget);

    late List<Map<String, Object?>> taskRows;
    late List<Map<String, Object?>> sessionRows;
    late Map<String, Object?> settings;
    late bool tasksFolderExists;
    late bool projectsFolderExists;
    await tester.runAsync(() async {
      tasksFolderExists = await Directory(p.join(vaultDirectory.path, 'Tasks'))
          .exists();
      projectsFolderExists = await Directory(
        p.join(vaultDirectory.path, 'Projects'),
      ).exists();
      final database = await LocalDatabase(supportDirectory: supportDirectory)
          .open();
      try {
        taskRows = await database.query('tasks');
        sessionRows = await database.query('sessions');
        settings = (await database.query('app_settings')).single;
      } finally {
        await database.close();
      }
    });
    expect(taskRows, hasLength(1));
    expect(sessionRows, hasLength(1));
    expect(settings['vault_path'], isNull);
    expect(settings['vault_setup_completed'], 0);
    expect(settings['theme_preference'], 'dark');
    expect(tasksFolderExists, isFalse);
    expect(projectsFolderExists, isFalse);
  });

  testWidgets('shows recovery instead of falling back to SQLite tasks', (
    tester,
  ) async {
    late Directory supportDirectory;
    late Directory missingVault;
    await tester.runAsync(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_unavailable_vault_test_',
      );
      await _seedLegacyData(supportDirectory);
      missingVault = Directory(p.join(supportDirectory.path, 'missing-vault'));
      final database = await LocalDatabase(supportDirectory: supportDirectory)
          .open();
      try {
        await database.update('app_settings', {
          'vault_path': missingVault.path,
        }, where: 'id = 1');
      } finally {
        await database.close();
      }
    });
    addTearDown(() async {
      await tester.runAsync(() => supportDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: supportDirectory),
        vaultTaskStoreFactory: _unavailableVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
      ),
    );
    await _pumpAppUntil(
      tester,
      find.byKey(const Key('vault-choose-folder-button')),
    );

    expect(find.text('Markdown vault unavailable'), findsOneWidget);
    expect(
      find.textContaining('The saved vault could not be opened'),
      findsOneWidget,
    );
    expect(find.text('Old local task'), findsNothing);
  });

  testWidgets('confirms cleanup, opens the selected vault, and remembers it', (
    tester,
  ) async {
    late Directory supportDirectory;
    late Directory vaultDirectory;
    await tester.runAsync(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_confirm_vault_setup_test_',
      );
      vaultDirectory = await _seedLegacyData(supportDirectory);
    });
    addTearDown(() async {
      await tester.runAsync(() => supportDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: supportDirectory),
        vaultDirectoryPicker: _FixedVaultPicker(vaultDirectory.path),
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
      ),
    );
    await _pumpAppUntil(
      tester,
      find.byKey(const Key('vault-choose-folder-button')),
    );
    final chooseVaultButton = find.byKey(
      const Key('vault-choose-folder-button'),
    );
    await tester.ensureVisible(chooseVaultButton);
    await tester.tap(chooseVaultButton);
    await _pumpAppUntil(
      tester,
      find.byKey(const Key('vault-cleanup-confirmation')),
    );
    await tester.tap(find.byKey(const Key('vault-confirm-cleanup-button')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pump();
    final workspaceList = find.byKey(const Key('task-archived-toggle'));
    await _pumpAppUntil(tester, workspaceList);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );

    late List<Map<String, Object?>> sessionRows;
    late Map<String, Object?> settings;
    late List<String> tableNames;
    await tester.runAsync(() async {
      final database = await LocalDatabase(supportDirectory: supportDirectory)
          .open();
      try {
        sessionRows = await database.query('sessions');
        settings = (await database.query('app_settings')).single;
        tableNames = (await database.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        )).map((row) => row['name']! as String).toList();
      } finally {
        await database.close();
      }
    });
    late bool statusesFileExists;
    late List<File> migrationBackups;
    await tester.runAsync(() async {
      statusesFileExists = await File(
        p.join(vaultDirectory.path, 'Projects', 'Statuses.md'),
      ).exists();
      migrationBackups = (await supportDirectory.list().toList())
          .whereType<File>()
          .where((file) => file.path.contains('.backup-v'))
          .toList();
    });
    expect(sessionRows, isEmpty);
    expect(settings['vault_path'], vaultDirectory.path);
    expect(settings['vault_setup_completed'], 1);
    expect(settings['theme_preference'], 'dark');
    expect(tableNames, isNot(contains('tasks')));
    expect(statusesFileExists, isTrue);
    expect(migrationBackups, isEmpty);

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: supportDirectory),
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
      ),
    );
    await _pumpAppUntil(tester, find.byKey(const Key('task-archived-toggle')));
    expect(find.text('Connect a Markdown vault'), findsNothing);
  });

  testWidgets('applies and persists system, light, and dark theme choices', (
    tester,
  ) async {
    late Directory temporaryDirectory;
    await tester.runAsync(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_theme_app_test_',
      );
      await _rememberVault(temporaryDirectory);
    });
    addTearDown(() async {
      await tester.runAsync(() => temporaryDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
      ),
    );
    await _pumpAppUntil(tester, find.byTooltip('Theme preference: System'));
    expect(_themeMode(tester), ThemeMode.system);

    await _selectTheme(tester, 'System', 'Light');
    expect(_themeMode(tester), ThemeMode.light);

    await _restartApp(tester, temporaryDirectory, 'Light');
    expect(_themeMode(tester), ThemeMode.light);

    await _selectTheme(tester, 'Light', 'Dark');
    expect(_themeMode(tester), ThemeMode.dark);

    await _restartApp(tester, temporaryDirectory, 'Dark');
    expect(_themeMode(tester), ThemeMode.dark);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  testWidgets(
    'blocks the workspace and offers recovery for a corrupt database',
    (tester) async {
      late Directory temporaryDirectory;
      await tester.runAsync(() async {
        temporaryDirectory = await Directory.systemTemp.createTemp(
          'do_right_now_corrupt_app_test_',
        );
      });
      addTearDown(() async {
        await tester.runAsync(() => temporaryDirectory.delete(recursive: true));
      });
      final databasePath = p.join(
        temporaryDirectory.path,
        'do_right_now.sqlite',
      );
      await tester.runAsync(
        () => File(databasePath).writeAsString('not a SQLite database'),
      );

      await tester.pumpWidget(
        DoItStillApp(
          localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
          vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
        ),
      );
      await _pumpAppUntil(tester, find.text('Local data recovery required'));

      expect(find.text('Local data recovery required'), findsOneWidget);
      expect(find.text('Inbox view'), findsNothing);
      expect(find.text('Open recovery options'), findsOneWidget);

      await tester.tap(find.text('Open recovery options'));
      await tester.pumpAndSettle();
      expect(find.text('Restore a known-good backup'), findsOneWidget);
      expect(find.text('Restore from a JSON export'), findsOneWidget);
      expect(find.text('Export recoverable data'), findsOneWidget);
    },
  );

  testWidgets('shows one recovery notice for a session expired while closed', (
    tester,
  ) async {
    late Directory temporaryDirectory;
    late Database database;
    late LocalDatabase localDatabase;
    await tester.runAsync(() async {
      temporaryDirectory = Directory.systemTemp.createTempSync(
        'do_right_now_expired_session_app_test_',
      );
      final seedingDatabase = LocalDatabase(
        supportDirectory: temporaryDirectory,
      );
      database = await seedingDatabase.open();
      final taskRepository = TaskRepository(
        localDatabase: seedingDatabase,
        database: database,
      );
      final task = await taskRepository.createTask(title: 'Recovered focus');
      final sessionRepository = SessionRepository(
        localDatabase: seedingDatabase,
        database: database,
        clock: () => DateTime.utc(2000),
      );
      await sessionRepository.startSession(
        taskId: task.id,
        taskTitle: task.title,
        mode: SessionMode.pomodoroWork,
        targetSeconds: 60,
      );
      final vaultDirectory = Directory(
        p.join(temporaryDirectory.path, 'vault'),
      );
      await vaultDirectory.create();
      await database.update('app_settings', {
        'vault_path': vaultDirectory.path,
        'vault_setup_completed': 1,
      }, where: 'id = 1');
      localDatabase = _AlreadyOpenLocalDatabase(
        supportDirectory: temporaryDirectory,
        database: database,
      );
    });
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    await tester.pumpWidget(
      DoItStillApp(
        localDatabase: localDatabase,
        vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
      ),
    );
    for (var index = 0; index < 10; index++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.textContaining('A session completed while you were away.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Next: Short break. Start it when ready.'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}

ThemeMode _themeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

Future<void> _selectTheme(
  WidgetTester tester,
  String currentLabel,
  String nextLabel,
) async {
  await tester.tap(find.byTooltip('Theme preference: $currentLabel'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(
    find.widgetWithText(CheckedPopupMenuItem<AppThemePreference>, nextLabel),
  );
  await _pumpAppUntil(tester, find.byTooltip('Theme preference: $nextLabel'));
}

Future<void> _restartApp(
  WidgetTester tester,
  Directory supportDirectory,
  String themeLabel,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpWidget(
    DoItStillApp(
      localDatabase: LocalDatabase(supportDirectory: supportDirectory),
      vaultTaskStoreFactory: _emptyVaultTaskStoreFactory,
      sessionCoordinatorFactory: _emptySessionCoordinatorFactory,
    ),
  );
  await _pumpAppUntil(tester, find.byTooltip('Theme preference: $themeLabel'));
}

Future<void> _rememberVault(Directory supportDirectory) async {
  final vaultDirectory = Directory(p.join(supportDirectory.path, 'vault'));
  await vaultDirectory.create(recursive: true);
  await _initializeEmptyVault(vaultDirectory);
  final database = await LocalDatabase(supportDirectory: supportDirectory)
      .open();
  try {
    await database.update('app_settings', {
      'vault_path': vaultDirectory.path,
      'vault_setup_completed': 1,
    }, where: 'id = 1');
  } finally {
    await database.close();
  }
}

Future<Directory> _seedLegacyData(Directory supportDirectory) async {
  final vaultDirectory = Directory(p.join(supportDirectory.path, 'vault'));
  await vaultDirectory.create(recursive: true);
  await _initializeEmptyVault(vaultDirectory);
  final localDatabase = LocalDatabase(supportDirectory: supportDirectory);
  final database = await localDatabase.open();
  try {
    final tasks = TaskRepository(
      localDatabase: localDatabase,
      database: database,
    );
    final task = await tasks.createTask(
      title: 'Old local task',
      note: 'This data should remain until confirmation.',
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
    }, where: 'id = 1');
    await database.update('session_settings', {
      'work_duration_seconds': 1800,
    }, where: 'id = 1');
  } finally {
    await database.close();
  }
  return vaultDirectory;
}

Future<void> _initializeEmptyVault(Directory vaultDirectory) async {
  await Directory(p.join(vaultDirectory.path, 'Tasks')).create(recursive: true);
  final projectsDirectory = Directory(p.join(vaultDirectory.path, 'Projects'));
  await projectsDirectory.create(recursive: true);
  await File(p.join(projectsDirectory.path, 'Statuses.md')).writeAsString('''
# Task statuses

## Statuses

- To do
  id:: todo
  sort-order:: 0

- In progress
  id:: in-progress
  sort-order:: 1

- Done
  id:: done
  sort-order:: 2
''');
}

TaskStore _emptyVaultTaskStoreFactory(Directory _) => _EmptyVaultTaskStore();

TaskStore _unavailableVaultTaskStoreFactory(Directory directory) =>
    throw FileSystemException('Vault is unavailable.', directory.path);

SessionCoordinator _emptySessionCoordinatorFactory() => SessionCoordinator(
  sessionStore: _EmptySessionStore(),
  settingsStore: _EmptySessionSettingsStore(),
);

Future<void> _pumpAppUntil(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 10 && finder.evaluate().isEmpty; frame++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

const _openError = PersistenceException(
  operation: PersistenceOperation.opening,
  cause: 'private database details',
);

class _FailingLocalDatabase extends LocalDatabase {
  _FailingLocalDatabase() : super(databaseFactory: databaseFactoryFfi);

  @override
  Future<Database> open() async => throw _openError;
}

class _AlreadyOpenLocalDatabase extends LocalDatabase {
  _AlreadyOpenLocalDatabase({
    required super.supportDirectory,
    required Database database,
  }) : _database = database;

  final Database _database;

  @override
  Future<Database> open() async => _database;
}

class _FixedVaultPicker implements VaultDirectoryPicker {
  _FixedVaultPicker(this.path);

  final String path;
  var callCount = 0;

  @override
  Future<String?> pickDirectory({String? initialDirectory}) {
    callCount++;
    return Future.value(path);
  }
}

class _EmptyVaultTaskStore implements TaskStore {
  static const _statuses = [
    TaskStatus(id: 'todo', name: 'To do', sortOrder: 0),
    TaskStatus(id: 'in-progress', name: 'In progress', sortOrder: 1),
    TaskStatus(id: 'done', name: 'Done', sortOrder: 2),
  ];

  @override
  Future<void> refresh() async {}

  @override
  Future<List<ProjectRecord>> getProjects() async => const [];

  @override
  Future<ProjectRecord> createProject({required String name}) async =>
      ProjectRecord(id: 'project', name: name);

  @override
  Future<void> updateProjectView(
    String projectId, {
    required ProjectViewMode viewMode,
  }) async {}

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<ProjectSectionRecord>> getProjectSections(
    String projectId,
  ) async => const [];

  @override
  Future<ProjectSectionRecord> createProjectSection({
    required String projectId,
    required String name,
  }) async => ProjectSectionRecord(
    id: 'section',
    projectId: projectId,
    name: name,
    sortOrder: 0,
  );

  @override
  Future<void> updateProjectSection(
    String sectionId, {
    required String name,
  }) async {}

  @override
  Future<void> deleteProjectSection(
    String sectionId, {
    String? moveTasksToSectionId,
  }) async {}

  @override
  Future<List<TaskStatus>> getStatuses() async => _statuses;

  @override
  Future<List<TaskRecord>> getTasks({bool includeArchived = false}) async =>
      const [];

  @override
  Future<TaskRecord?> getTask(String taskId) async => null;

  @override
  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    String? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
    String? projectId,
    String? projectSectionId,
  }) async {
    final selectedStatus = _statuses.firstWhere(
      (status) => status.id == (statusId ?? _statuses.first.id),
    );
    return TaskRecord(
      id: 'task',
      title: title,
      statusId: selectedStatus.id,
      statusName: selectedStatus.name,
      priority: priority,
      note: note,
      isArchived: false,
      dueDate: dueDate,
      projectId: projectId,
      projectName: projectName,
      projectSectionId: projectSectionId,
    );
  }

  @override
  Future<void> updateTask(
    String taskId, {
    String? title,
    String? statusId,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    String? projectName,
    bool clearProject = false,
    String? projectSectionId,
    List<String>? tags,
  }) async {}

  @override
  Future<void> saveNote(String taskId, String markdown) async {}

  @override
  Future<void> setArchived(String taskId, {required bool archived}) async {}

  @override
  Future<void> deleteTask(String taskId) async {}
}

class _EmptySessionStore implements SessionStore {
  final List<SessionRecord> _sessions = [];
  var _nextId = 1;

  @override
  Future<SessionRecord?> getActiveSession() async => null;

  @override
  Future<List<SessionRecord>> getSessionsForTask(String taskId) async =>
      _sessions.where((session) => session.taskId == taskId).toList();

  @override
  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) async =>
      _sessions.reversed.take(limit).toList();

  @override
  Future<int> getCompletedPomodoroWorkSessionCount() async => 0;

  @override
  Future<SessionRecord> startSession({
    required String? taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    final now = DateTime.now().toUtc();
    final session = SessionRecord(
      id: _nextId++,
      taskId: taskId,
      taskTitle: taskTitle,
      mode: mode,
      status: SessionStatus.running,
      startedAt: now,
      activeSince: now,
      targetSeconds: targetSeconds,
      elapsedSeconds: 0,
    );
    _sessions.add(session);
    return session;
  }

  @override
  Future<void> pauseSession(int sessionId) async {}

  @override
  Future<void> resumeSession(int sessionId) async {}

  @override
  Future<void> finishSession(int sessionId) async {}

  @override
  Future<SessionRecord?> completeTimedSessionAtTarget(int sessionId) async =>
      null;

  @override
  Future<void> discardSession(int sessionId) async {}
}

class _EmptySessionSettingsStore implements SessionSettingsStore {
  @override
  Future<PomodoroSettings> load() async => const PomodoroSettings();

  @override
  Future<void> save(PomodoroSettings settings) async {}
}
