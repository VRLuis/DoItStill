import '../sessions/session_coordinator.dart';
import '../preferences/mini_player_preferences.dart';

enum DesktopIntegrationCapability {
  notifications,
  miniPlayer,
  systemTray,
  globalShortcut,
}

enum DesktopIntegrationStatus { initializing, available, unavailable, failed }

class DesktopCapabilityState {
  const DesktopCapabilityState({required this.status, this.message});

  const DesktopCapabilityState.initializing()
    : this(status: DesktopIntegrationStatus.initializing);

  const DesktopCapabilityState.available({String? message})
    : this(status: DesktopIntegrationStatus.available, message: message);

  const DesktopCapabilityState.unavailable(String message)
    : this(status: DesktopIntegrationStatus.unavailable, message: message);

  const DesktopCapabilityState.failed(String message)
    : this(status: DesktopIntegrationStatus.failed, message: message);

  final DesktopIntegrationStatus status;
  final String? message;

  bool get isAvailable => status == DesktopIntegrationStatus.available;
}

enum DesktopNotificationAction { snoozeTwoMinutes, skip }

enum MiniPlayerAction { pause, resume, close }

enum SystemTrayAction { open, pauseResume, quit }

abstract interface class NotificationPort {
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(DesktopNotificationAction action) onAction,
  });

  Future<void> showWorkCompletion();

  Future<void> dispose();
}

abstract interface class MiniPlayerPort {
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(MiniPlayerAction action) onAction,
    required Future<void> Function(MiniPlayerPreferences preferences)
    onPreferencesChanged,
    required MiniPlayerPreferences initialPreferences,
    required bool isDarkTheme,
  });

  Future<void> updateSessionState(SessionStateSnapshot state);

  Future<void> updateTheme(bool isDarkTheme);

  Future<void> open();

  Future<void> close();

  Future<void> dispose();
}

abstract interface class SystemTrayPort {
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(SystemTrayAction action) onAction,
  });

  Future<void> updateSessionState(SessionStateSnapshot state);

  Future<void> dispose();
}

abstract interface class GlobalShortcutPort {
  Future<DesktopCapabilityState> initialize({
    required String? accelerator,
    required Future<void> Function() onShortcutPressed,
  });

  Future<DesktopCapabilityState> setShortcut(String? accelerator);

  Future<void> dispose();
}
