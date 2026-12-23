import 'dart:async';

import '../sessions/session_coordinator.dart';
import '../sessions/session_repository.dart';
import '../preferences/global_shortcut_preference_store.dart';
import '../preferences/notification_preference_store.dart';
import 'desktop_integration_ports.dart';

typedef DesktopActionHandler = Future<void> Function();

class DesktopIntegrationState {
  DesktopIntegrationState({
    required this.session,
    required Map<DesktopIntegrationCapability, DesktopCapabilityState>
    capabilities,
    required this.isInitialized,
    required this.notificationsEnabled,
    required this.globalShortcut,
  }) : capabilities = Map.unmodifiable(capabilities);

  factory DesktopIntegrationState.initial() => DesktopIntegrationState(
    session: null,
    capabilities: {
      for (final capability in DesktopIntegrationCapability.values)
        capability: const DesktopCapabilityState.initializing(),
    },
    isInitialized: false,
    notificationsEnabled: false,
    globalShortcut: 'Ctrl+Shift+N',
  );

  final SessionStateSnapshot? session;
  final Map<DesktopIntegrationCapability, DesktopCapabilityState> capabilities;
  final bool isInitialized;
  final bool notificationsEnabled;
  final String? globalShortcut;

  DesktopCapabilityState capability(DesktopIntegrationCapability capability) =>
      capabilities[capability]!;

  DesktopIntegrationState copyWith({
    SessionStateSnapshot? session,
    Map<DesktopIntegrationCapability, DesktopCapabilityState>? capabilities,
    bool? isInitialized,
    bool? notificationsEnabled,
    String? globalShortcut,
    bool clearGlobalShortcut = false,
  }) => DesktopIntegrationState(
    session: session ?? this.session,
    capabilities: capabilities ?? this.capabilities,
    isInitialized: isInitialized ?? this.isInitialized,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    globalShortcut: clearGlobalShortcut
        ? null
        : globalShortcut ?? this.globalShortcut,
  );
}

class DesktopIntegrationCoordinator {
  DesktopIntegrationCoordinator({
    required SessionCoordinator sessionCoordinator,
    required NotificationPort notificationPort,
    required SystemTrayPort systemTrayPort,
    required GlobalShortcutPort globalShortcutPort,
    required NotificationPreferenceStore notificationPreferenceStore,
    required GlobalShortcutPreferenceStore globalShortcutPreferenceStore,
    this.snoozeDelay = const Duration(minutes: 2),
    this.onOpenMainWindow,
    this.onQuickCaptureRequested,
    this.onQuitRequested,
  }) : _sessionCoordinator = sessionCoordinator,
       _notificationPort = notificationPort,
       _systemTrayPort = systemTrayPort,
       _globalShortcutPort = globalShortcutPort,
       _notificationPreferenceStore = notificationPreferenceStore,
       _globalShortcutPreferenceStore = globalShortcutPreferenceStore;

  final SessionCoordinator _sessionCoordinator;
  final NotificationPort _notificationPort;
  final SystemTrayPort _systemTrayPort;
  final GlobalShortcutPort _globalShortcutPort;
  final NotificationPreferenceStore _notificationPreferenceStore;
  final GlobalShortcutPreferenceStore _globalShortcutPreferenceStore;
  final Duration snoozeDelay;
  final _stateChanges = StreamController<DesktopIntegrationState>.broadcast();
  StreamSubscription<SessionStateUpdate>? _sessionSubscription;
  Future<void> _sessionUpdateQueue = Future<void>.value();
  Future<void>? _coreInitialization;
  Future<void>? _adapterInitialization;
  Timer? _snoozeTimer;
  bool _notificationPreferencesAvailable = true;
  bool _globalShortcutPreferencesAvailable = true;
  late DesktopIntegrationState _state = DesktopIntegrationState.initial();
  bool _isDisposed = false;

  DesktopActionHandler? onOpenMainWindow;
  DesktopActionHandler? onQuickCaptureRequested;
  DesktopActionHandler? onQuitRequested;

  Stream<DesktopIntegrationState> get stateChanges => _stateChanges.stream;

  DesktopIntegrationState get state => _state;

  Future<void> initialize() {
    if (_isDisposed) {
      return Future<void>.value();
    }
    return _coreInitialization ??= _initializeCore();
  }

  Future<void> _initializeCore() async {
    _sessionSubscription = _sessionCoordinator.stateChanges.listen(
      _handleSessionUpdate,
      onError: _handleSessionStreamError,
    );

    var notificationsEnabled = false;
    try {
      notificationsEnabled = await _notificationPreferenceStore
          .loadNotificationsEnabled();
    } on Object {
      _notificationPreferencesAvailable = false;
      _setCapability(
        DesktopIntegrationCapability.notifications,
        const DesktopCapabilityState.failed(
          'Notification preferences could not be read; notifications are off.',
        ),
      );
    }
    String? globalShortcut = _state.globalShortcut;
    try {
      globalShortcut = await _globalShortcutPreferenceStore.loadShortcut();
    } on Object {
      _globalShortcutPreferencesAvailable = false;
      _setCapability(
        DesktopIntegrationCapability.globalShortcut,
        const DesktopCapabilityState.failed(
          'Global shortcut preferences could not be read; quick capture remains available in the app.',
        ),
      );
    }
    final initialSession = await _sessionCoordinator.refreshState();
    _setState(
      session: initialSession.snapshot,
      notificationsEnabled: notificationsEnabled,
      globalShortcut: globalShortcut,
      clearGlobalShortcut: globalShortcut == null,
    );
    _setState(isInitialized: true);
    _adapterInitialization = _initializeAdapters();
  }

  Future<void> _initializeAdapters() async {
    await Future.wait([
      if (_notificationPreferencesAvailable)
        _initializeCapability(
          DesktopIntegrationCapability.notifications,
          () =>
              _notificationPort.initialize(onAction: _handleNotificationAction),
        ),
      _initializeCapability(
        DesktopIntegrationCapability.systemTray,
        () => _systemTrayPort.initialize(onAction: _handleTrayAction),
      ),
      if (_globalShortcutPreferencesAvailable)
        _initializeCapability(
          DesktopIntegrationCapability.globalShortcut,
          () => _globalShortcutPort.initialize(
            accelerator: _state.globalShortcut,
            onShortcutPressed: _handleQuickCaptureRequest,
          ),
        ),
    ]);
  }

  Future<void> waitForAdapterInitialization() =>
      _adapterInitialization ?? Future<void>.value();

  Future<void> _initializeCapability(
    DesktopIntegrationCapability capability,
    Future<DesktopCapabilityState> Function() initializePort,
  ) async {
    try {
      final result = await initializePort();
      _setCapability(capability, result);
      if (result.isAvailable && _state.session != null) {
        await _updatePortSessionState(capability, _state.session!);
      }
    } on Object {
      _setCapability(
        capability,
        const DesktopCapabilityState.failed(
          'This desktop integration could not be initialized.',
        ),
      );
    }
  }

  Future<void> handleTrayAction(SystemTrayAction action) async {
    switch (action) {
      case SystemTrayAction.open:
        await _runAppAction(onOpenMainWindow, 'Open the main window');
      case SystemTrayAction.pauseResume:
        await _toggleActiveSession();
      case SystemTrayAction.quit:
        await _runAppAction(onQuitRequested, 'Quit the application');
    }
  }

  Future<DesktopCapabilityState> setGlobalShortcut(String? accelerator) async {
    final capability = await _globalShortcutPort.setShortcut(accelerator);
    if (!capability.isAvailable) {
      _setCapability(DesktopIntegrationCapability.globalShortcut, capability);
      return capability;
    }
    try {
      await _globalShortcutPreferenceStore.saveShortcut(accelerator);
    } on Object {
      try {
        await _globalShortcutPort.setShortcut(_state.globalShortcut);
      } on Object {
        // Keep the storage error visible; a later restart can restore the setting.
      }
      final failure = const DesktopCapabilityState.failed(
        'The shortcut was registered but its preference could not be saved.',
      );
      _setCapability(DesktopIntegrationCapability.globalShortcut, failure);
      rethrow;
    }
    _setState(
      globalShortcut: accelerator,
      clearGlobalShortcut: accelerator == null,
    );
    _setCapability(DesktopIntegrationCapability.globalShortcut, capability);
    return capability;
  }

  Future<void> handleNotificationAction(
    DesktopNotificationAction action,
  ) async {
    if (!_state.notificationsEnabled) {
      return;
    }
    switch (action) {
      case DesktopNotificationAction.snoozeTwoMinutes:
        _snoozeTimer?.cancel();
        _snoozeTimer = Timer(snoozeDelay, () {
          _snoozeTimer = null;
          unawaited(_showWorkCompletionNotification());
        });
      case DesktopNotificationAction.skip:
        _snoozeTimer?.cancel();
        _snoozeTimer = null;
    }
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    if (enabled == _state.notificationsEnabled) {
      return;
    }
    await _notificationPreferenceStore.saveNotificationsEnabled(enabled);
    if (!_notificationPreferencesAvailable) {
      _notificationPreferencesAvailable = true;
      if (enabled) {
        await _initializeCapability(
          DesktopIntegrationCapability.notifications,
          () =>
              _notificationPort.initialize(onAction: _handleNotificationAction),
        );
      }
    }
    _snoozeTimer?.cancel();
    _snoozeTimer = null;
    _setState(notificationsEnabled: enabled);
  }

  Future<void> handleQuickCaptureRequest() =>
      _runAppAction(onQuickCaptureRequested, 'Open quick capture');

  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _snoozeTimer?.cancel();
    _snoozeTimer = null;
    await _sessionSubscription?.cancel();
    await _sessionUpdateQueue;
    await _adapterInitialization;
    await _disposePort(
      DesktopIntegrationCapability.notifications,
      _notificationPort.dispose,
    );
    await _disposePort(
      DesktopIntegrationCapability.systemTray,
      _systemTrayPort.dispose,
    );
    await _disposePort(
      DesktopIntegrationCapability.globalShortcut,
      _globalShortcutPort.dispose,
    );
    await _stateChanges.close();
  }

  void _handleSessionUpdate(SessionStateUpdate update) {
    if (_isDisposed) {
      return;
    }
    _setState(session: update.snapshot);
    _sessionUpdateQueue = _sessionUpdateQueue.then((_) async {
      for (final capability in [DesktopIntegrationCapability.systemTray]) {
        if (_state.capability(capability).isAvailable) {
          await _updatePortSessionState(capability, update.snapshot);
        }
      }
      if (update.completion != null &&
          update.completion!.session.mode == SessionMode.pomodoroWork &&
          !update.recovered &&
          _state.notificationsEnabled &&
          _state
              .capability(DesktopIntegrationCapability.notifications)
              .isAvailable) {
        await _showWorkCompletionNotification();
      }
    });
  }

  Future<void> _showWorkCompletionNotification() async {
    if (!_state.notificationsEnabled || _isDisposed) {
      return;
    }
    try {
      await _notificationPort.showWorkCompletion();
    } on Object {
      _setCapability(
        DesktopIntegrationCapability.notifications,
        const DesktopCapabilityState.failed(
          'A notification could not be displayed; use the in-app notice.',
        ),
      );
    }
  }

  void _handleSessionStreamError(Object error, StackTrace stackTrace) {
    if (_isDisposed) {
      return;
    }
    _setCapability(
      DesktopIntegrationCapability.systemTray,
      const DesktopCapabilityState.failed(
        'The timer state could not be synchronized with the system tray.',
      ),
    );
  }

  Future<void> _updatePortSessionState(
    DesktopIntegrationCapability capability,
    SessionStateSnapshot session,
  ) async {
    try {
      switch (capability) {
        case DesktopIntegrationCapability.systemTray:
          await _systemTrayPort.updateSessionState(session);
        case DesktopIntegrationCapability.notifications:
        case DesktopIntegrationCapability.globalShortcut:
          return;
      }
    } on Object {
      _setCapability(
        capability,
        DesktopCapabilityState.failed(
          'The timer state could not be synchronized with ${_label(capability)}.',
        ),
      );
    }
  }

  Future<void> _disposePort(
    DesktopIntegrationCapability capability,
    Future<void> Function() disposePort,
  ) async {
    try {
      await disposePort();
    } on Object {
      _setCapability(
        capability,
        DesktopCapabilityState.failed(
          'The ${_label(capability)} integration could not be closed cleanly.',
        ),
      );
    }
  }

  Future<void> _handleNotificationAction(DesktopNotificationAction action) =>
      handleNotificationAction(action);

  Future<void> _handleTrayAction(SystemTrayAction action) =>
      handleTrayAction(action);

  Future<void> _handleQuickCaptureRequest() => handleQuickCaptureRequest();

  Future<void> _toggleActiveSession() async {
    final activeSession = await _sessionCoordinator.getActiveSession();
    if (activeSession == null) {
      return;
    }
    switch (activeSession.status) {
      case SessionStatus.running:
        await _sessionCoordinator.pauseSession(activeSession.id);
      case SessionStatus.paused:
        await _sessionCoordinator.resumeSession(activeSession.id);
      case SessionStatus.completed:
        return;
    }
  }

  Future<void> _runAppAction(
    DesktopActionHandler? handler,
    String actionLabel,
  ) async {
    if (handler == null) {
      throw StateError('$actionLabel is not currently available.');
    }
    await handler();
  }

  void _setCapability(
    DesktopIntegrationCapability capability,
    DesktopCapabilityState capabilityState,
  ) {
    final capabilities =
        Map<DesktopIntegrationCapability, DesktopCapabilityState>.of(
          _state.capabilities,
        )..[capability] = capabilityState;
    _setState(capabilities: capabilities);
  }

  void _setState({
    SessionStateSnapshot? session,
    Map<DesktopIntegrationCapability, DesktopCapabilityState>? capabilities,
    bool? isInitialized,
    bool? notificationsEnabled,
    String? globalShortcut,
    bool clearGlobalShortcut = false,
  }) {
    _state = _state.copyWith(
      session: session,
      capabilities: capabilities,
      isInitialized: isInitialized,
      notificationsEnabled: notificationsEnabled,
      globalShortcut: globalShortcut,
      clearGlobalShortcut: clearGlobalShortcut,
    );
    if (!_stateChanges.isClosed) {
      _stateChanges.add(_state);
    }
  }

  String _label(DesktopIntegrationCapability capability) =>
      switch (capability) {
        DesktopIntegrationCapability.notifications => 'notifications',
        DesktopIntegrationCapability.systemTray => 'system tray',
        DesktopIntegrationCapability.globalShortcut => 'global shortcut',
      };
}
