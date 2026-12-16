import 'session_repository.dart';
import 'session_settings_repository.dart';

class SessionCompletion {
  const SessionCompletion({required this.session, this.recommendedNextMode});

  final SessionRecord session;
  final SessionMode? recommendedNextMode;
}

class SessionCoordinator {
  SessionCoordinator({
    required SessionStore sessionStore,
    required SessionSettingsStore settingsStore,
    DateTime Function()? clock,
  }) : _sessionStore = sessionStore,
       _settingsStore = settingsStore,
       _clock = clock ?? DateTime.now;

  final SessionStore _sessionStore;
  final SessionSettingsStore _settingsStore;
  final DateTime Function() _clock;

  Future<SessionRecord?> getActiveSession() => _sessionStore.getActiveSession();

  Future<List<SessionRecord>> getSessionsForTask(int taskId) =>
      _sessionStore.getSessionsForTask(taskId);

  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) =>
      _sessionStore.getRecentSessions(limit: limit);

  Future<PomodoroSettings> loadSettings() => _settingsStore.load();

  Future<void> saveSettings(PomodoroSettings settings) =>
      _settingsStore.save(settings);

  Future<SessionRecord> startSession({
    required int taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    final target = await _targetForMode(mode, targetSeconds);
    return _sessionStore.startSession(
      taskId: taskId,
      taskTitle: taskTitle,
      mode: mode,
      targetSeconds: target,
    );
  }

  Future<SessionCompletion?> checkForCompletion() async {
    final activeSession = await _sessionStore.getActiveSession();
    if (activeSession == null ||
        activeSession.status != SessionStatus.running ||
        activeSession.targetSeconds == null ||
        activeSession.elapsedAt(_clock()) < activeSession.targetSeconds!) {
      return null;
    }

    final completed = await _sessionStore.completeTimedSessionAtTarget(
      activeSession.id,
    );
    if (completed == null) {
      return null;
    }
    return SessionCompletion(
      session: completed,
      recommendedNextMode: await _recommendedNextMode(completed.mode),
    );
  }

  Future<SessionCompletion?> reconcileOnLaunch() => checkForCompletion();

  Future<SessionCompletion?> pauseSession(int sessionId) async {
    final completion = await checkForCompletion();
    if (completion != null && completion.session.id == sessionId) {
      return completion;
    }
    await _sessionStore.pauseSession(sessionId);
    return null;
  }

  Future<void> resumeSession(int sessionId) =>
      _sessionStore.resumeSession(sessionId);

  Future<void> finishSession(int sessionId) =>
      _sessionStore.finishSession(sessionId);

  Future<void> discardSession(int sessionId) =>
      _sessionStore.discardSession(sessionId);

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
