import 'dart:io';

import 'package:do_right_now/app/do_right_now_app.dart';
import 'package:do_right_now/app/main_shell.dart';
import 'package:do_right_now/features/desktop_integrations/unavailable_desktop_integration_adapters.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:do_right_now/features/preferences/theme_preference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('shows a safe banner when the database cannot open', (
    tester,
  ) async {
    await tester.pumpWidget(
      DoRightNowApp(localDatabase: _FailingLocalDatabase()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inbox view'), findsOneWidget);
    expect(find.text(_openError.userMessage), findsOneWidget);
    expect(find.textContaining('private database details'), findsNothing);
  });

  testWidgets('uses a pointer cursor for themed buttons', (tester) async {
    await tester.pumpWidget(
      DoRightNowApp(localDatabase: _FailingLocalDatabase()),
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
      DoRightNowApp(localDatabase: _FailingLocalDatabase()),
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
    });
    addTearDown(() async {
      await tester.runAsync(() => temporaryDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoRightNowApp(
        localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
        miniPlayerPort: UnavailableMiniPlayerPort(),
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
    expect(find.text('Mini-player'), findsOneWidget);
    expect(find.text('System tray'), findsOneWidget);
    expect(find.text('Global shortcut'), findsOneWidget);
    expect(
      find.text('This desktop integration is not configured on this platform.'),
      findsNWidgets(3),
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

  testWidgets('applies and persists system, light, and dark theme choices', (
    tester,
  ) async {
    late Directory temporaryDirectory;
    await tester.runAsync(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_theme_app_test_',
      );
    });
    addTearDown(() async {
      await tester.runAsync(() => temporaryDirectory.delete(recursive: true));
    });

    await tester.pumpWidget(
      DoRightNowApp(
        localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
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
        DoRightNowApp(
          localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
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
      localDatabase = _AlreadyOpenLocalDatabase(
        supportDirectory: temporaryDirectory,
        database: database,
      );
    });
    addTearDown(() => temporaryDirectory.delete(recursive: true));

    await tester.pumpWidget(DoRightNowApp(localDatabase: localDatabase));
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
    DoRightNowApp(
      localDatabase: LocalDatabase(supportDirectory: supportDirectory),
    ),
  );
  await _pumpAppUntil(tester, find.byTooltip('Theme preference: $themeLabel'));
}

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
