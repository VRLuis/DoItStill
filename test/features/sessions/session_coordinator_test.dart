import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_coordinator.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/sessions/session_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late SessionRepository sessionRepository;
  late SessionSettingsRepository settingsRepository;
  late SessionCoordinator coordinator;
  late DateTime now;

  Future<void> openRepositories() async {
    database = await localDatabase.open();
    sessionRepository = SessionRepository(
      localDatabase: localDatabase,
      database: database,
      clock: () => now,
    );
    settingsRepository = SessionSettingsRepository(
      localDatabase: localDatabase,
      database: database,
    );
    coordinator = SessionCoordinator(
      sessionStore: sessionRepository,
      settingsStore: settingsRepository,
      clock: () => now,
    );
  }

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_session_coordinator_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    now = DateTime.utc(2026, 12, 15, 10);
    await openRepositories();
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'completes countdown at its target and reconciles it only once',
    () async {
      final session = await coordinator.startSession(
        taskId: 'task-1',
        taskTitle: 'Timed task',
        mode: SessionMode.countdown,
        targetSeconds: 10,
      );
      now = now.add(const Duration(seconds: 9));
      expect(await coordinator.checkForCompletion(), isNull);

      now = now.add(const Duration(seconds: 3));
      final completion = await coordinator.checkForCompletion();
      expect(completion?.session.id, session.id);
      expect(completion?.session.elapsedSeconds, 10);
      expect(
        completion?.session.endedAt,
        session.startedAt.add(const Duration(seconds: 10)),
      );
      expect(completion?.recommendedNextMode, isNull);
      expect(await coordinator.checkForCompletion(), isNull);
    },
  );

  test(
    'paused timers do not elapse; stopwatch sessions never expire',
    () async {
      final timed = await coordinator.startSession(
        taskId: 'task-2',
        taskTitle: 'Paused task',
        mode: SessionMode.countdown,
        targetSeconds: 10,
      );
      now = now.add(const Duration(seconds: 8));
      await coordinator.pauseSession(timed.id);
      now = now.add(const Duration(minutes: 2));
      expect(await coordinator.checkForCompletion(), isNull);
      expect((await coordinator.getActiveSession())?.elapsedSeconds, 8);

      await coordinator.resumeSession(timed.id);
      now = now.add(const Duration(seconds: 2));
      expect(
        (await coordinator.checkForCompletion())?.session.elapsedSeconds,
        10,
      );

      final stopwatch = await coordinator.startSession(
        taskId: 'task-2',
        taskTitle: 'Untimed task',
        mode: SessionMode.stopwatch,
      );
      now = now.add(const Duration(days: 1));
      expect(await coordinator.checkForCompletion(), isNull);
      expect((await coordinator.getActiveSession())?.id, stopwatch.id);
    },
  );

  test(
    'recommends the configured cycle without starting the next phase',
    () async {
      for (
        var completedWorkSessions = 1;
        completedWorkSessions <= 4;
        completedWorkSessions++
      ) {
        final work = await coordinator.startSession(
          taskId: 'task-3',
          taskTitle: 'Focus task',
          mode: SessionMode.pomodoroWork,
        );
        expect(work.targetSeconds, 25 * 60);
        now = now.add(const Duration(minutes: 25));

        final completion = await coordinator.checkForCompletion();
        expect(
          completion?.recommendedNextMode,
          completedWorkSessions == 4
              ? SessionMode.longBreak
              : SessionMode.shortBreak,
        );
        expect(await coordinator.getActiveSession(), isNull);
      }

      final longBreak = await coordinator.startSession(
        taskId: 'task-3',
        taskTitle: 'Focus task',
        mode: SessionMode.longBreak,
      );
      expect(longBreak.targetSeconds, 15 * 60);
      now = now.add(const Duration(minutes: 15));
      expect(
        (await coordinator.checkForCompletion())?.recommendedNextMode,
        SessionMode.pomodoroWork,
      );
      expect(await coordinator.getActiveSession(), isNull);
    },
  );

  test('reconciles an expired running session after database reopen', () async {
    final started = now;
    final session = await coordinator.startSession(
      taskId: 'task-4',
      taskTitle: 'Recovered task',
      mode: SessionMode.countdown,
      targetSeconds: 60,
    );
    now = now.add(const Duration(seconds: 90));
    await database.close();
    await openRepositories();

    final recovered = await coordinator.reconcileOnLaunch();
    expect(recovered?.session.id, session.id);
    expect(recovered?.session.elapsedSeconds, 60);
    expect(
      recovered?.session.endedAt,
      started.add(const Duration(seconds: 60)),
    );
    expect(await coordinator.reconcileOnLaunch(), isNull);
    expect((await coordinator.getSessionsForTask('task-4')), hasLength(1));
  });
}
