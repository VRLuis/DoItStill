import '../sessions/session_coordinator.dart';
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
