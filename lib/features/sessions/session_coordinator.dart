import 'dart:async';

import 'session_repository.dart';
import 'session_settings_repository.dart';

class SessionCompletion {
  const SessionCompletion({required this.session, this.recommendedNextMode});

  final SessionRecord session;
  final SessionMode? recommendedNextMode;
}

class SessionStateSnapshot {
  const SessionStateSnapshot({
    required this.activeSession,
    required this.sampledAt,
    this.recommendedNextMode,
  });

  final SessionRecord? activeSession;
  final DateTime sampledAt;
  final SessionMode? recommendedNextMode;
}

class SessionStateUpdate {
  const SessionStateUpdate({
    required this.snapshot,
    this.completion,
    this.recovered = false,
  });

  final SessionStateSnapshot snapshot;
  final SessionCompletion? completion;
  final bool recovered;
}

class SessionCoordinator {
  SessionCoordinator({
    required this._sessionStore,
    required this._settingsStore,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SessionStore _sessionStore;
  final SessionSettingsStore _settingsStore;
  final DateTime Function() _clock;
  final _stateChanges = StreamController<SessionStateUpdate>.broadcast();
  SessionStateSnapshot? _currentState;
  SessionMode? _recommendedNextModeValue;

  Stream<SessionStateUpdate> get stateChanges => _stateChanges.stream;

  SessionStateSnapshot? get currentState => _currentState;

  Future<void> dispose() => _stateChanges.close();

  Future<SessionRecord?> getActiveSession() => _sessionStore.getActiveSession();

  Future<List<SessionRecord>> getSessionsForTask(String taskId) =>
      _sessionStore.getSessionsForTask(taskId);

  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) =>
      _sessionStore.getRecentSessions(limit: limit);

  Future<PomodoroSettings> loadSettings() => _settingsStore.load();

  Future<void> saveSettings(PomodoroSettings settings) =>
      _settingsStore.save(settings);

  Future<SessionRecord> startSession({
    required String? taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    final target = await _targetForMode(mode, targetSeconds);
    final session = await _sessionStore.startSession(
      taskId: taskId,
      taskTitle: taskTitle,
      mode: mode,
      targetSeconds: target,
    );
    _recommendedNextModeValue = null;
    await _publishState();
    return session;
  }

  Future<SessionCompletion?> checkForCompletion() async {
    return _checkForCompletion();
  }

  Future<SessionStateUpdate> refreshState() => _publishState();

  Future<SessionCompletion?> _checkForCompletion({
    bool recovered = false,
  }) async {
    final activeSession = await _sessionStore.getActiveSession();
    if (activeSession == null ||
        activeSession.status != SessionStatus.running ||
        activeSession.targetSeconds == null ||
        activeSession.elapsedAt(_clock()) < activeSession.targetSeconds!) {
      await _publishState(recovered: recovered);
      return null;
    }

    final completed = await _sessionStore.completeTimedSessionAtTarget(
      activeSession.id,
    );
    if (completed == null) {
      await _publishState(recovered: recovered);
      return null;
    }
    final completion = SessionCompletion(
      session: completed,
      recommendedNextMode: await _recommendedNextMode(completed.mode),
    );
    _recommendedNextModeValue = completion.recommendedNextMode;
    await _publishState(completion: completion, recovered: recovered);
    return completion;
  }

  Future<SessionCompletion?> reconcileOnLaunch() =>
      _checkForCompletion(recovered: true);

  Future<SessionCompletion?> pauseSession(int sessionId) async {
    final completion = await checkForCompletion();
    if (completion != null && completion.session.id == sessionId) {
      return completion;
    }
    await _sessionStore.pauseSession(sessionId);
    await _publishState();
    return null;
  }

  Future<void> resumeSession(int sessionId) async {
    await _sessionStore.resumeSession(sessionId);
    await _publishState();
  }

  Future<void> finishSession(int sessionId) async {
    await _sessionStore.finishSession(sessionId);
    _recommendedNextModeValue = null;
    await _publishState();
  }

  Future<void> discardSession(int sessionId) async {
    await _sessionStore.discardSession(sessionId);
    _recommendedNextModeValue = null;
    await _publishState();
  }

  Future<SessionStateUpdate> _publishState({
    SessionCompletion? completion,
    bool recovered = false,
  }) async {
    final snapshot = SessionStateSnapshot(
      activeSession: await _sessionStore.getActiveSession(),
      sampledAt: _clock(),
      recommendedNextMode: _recommendedNextModeValue,
    );
    _currentState = snapshot;
    final update = SessionStateUpdate(
      snapshot: snapshot,
      completion: completion,
      recovered: recovered && completion != null,
    );
    if (!_stateChanges.isClosed) {
      _stateChanges.add(update);
    }
    return update;
  }

  Future<int?> _targetForMode(SessionMode mode, int? customTarget) async {
    switch (mode) {
      case SessionMode.pomodoroWork:
        _rejectCustomTarget(mode, customTarget);
        return (await _settingsStore.load()).workDurationSeconds;
      case SessionMode.shortBreak:
        _rejectCustomTarget(mode, customTarget);
        return (await _settingsStore.load()).shortBreakDurationSeconds;
      case SessionMode.longBreak:
        _rejectCustomTarget(mode, customTarget);
        return (await _settingsStore.load()).longBreakDurationSeconds;
      case SessionMode.stopwatch:
        _rejectCustomTarget(mode, customTarget);
        return null;
      case SessionMode.countdown:
        return customTarget;
    }
  }

  void _rejectCustomTarget(SessionMode mode, int? targetSeconds) {
    if (targetSeconds != null) {
      throw ArgumentError.value(
        targetSeconds,
        'targetSeconds',
        '${mode.name} uses its configured duration.',
      );
    }
  }

  Future<SessionMode?> _recommendedNextMode(SessionMode completedMode) async {
    switch (completedMode) {
      case SessionMode.pomodoroWork:
        final settings = await _settingsStore.load();
        final completedWorkCount = await _sessionStore
            .getCompletedPomodoroWorkSessionCount();
        return completedWorkCount % settings.longBreakInterval == 0
            ? SessionMode.longBreak
            : SessionMode.shortBreak;
      case SessionMode.shortBreak:
      case SessionMode.longBreak:
        return SessionMode.pomodoroWork;
      case SessionMode.stopwatch:
      case SessionMode.countdown:
        return null;
    }
  }
}
