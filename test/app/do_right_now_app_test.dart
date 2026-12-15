import 'dart:io';

import 'package:do_right_now/app/do_right_now_app.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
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

  testWidgets(
    'blocks the workspace and offers recovery for a corrupt database',
    (tester) async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_corrupt_app_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));
      final databasePath = p.join(
        temporaryDirectory.path,
        'do_right_now.sqlite',
      );
      await File(databasePath).writeAsString('not a SQLite database');

      await tester.pumpWidget(
        DoRightNowApp(
          localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
        ),
      );
      await tester.pumpAndSettle();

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
