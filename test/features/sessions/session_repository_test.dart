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

  test('stores and restores a session without a linked task', () async {
    final session = await sessions.startSession(
      taskId: null,
      taskTitle: 'No task',
      mode: SessionMode.pomodoroWork,
      targetSeconds: 1500,
    );

    expect(session.taskId, isNull);
    expect((await sessions.getRecentSessions()).single.taskTitle, 'No task');

    await database.close();
    database = await localDatabase.open();
    sessions = SessionRepository(
      localDatabase: localDatabase,
      database: database,
      clock: () => now,
    );

    final restored = await sessions.getActiveSession();
    expect(restored?.taskId, isNull);
    expect(restored?.taskTitle, 'No task');
  });

  test(
    'pause, resume, finish, and reopen without duplicating elapsed time',
    () async {
      final session = await sessions.startSession(
        taskId: 'task-7',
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

      final completed = (await sessions.getSessionsForTask('task-7')).single;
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
      final reopened = (await sessions.getSessionsForTask('task-7')).single;
      expect(reopened.elapsedSeconds, 85);
      expect(reopened.status, SessionStatus.completed);
    },
  );

  test(
    'restores a running session from timestamps and bounds countdown time',
    () async {
      final session = await sessions.startSession(
        taskId: 'task-8',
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
      expect(
        (await sessions.getSessionsForTask('task-8')).single.elapsedSeconds,
        30,
      );
    },
  );

  test('completes a timed session once at its exact target boundary', () async {
    final session = await sessions.startSession(
      taskId: 'task-12',
      taskTitle: 'Focus',
      mode: SessionMode.pomodoroWork,
      targetSeconds: 30,
    );
    now = now.add(const Duration(seconds: 29));
    expect(await sessions.completeTimedSessionAtTarget(session.id), isNull);

    now = now.add(const Duration(seconds: 5));
    final completed = await sessions.completeTimedSessionAtTarget(session.id);
    expect(completed?.status, SessionStatus.completed);
    expect(completed?.elapsedSeconds, 30);
    expect(
      completed?.endedAt,
      session.startedAt.add(const Duration(seconds: 30)),
    );
    expect(await sessions.getCompletedPomodoroWorkSessionCount(), 1);

    expect(await sessions.completeTimedSessionAtTarget(session.id), isNull);
    expect((await sessions.getSessionsForTask('task-12')), hasLength(1));
    expect(await sessions.getCompletedPomodoroWorkSessionCount(), 1);
  });

  test('returns recent sessions newest first and respects the limit', () async {
    for (final title in ['First', 'Second', 'Third']) {
      final session = await sessions.startSession(
        taskId: 'task-20',
        taskTitle: title,
        mode: SessionMode.stopwatch,
      );
      await sessions.finishSession(session.id);
      now = now.add(const Duration(seconds: 1));
    }

    final recentSessions = await sessions.getRecentSessions(limit: 2);
    expect(recentSessions.map((session) => session.taskTitle), [
      'Third',
      'Second',
    ]);
    expect(() => sessions.getRecentSessions(limit: 0), throwsArgumentError);
  });

  test(
    'allows one running session, paused sessions, and confirmed discard',
    () async {
      final first = await sessions.startSession(
        taskId: 'task-1',
        taskTitle: 'First task',
        mode: SessionMode.stopwatch,
      );
      await expectLater(
        sessions.startSession(
          taskId: 'task-2',
          taskTitle: 'Second task',
          mode: SessionMode.stopwatch,
        ),
        throwsStateError,
      );

      await sessions.pauseSession(first.id);
      final second = await sessions.startSession(
        taskId: 'task-2',
        taskTitle: 'Second task',
        mode: SessionMode.stopwatch,
      );
      await expectLater(sessions.resumeSession(first.id), throwsStateError);

      await sessions.discardSession(second.id);
      expect(await sessions.getSessionsForTask('task-2'), isEmpty);
      await sessions.resumeSession(first.id);
      expect((await sessions.getActiveSession())?.id, first.id);
    },
  );

  test('wraps session write failures and preserves saved history', () async {
    final session = await sessions.startSession(
      taskId: 'task-3',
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
