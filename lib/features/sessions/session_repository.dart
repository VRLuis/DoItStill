import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../persistence/local_database.dart';

enum SessionMode {
  pomodoroWork('pomodoro_work'),
  shortBreak('short_break'),
  longBreak('long_break'),
  stopwatch('stopwatch'),
  countdown('countdown');

  const SessionMode(this.databaseValue);

  final String databaseValue;

  static SessionMode fromDatabaseValue(String value) =>
      SessionMode.values.firstWhere((mode) => mode.databaseValue == value);
}

enum SessionStatus { running, paused, completed }

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.taskId,
    required this.taskTitle,
    required this.mode,
    required this.status,
    required this.startedAt,
    required this.elapsedSeconds,
    this.targetSeconds,
    this.activeSince,
    this.endedAt,
  });

  final int id;
  final String? taskId;
  final String taskTitle;
  final SessionMode mode;
  final SessionStatus status;
  final DateTime startedAt;
  final DateTime? activeSince;
  final DateTime? endedAt;
  final int? targetSeconds;
  final int elapsedSeconds;

  int elapsedAt(DateTime now) {
    if (status != SessionStatus.running || activeSince == null) {
      return elapsedSeconds;
    }
    final activeSeconds = now.toUtc().difference(activeSince!).inSeconds;
    return elapsedSeconds + (activeSeconds > 0 ? activeSeconds : 0);
  }

  factory SessionRecord.fromRow(Map<String, Object?> row) => SessionRecord(
    id: row['id']! as int,
    taskId: row['task_id'] as String?,
    taskTitle: row['task_title']! as String,
    mode: SessionMode.fromDatabaseValue(row['mode']! as String),
    status: SessionStatus.values.byName(row['status']! as String),
    startedAt: DateTime.parse(row['started_at']! as String).toUtc(),
    activeSince: (row['active_since'] as String?) == null
        ? null
        : DateTime.parse(row['active_since']! as String).toUtc(),
    endedAt: (row['ended_at'] as String?) == null
        ? null
        : DateTime.parse(row['ended_at']! as String).toUtc(),
    targetSeconds: row['target_seconds'] as int?,
    elapsedSeconds: row['elapsed_seconds']! as int,
  );
}

abstract interface class SessionStore {
  Future<SessionRecord?> getActiveSession();

  Future<List<SessionRecord>> getSessionsForTask(String taskId);

  Future<List<SessionRecord>> getRecentSessions({int limit = 8});

  Future<int> getCompletedPomodoroWorkSessionCount();

  Future<SessionRecord> startSession({
    required String? taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  });

  Future<void> pauseSession(int sessionId);

  Future<void> resumeSession(int sessionId);

  Future<void> finishSession(int sessionId);

  Future<SessionRecord?> completeTimedSessionAtTarget(int sessionId);

  Future<void> discardSession(int sessionId);
}

class SessionRepository implements SessionStore {
  SessionRepository({
    required LocalDatabase localDatabase,
    required Database database,
    DateTime Function()? clock,
  }) : _localDatabase = localDatabase,
       _database = database,
       _clock = clock ?? DateTime.now;

  final LocalDatabase _localDatabase;
  final Database _database;
  final DateTime Function() _clock;

  @override
  Future<SessionRecord?> getActiveSession() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'sessions',
          where: "status IN ('running', 'paused')",
          orderBy: "CASE status WHEN 'running' THEN 0 ELSE 1 END, started_at DESC, id DESC",
          limit: 1,
        );
        return rows.isEmpty ? null : SessionRecord.fromRow(rows.single);
      });

  @override
  Future<List<SessionRecord>> getSessionsForTask(String taskId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'sessions',
          where: 'task_id = ?',
          whereArgs: [taskId],
          orderBy: 'started_at DESC, id DESC',
        );
        return rows.map(SessionRecord.fromRow).toList(growable: false);
      });

  @override
  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive.');
    }
    return _localDatabase.read(_database, (executor) async {
      final rows = await executor.query(
        'sessions',
        orderBy: 'started_at DESC, id DESC',
        limit: limit,
      );
      return rows.map(SessionRecord.fromRow).toList(growable: false);
    });
  }

  @override
  Future<int> getCompletedPomodoroWorkSessionCount() => _localDatabase.read(
    _database,
    (executor) async {
      final rows = await executor.rawQuery(
        '''
          SELECT COUNT(*) AS completed_count
          FROM sessions
          WHERE mode = ? AND status = ?
        ''',
        [SessionMode.pomodoroWork.databaseValue, SessionStatus.completed.name],
      );
      return rows.single['completed_count']! as int;
    },
  );

  @override
  Future<SessionRecord> startSession({
    required String? taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    if (mode == SessionMode.stopwatch) {
      if (targetSeconds != null) {
        throw ArgumentError.value(
          targetSeconds,
          'targetSeconds',
          'A stopwatch has no target duration.',
        );
      }
    } else if (targetSeconds == null || targetSeconds <= 0) {
      throw ArgumentError.value(
        targetSeconds,
        'targetSeconds',
        'A timed session needs a positive target duration.',
      );
    }

    final startedAt = _clock().toUtc();
    final sessionId = await _localDatabase.write<int?>(_database, (
      transaction,
    ) async {
      final runningSessions = await transaction.query(
        'sessions',
        columns: ['id'],
        where: "status = 'running'",
        limit: 1,
      );
      if (runningSessions.isNotEmpty) {
        return null;
      }

      return transaction.insert('sessions', {
        'task_id': taskId,
        'task_title': taskTitle,
        'mode': mode.databaseValue,
        'target_seconds': targetSeconds,
        'status': SessionStatus.running.name,
        'started_at': startedAt.toIso8601String(),
        'active_since': startedAt.toIso8601String(),
      });
    });

    if (sessionId == null) {
      throw StateError(
        'Pause or finish the running session before starting another.',
      );
    }
    return (await _getSession(sessionId))!;
  }

  @override
  Future<void> pauseSession(int sessionId) async {
    final now = _clock().toUtc();
    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final rows = await transaction.query(
        'sessions',
        where: "id = ? AND status = 'running'",
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return false;
      }
      final session = SessionRecord.fromRow(rows.single);
      final elapsedSeconds = _boundedElapsed(session, now);
      await transaction.update(
        'sessions',
        {
          'status': SessionStatus.paused.name,
          'active_since': null,
          'elapsed_seconds': elapsedSeconds,
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      return true;
    });
    if (!updated) {
      throw StateError('Only a running session can be paused.');
    }
  }

  @override
  Future<void> resumeSession(int sessionId) async {
    final resumedAt = _clock().toUtc();
    final resumed = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final runningSessions = await transaction.query(
        'sessions',
        columns: ['id'],
        where: "status = 'running' AND id != ?",
        whereArgs: [sessionId],
        limit: 1,
      );
      if (runningSessions.isNotEmpty) {
        return false;
      }
      return await transaction.update(
            'sessions',
            {
              'status': SessionStatus.running.name,
              'active_since': resumedAt.toIso8601String(),
            },
            where: "id = ? AND status = 'paused'",
            whereArgs: [sessionId],
          ) >
          0;
    });
    if (!resumed) {
      throw StateError(
        'The session cannot be resumed while another is running.',
      );
    }
  }

  @override
  Future<void> finishSession(int sessionId) async {
    final endedAt = _clock().toUtc();
    final finished = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final rows = await transaction.query(
        'sessions',
        where: "id = ? AND status IN ('running', 'paused')",
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return false;
      }
      final session = SessionRecord.fromRow(rows.single);
      await transaction.update(
        'sessions',
        {
          'status': SessionStatus.completed.name,
          'active_since': null,
          'ended_at': endedAt.toIso8601String(),
          'elapsed_seconds': _boundedElapsed(session, endedAt),
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      return true;
    });
    if (!finished) {
      throw StateError('Only an active session can be finished.');
    }
  }

  @override
  Future<SessionRecord?> completeTimedSessionAtTarget(int sessionId) async {
    final now = _clock().toUtc();
    return _localDatabase.write<SessionRecord?>(_database, (transaction) async {
      final rows = await transaction.query(
        'sessions',
        where: "id = ? AND status = 'running'",
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }

      final session = SessionRecord.fromRow(rows.single);
      final targetSeconds = session.targetSeconds;
      final activeSince = session.activeSince;
      if (targetSeconds == null ||
          activeSince == null ||
          session.elapsedAt(now) < targetSeconds) {
        return null;
      }

      final targetReachedAt = activeSince.add(
        Duration(seconds: targetSeconds - session.elapsedSeconds),
      );
      final updated = await transaction.update(
        'sessions',
        {
          'status': SessionStatus.completed.name,
          'active_since': null,
          'ended_at': targetReachedAt.toIso8601String(),
          'elapsed_seconds': targetSeconds,
        },
        where: "id = ? AND status = 'running'",
        whereArgs: [sessionId],
      );
      if (updated == 0) {
        return null;
      }

      final completedRows = await transaction.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      return SessionRecord.fromRow(completedRows.single);
    });
  }

  @override
  Future<void> discardSession(int sessionId) async {
    final discarded = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.delete(
            'sessions',
            where: "id = ? AND status IN ('running', 'paused')",
            whereArgs: [sessionId],
          ) >
          0;
    });
    if (!discarded) {
      throw StateError('Only an active session can be discarded.');
    }
  }

  Future<SessionRecord?> _getSession(int sessionId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'sessions',
          where: 'id = ?',
          whereArgs: [sessionId],
          limit: 1,
        );
        return rows.isEmpty ? null : SessionRecord.fromRow(rows.single);
      });

  int _boundedElapsed(SessionRecord session, DateTime now) {
    final elapsed = session.elapsedAt(now);
    final targetSeconds = session.targetSeconds;
    if (targetSeconds == null || elapsed <= targetSeconds) {
      return elapsed;
    }
    return targetSeconds;
  }
}
