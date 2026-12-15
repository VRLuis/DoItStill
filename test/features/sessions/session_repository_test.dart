import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SessionRepository sessions;
  late DateTime now;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_sessions_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    now = DateTime.utc(2026, 12, 14, 12);
    sessions = SessionRepository(
      localDatabase: localDatabase,
      database: database,
      clock: () => now,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'pause, resume, finish, and reopen without duplicating elapsed time',
    () async {
      final session = await sessions.startSession(
        taskId: 7,
        taskTitle: 'Study',
        mode: SessionMode.stopwatch,
      );
      now = now.add(const Duration(seconds: 70, milliseconds: 900));
      await sessions.pauseSession(session.id);

      expect((await sessions.getActiveSession())?.elapsedSeconds, 70);
      now = now.add(const Duration(minutes: 5));
      expect((await sessions.getActiveSession())?.elapsedAt(now), 70);

      await sessions.resumeSession(session.id);
      now = now.add(const Duration(seconds: 15));
      await sessions.finishSession(session.id);

      final completed = (await sessions.getSessionsForTask(7)).single;
      expect(completed.status, SessionStatus.completed);
      expect(completed.elapsedSeconds, 85);
      expect(completed.endedAt, now);

      await database.close();
      database = await localDatabase.open();
      sessions = SessionRepository(
        localDatabase: localDatabase,
        database: database,
        clock: () => now,
      );
      final reopened = (await sessions.getSessionsForTask(7)).single;
      expect(reopened.elapsedSeconds, 85);
      expect(reopened.status, SessionStatus.completed);
    },
  );

  test(
    'restores a running session from timestamps and bounds countdown time',
    () async {
      final session = await sessions.startSession(
        taskId: 8,
        taskTitle: 'Timed task',
        mode: SessionMode.countdown,
        targetSeconds: 30,
      );
      now = now.add(const Duration(seconds: 42));

      await database.close();
      database = await localDatabase.open();
      sessions = SessionRepository(
        localDatabase: localDatabase,
        database: database,
        clock: () => now,
      );
      final restored = await sessions.getActiveSession();
      expect(restored?.id, session.id);
      expect(restored?.elapsedAt(now), 42);
      await sessions.finishSession(session.id);
      expect((await sessions.getSessionsForTask(8)).single.elapsedSeconds, 30);
    },
  );

  test(
    'allows one running session, paused sessions, and confirmed discard',
    () async {
      final first = await sessions.startSession(
        taskId: 1,
        taskTitle: 'First task',
        mode: SessionMode.stopwatch,
      );
      await expectLater(
        sessions.startSession(
          taskId: 2,
          taskTitle: 'Second task',
          mode: SessionMode.stopwatch,
        ),
        throwsStateError,
      );

      await sessions.pauseSession(first.id);
      final second = await sessions.startSession(
        taskId: 2,
        taskTitle: 'Second task',
        mode: SessionMode.stopwatch,
      );
      await expectLater(sessions.resumeSession(first.id), throwsStateError);

      await sessions.discardSession(second.id);
      expect(await sessions.getSessionsForTask(2), isEmpty);
      await sessions.resumeSession(first.id);
      expect((await sessions.getActiveSession())?.id, first.id);
    },
  );

  test('wraps session write failures and preserves saved history', () async {
    final session = await sessions.startSession(
      taskId: 3,
      taskTitle: 'Saved session',
      mode: SessionMode.stopwatch,
    );
    await database.execute('''
      CREATE TRIGGER reject_session_update
      BEFORE UPDATE ON sessions
      BEGIN
        SELECT RAISE(ABORT, 'private session details');
      END
    ''');

    await expectLater(
      sessions.pauseSession(session.id),
      throwsA(
        isA<PersistenceException>().having(
          (error) => error.operation,
          'operation',
          PersistenceOperation.writing,
        ),
      ),
    );
    expect((await sessions.getActiveSession())?.status, SessionStatus.running);
  });
}
