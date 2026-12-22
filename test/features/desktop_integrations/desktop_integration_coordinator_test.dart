import 'dart:async';

import 'package:do_right_now/features/desktop_integrations/desktop_integration_coordinator.dart';
import 'package:do_right_now/features/desktop_integrations/desktop_integration_ports.dart';
import 'package:do_right_now/features/preferences/global_shortcut_preference_store.dart';
import 'package:do_right_now/features/preferences/mini_player_preference_store.dart';
import 'package:do_right_now/features/preferences/mini_player_preferences.dart';
import 'package:do_right_now/features/preferences/notification_preference_store.dart';
import 'package:do_right_now/features/sessions/session_coordinator.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/sessions/session_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _MemorySessionStore sessionStore;
  late SessionCoordinator sessionCoordinator;
  late _FakeNotificationPort notificationPort;
  late _FakeMiniPlayerPort miniPlayerPort;
  late _FakeSystemTrayPort systemTrayPort;
  late _FakeGlobalShortcutPort globalShortcutPort;
  late _MemoryNotificationPreferenceStore notificationPreferenceStore;
  late _MemoryMiniPlayerPreferenceStore miniPlayerPreferenceStore;
  late _MemoryGlobalShortcutPreferenceStore globalShortcutPreferenceStore;
  late DesktopIntegrationCoordinator coordinator;

  setUp(() {
    sessionStore = _MemorySessionStore();
    sessionCoordinator = SessionCoordinator(
      sessionStore: sessionStore,
      settingsStore: _MemorySettingsStore(),
      clock: () => sessionStore.now,
    );
    notificationPort = _FakeNotificationPort();
    miniPlayerPort = _FakeMiniPlayerPort();
    systemTrayPort = _FakeSystemTrayPort();
    globalShortcutPort = _FakeGlobalShortcutPort();
    notificationPreferenceStore = _MemoryNotificationPreferenceStore();
    miniPlayerPreferenceStore = _MemoryMiniPlayerPreferenceStore();
    globalShortcutPreferenceStore = _MemoryGlobalShortcutPreferenceStore();
    coordinator = DesktopIntegrationCoordinator(
      sessionCoordinator: sessionCoordinator,
      notificationPort: notificationPort,
      miniPlayerPort: miniPlayerPort,
      systemTrayPort: systemTrayPort,
      globalShortcutPort: globalShortcutPort,
      notificationPreferenceStore: notificationPreferenceStore,
      miniPlayerPreferenceStore: miniPlayerPreferenceStore,
      globalShortcutPreferenceStore: globalShortcutPreferenceStore,
      snoozeDelay: const Duration(milliseconds: 5),
    );
  });

  tearDown(() async {
    final initializationGate = notificationPort.initializationGate;
    if (initializationGate != null && !initializationGate.isCompleted) {
      initializationGate.complete(const DesktopCapabilityState.unavailable(''));
    }
    await coordinator.dispose();
    await sessionCoordinator.dispose();
  });

  test('initializes and disposes each capability independently', () async {
    notificationPort.failInitialization = true;

    await coordinator.initialize();
    await coordinator.waitForAdapterInitialization();

    expect(coordinator.state.isInitialized, isTrue);
    expect(
      coordinator.state
          .capability(DesktopIntegrationCapability.notifications)
          .status,
      DesktopIntegrationStatus.failed,
    );
    expect(
      coordinator.state
          .capability(DesktopIntegrationCapability.miniPlayer)
          .status,
      DesktopIntegrationStatus.available,
    );
    expect(
      coordinator.state
          .capability(DesktopIntegrationCapability.systemTray)
          .status,
      DesktopIntegrationStatus.available,
    );
    expect(
      coordinator.state
          .capability(DesktopIntegrationCapability.globalShortcut)
          .status,
      DesktopIntegrationStatus.available,
    );

    await coordinator.dispose();

    expect(notificationPort.isDisposed, isTrue);
    expect(miniPlayerPort.isDisposed, isTrue);
    expect(systemTrayPort.isDisposed, isTrue);
    expect(globalShortcutPort.isDisposed, isTrue);
  });

  test(
    'loads and persists global shortcut changes, including disablement',
    () async {
      await coordinator.initialize();
      await coordinator.waitForAdapterInitialization();

      expect(coordinator.state.globalShortcut, 'Ctrl+Shift+N');
      expect(globalShortcutPort.registeredAccelerator, 'Ctrl+Shift+N');

      final changed = await coordinator.setGlobalShortcut('Alt+Shift+N');
      expect(changed.isAvailable, isTrue);
      expect(coordinator.state.globalShortcut, 'Alt+Shift+N');
      expect(globalShortcutPreferenceStore.accelerator, 'Alt+Shift+N');
      expect(globalShortcutPort.registeredAccelerator, 'Alt+Shift+N');

      final disabled = await coordinator.setGlobalShortcut(null);
      expect(disabled.isAvailable, isTrue);
      expect(coordinator.state.globalShortcut, isNull);
      expect(globalShortcutPreferenceStore.accelerator, isNull);
      expect(globalShortcutPort.registeredAccelerator, isNull);
    },
  );

  test('keeps the previous shortcut when registration conflicts', () async {
    await coordinator.initialize();
    await coordinator.waitForAdapterInitialization();
    globalShortcutPort.failedAccelerator = 'Ctrl+Alt+N';

    final result = await coordinator.setGlobalShortcut('Ctrl+Alt+N');

    expect(result.status, DesktopIntegrationStatus.failed);
    expect(coordinator.state.globalShortcut, 'Ctrl+Shift+N');
    expect(globalShortcutPreferenceStore.accelerator, 'Ctrl+Shift+N');
    expect(globalShortcutPort.registeredAccelerator, 'Ctrl+Shift+N');
  });

  test(
    'optional adapter startup does not block coordinator readiness',
    () async {
      final initializationGate = Completer<DesktopCapabilityState>();
      notificationPort.initializationGate = initializationGate;

      await coordinator.initialize();

      expect(coordinator.state.isInitialized, isTrue);
      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.notifications)
            .status,
        DesktopIntegrationStatus.initializing,
      );

      initializationGate.complete(const DesktopCapabilityState.available());
      await coordinator.waitForAdapterInitialization();

      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.notifications)
            .status,
        DesktopIntegrationStatus.available,
      );
    },
  );

  test(
    'notification preference failures leave other capabilities usable',
    () async {
      notificationPreferenceStore.failLoad = true;

      await coordinator.initialize();
      await coordinator.waitForAdapterInitialization();

      expect(coordinator.state.isInitialized, isTrue);
      expect(coordinator.state.notificationsEnabled, isFalse);
      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.notifications)
            .status,
        DesktopIntegrationStatus.failed,
      );
      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.systemTray)
            .status,
        DesktopIntegrationStatus.available,
      );
    },
  );

  test('synchronizes session snapshots to the mini-player and tray', () async {
    await coordinator.initialize();
    await coordinator.waitForAdapterInitialization();
    final session = await sessionCoordinator.startSession(
      taskId: 'task-7',
      taskTitle: 'Write report',
      mode: SessionMode.stopwatch,
    );

    await _waitUntil(
      () =>
          miniPlayerPort.states.any(
            (state) => state.activeSession?.id == session.id,
          ) &&
          systemTrayPort.states.any(
            (state) => state.activeSession?.id == session.id,
          ),
    );

    expect(coordinator.state.session?.activeSession?.id, session.id);
    expect(miniPlayerPort.states.last.activeSession?.taskTitle, 'Write report');
    expect(systemTrayPort.states.last.activeSession?.taskTitle, 'Write report');
  });

  test(
    'routes tray, mini-player, shortcut, and notification actions',
    () async {
      var opened = 0;
      var captured = 0;
      var quit = 0;
      coordinator.onOpenMainWindow = () async {
        opened++;
      };
      coordinator.onQuickCaptureRequested = () async {
        captured++;
      };
      coordinator.onQuitRequested = () async {
        quit++;
      };
      await coordinator.initialize();
      await coordinator.waitForAdapterInitialization();
      await coordinator.setNotificationsEnabled(true);

      final session = await sessionCoordinator.startSession(
        taskId: 'task-3',
        taskTitle: 'Plan sprint',
        mode: SessionMode.stopwatch,
      );
      await systemTrayPort.trigger(SystemTrayAction.open);
      await systemTrayPort.trigger(SystemTrayAction.pauseResume);
      expect(
        (await sessionCoordinator.getActiveSession())?.status,
        SessionStatus.paused,
      );
      await _waitUntil(
        () =>
            coordinator.state.session?.activeSession?.status ==
                SessionStatus.paused &&
            miniPlayerPort.states.last.activeSession?.status ==
                SessionStatus.paused &&
            systemTrayPort.states.last.activeSession?.status ==
                SessionStatus.paused,
      );

      await miniPlayerPort.trigger(MiniPlayerAction.resume);
      expect(
        (await sessionCoordinator.getActiveSession())?.status,
        SessionStatus.running,
      );
      await _waitUntil(
        () =>
            coordinator.state.session?.activeSession?.status ==
                SessionStatus.running &&
            miniPlayerPort.states.last.activeSession?.status ==
                SessionStatus.running &&
            systemTrayPort.states.last.activeSession?.status ==
                SessionStatus.running,
      );
      await systemTrayPort.trigger(SystemTrayAction.quit);
      await globalShortcutPort.trigger();
      await notificationPort.trigger(
        DesktopNotificationAction.snoozeTwoMinutes,
      );
      await notificationPort.trigger(DesktopNotificationAction.skip);

      expect((await sessionCoordinator.getActiveSession())?.id, session.id);
      expect(opened, 1);
      expect(captured, 1);
      expect(quit, 1);
      expect(notificationPreferenceStore.enabled, isTrue);
    },
  );

  test('notifies only for opted-in Pomodoro work completions', () async {
    await coordinator.initialize();
    await coordinator.waitForAdapterInitialization();

    await sessionCoordinator.startSession(
      taskId: 'task-11',
      taskTitle: 'Private task name',
      mode: SessionMode.pomodoroWork,
    );
    sessionStore.now = sessionStore.now.add(const Duration(minutes: 25));
    await sessionCoordinator.checkForCompletion();
    await Future<void>.delayed(const Duration(milliseconds: 2));
    expect(notificationPort.showCount, 0);

    await coordinator.setNotificationsEnabled(true);
    await sessionCoordinator.startSession(
      taskId: 'task-12',
      taskTitle: 'Another private task',
      mode: SessionMode.pomodoroWork,
    );
    sessionStore.now = sessionStore.now.add(const Duration(minutes: 25));
    await sessionCoordinator.checkForCompletion();
    await _waitUntil(() => notificationPort.showCount == 1);

    await notificationPort.trigger(DesktopNotificationAction.snoozeTwoMinutes);
    await _waitUntil(() => notificationPort.showCount == 2);
    await notificationPort.trigger(DesktopNotificationAction.skip);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(notificationPort.showCount, 2);
    expect(await sessionCoordinator.getActiveSession(), isNull);
    expect(notificationPreferenceStore.enabled, isTrue);

    await sessionCoordinator.startSession(
      taskId: 'task-14',
      taskTitle: 'Break session',
      mode: SessionMode.shortBreak,
    );
    sessionStore.now = sessionStore.now.add(const Duration(minutes: 5));
    await sessionCoordinator.checkForCompletion();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(notificationPort.showCount, 2);
    expect(await sessionCoordinator.getActiveSession(), isNull);
  });

  test('recovered work completion stays in-app instead of notifying', () async {
    await coordinator.initialize();
    await coordinator.waitForAdapterInitialization();
    await coordinator.setNotificationsEnabled(true);
    await sessionCoordinator.startSession(
      taskId: 'task-13',
      taskTitle: 'Recovered task',
      mode: SessionMode.pomodoroWork,
    );
    sessionStore.now = sessionStore.now.add(const Duration(minutes: 25));

    await sessionCoordinator.reconcileOnLaunch();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(notificationPort.showCount, 0);
    expect(await sessionCoordinator.getActiveSession(), isNull);
  });

  test(
    'an adapter update failure does not disable the other capabilities',
    () async {
      miniPlayerPort.failUpdates = true;
      await coordinator.initialize();
      await coordinator.waitForAdapterInitialization();

      final session = await sessionCoordinator.startSession(
        taskId: 'task-9',
        taskTitle: 'Review notes',
        mode: SessionMode.stopwatch,
      );
      await _waitUntil(
        () =>
            coordinator.state
                    .capability(DesktopIntegrationCapability.miniPlayer)
                    .status ==
                DesktopIntegrationStatus.failed &&
            systemTrayPort.states.any(
              (state) => state.activeSession?.id == session.id,
            ),
      );

      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.systemTray)
            .status,
        DesktopIntegrationStatus.available,
      );
      expect(systemTrayPort.states.last.activeSession?.id, session.id);
      expect(
        coordinator.state
            .capability(DesktopIntegrationCapability.globalShortcut)
            .status,
        DesktopIntegrationStatus.available,
      );
    },
  );
}

Future<void> _waitUntil(bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(condition(), isTrue);
}

class _FakeNotificationPort implements NotificationPort {
  bool failInitialization = false;
  bool isDisposed = false;
  Completer<DesktopCapabilityState>? initializationGate;
  var showCount = 0;
  Future<void> Function(DesktopNotificationAction action)? _onAction;

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(DesktopNotificationAction action) onAction,
  }) async {
    if (failInitialization) {
      throw StateError('Notification service is unavailable.');
    }
    _onAction = onAction;
    final initializationGate = this.initializationGate;
    if (initializationGate != null) {
      return initializationGate.future;
    }
    return const DesktopCapabilityState.available();
  }

  Future<void> trigger(DesktopNotificationAction action) async =>
      _onAction!(action);

  @override
  Future<void> showWorkCompletion() async {
    showCount++;
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _FakeMiniPlayerPort implements MiniPlayerPort {
  final states = <SessionStateSnapshot>[];
  bool failUpdates = false;
  bool isDisposed = false;
  Future<void> Function(MiniPlayerAction action)? _onAction;

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(MiniPlayerAction action) onAction,
    required Future<void> Function(MiniPlayerPreferences preferences)
    onPreferencesChanged,
    required MiniPlayerPreferences initialPreferences,
    required bool isDarkTheme,
  }) async {
    _onAction = onAction;
    return const DesktopCapabilityState.available();
  }

  Future<void> trigger(MiniPlayerAction action) async => _onAction!(action);

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {
    if (failUpdates) {
      throw StateError('Mini-player window is unavailable.');
    }
    states.add(state);
  }

  @override
  Future<void> updateTheme(bool isDarkTheme) async {}

  @override
  Future<void> open() async {}

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _FakeSystemTrayPort implements SystemTrayPort {
  final states = <SessionStateSnapshot>[];
  bool isDisposed = false;
  Future<void> Function(SystemTrayAction action)? _onAction;

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(SystemTrayAction action) onAction,
  }) async {
    _onAction = onAction;
    return const DesktopCapabilityState.available();
  }

  Future<void> trigger(SystemTrayAction action) async => _onAction!(action);

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {
    states.add(state);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _FakeGlobalShortcutPort implements GlobalShortcutPort {
  bool isDisposed = false;
  String? registeredAccelerator;
  String? failedAccelerator;
  Future<void> Function()? _onShortcutPressed;

  @override
  Future<DesktopCapabilityState> initialize({
    required String? accelerator,
    required Future<void> Function() onShortcutPressed,
  }) async {
    _onShortcutPressed = onShortcutPressed;
    registeredAccelerator = accelerator;
    return const DesktopCapabilityState.available();
  }

  Future<void> trigger() async => _onShortcutPressed!();

  @override
  Future<DesktopCapabilityState> setShortcut(String? accelerator) async {
    if (failedAccelerator != null && accelerator == failedAccelerator) {
      return const DesktopCapabilityState.failed(
        'The shortcut is already in use.',
      );
    }
    registeredAccelerator = accelerator;
    return const DesktopCapabilityState.available();
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _MemorySessionStore implements SessionStore {
  final sessions = <SessionRecord>[];
  var now = DateTime.utc(2026, 12, 16, 10);
  var nextId = 1;

  @override
  Future<SessionRecord?> getActiveSession() async {
    for (final session in sessions) {
      if (session.status == SessionStatus.running ||
          session.status == SessionStatus.paused) {
        return session;
      }
    }
    return null;
  }

  @override
  Future<List<SessionRecord>> getSessionsForTask(String taskId) async =>
      sessions.where((session) => session.taskId == taskId).toList();

  @override
  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) async =>
      sessions.reversed.take(limit).toList();

  @override
  Future<int> getCompletedPomodoroWorkSessionCount() async => sessions
      .where(
        (session) =>
            session.mode == SessionMode.pomodoroWork &&
            session.status == SessionStatus.completed,
      )
      .length;

  @override
  Future<SessionRecord> startSession({
    required String? taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    if (await getActiveSession() != null) {
      throw StateError('There is already an active session.');
    }
    final session = SessionRecord(
      id: nextId++,
      taskId: taskId,
      taskTitle: taskTitle,
      mode: mode,
      status: SessionStatus.running,
      startedAt: now,
      activeSince: now,
      targetSeconds: targetSeconds,
      elapsedSeconds: 0,
    );
    sessions.add(session);
    return session;
  }

  @override
  Future<void> pauseSession(int sessionId) async {
    final session = _find(sessionId);
    _replace(
      session,
      status: SessionStatus.paused,
      elapsedSeconds: session.elapsedAt(now),
    );
  }

  @override
  Future<void> resumeSession(int sessionId) async {
    final session = _find(sessionId);
    _replace(session, status: SessionStatus.running, activeSince: now);
  }

  @override
  Future<void> finishSession(int sessionId) async {
    final session = _find(sessionId);
    _replace(
      session,
      status: SessionStatus.completed,
      elapsedSeconds: session.elapsedAt(now),
      endedAt: now,
    );
  }

  @override
  Future<SessionRecord?> completeTimedSessionAtTarget(int sessionId) async {
    final session = _find(sessionId);
    final targetSeconds = session.targetSeconds;
    final activeSince = session.activeSince;
    if (session.status != SessionStatus.running ||
        targetSeconds == null ||
        activeSince == null ||
        session.elapsedAt(now) < targetSeconds) {
      return null;
    }
    _replace(
      session,
      status: SessionStatus.completed,
      elapsedSeconds: targetSeconds,
      endedAt: activeSince.add(Duration(seconds: targetSeconds)),
    );
    return _find(sessionId);
  }

  @override
  Future<void> discardSession(int sessionId) async {
    sessions.removeWhere((session) => session.id == sessionId);
  }

  SessionRecord _find(int sessionId) =>
      sessions.firstWhere((session) => session.id == sessionId);

  void _replace(
    SessionRecord previous, {
    required SessionStatus status,
    int? elapsedSeconds,
    DateTime? activeSince,
    DateTime? endedAt,
  }) {
    final index = sessions.indexOf(previous);
    sessions[index] = SessionRecord(
      id: previous.id,
      taskId: previous.taskId,
      taskTitle: previous.taskTitle,
      mode: previous.mode,
      status: status,
      startedAt: previous.startedAt,
      activeSince: activeSince,
      endedAt: endedAt,
      targetSeconds: previous.targetSeconds,
      elapsedSeconds: elapsedSeconds ?? previous.elapsedSeconds,
    );
  }
}

class _MemorySettingsStore implements SessionSettingsStore {
  PomodoroSettings settings = const PomodoroSettings();

  @override
  Future<PomodoroSettings> load() async => settings;

  @override
  Future<void> save(PomodoroSettings settings) async {
    this.settings = settings;
  }
}

class _MemoryNotificationPreferenceStore
    implements NotificationPreferenceStore {
  bool enabled = false;
  bool failLoad = false;

  @override
  Future<bool> loadNotificationsEnabled() async {
    if (failLoad) {
      throw StateError('Notification preference could not be read.');
    }
    return enabled;
  }

  @override
  Future<void> saveNotificationsEnabled(bool enabled) async {
    this.enabled = enabled;
  }
}

class _MemoryMiniPlayerPreferenceStore implements MiniPlayerPreferenceStore {
  MiniPlayerPreferences preferences = MiniPlayerPreferences.defaults;

  @override
  Future<MiniPlayerPreferences> load() async => preferences;

  @override
  Future<void> save(MiniPlayerPreferences preferences) async {
    this.preferences = preferences;
  }
}

class _MemoryGlobalShortcutPreferenceStore
    implements GlobalShortcutPreferenceStore {
  String? accelerator = 'Ctrl+Shift+N';

  @override
  Future<String?> loadShortcut() async => accelerator;

  @override
  Future<void> saveShortcut(String? accelerator) async {
    this.accelerator = accelerator;
  }
}
