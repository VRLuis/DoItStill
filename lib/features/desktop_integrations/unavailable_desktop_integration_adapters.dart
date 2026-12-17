import '../sessions/session_coordinator.dart';
import '../preferences/mini_player_preferences.dart';
import 'desktop_integration_ports.dart';

const _unavailableReason =
    'This desktop integration is not configured on this platform.';

class UnavailableNotificationPort implements NotificationPort {
  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(DesktopNotificationAction action) onAction,
  }) async => const DesktopCapabilityState.unavailable(_unavailableReason);

  @override
  Future<void> showWorkCompletion() async {}

  @override
  Future<void> dispose() async {}
}

class UnavailableMiniPlayerPort implements MiniPlayerPort {
  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(MiniPlayerAction action) onAction,
    required Future<void> Function(MiniPlayerPreferences preferences)
    onPreferencesChanged,
    required MiniPlayerPreferences initialPreferences,
    required bool isDarkTheme,
  }) async => const DesktopCapabilityState.unavailable(_unavailableReason);

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {}

  @override
  Future<void> updateTheme(bool isDarkTheme) async {}

  @override
  Future<void> open() async {}

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {}
}

class UnavailableSystemTrayPort implements SystemTrayPort {
  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(SystemTrayAction action) onAction,
  }) async => const DesktopCapabilityState.unavailable(_unavailableReason);

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {}

  @override
  Future<void> dispose() async {}
}

class UnavailableGlobalShortcutPort implements GlobalShortcutPort {
  @override
  Future<DesktopCapabilityState> initialize({
    required String? accelerator,
    required Future<void> Function() onShortcutPressed,
  }) async => const DesktopCapabilityState.unavailable(_unavailableReason);

  @override
  Future<DesktopCapabilityState> setShortcut(String? accelerator) async =>
      const DesktopCapabilityState.unavailable(_unavailableReason);

  @override
  Future<void> dispose() async {}
}
