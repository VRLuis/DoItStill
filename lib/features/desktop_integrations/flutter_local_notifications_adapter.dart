import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'desktop_integration_ports.dart';

class FlutterLocalNotificationsAdapter implements NotificationPort {
  FlutterLocalNotificationsAdapter({
    FlutterLocalNotificationsPlugin? plugin,
    TargetPlatform Function()? targetPlatform,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _targetPlatform = targetPlatform ?? (() => defaultTargetPlatform);

  static const _applicationName = 'DoRightNow';
  static const _applicationUserModelId = 'com.dorightnow.desktop';
  static const _applicationGuid = '8e2d29a4-4f3e-45bd-a9e1-41cda6b11b28';
  static const _snoozeActionId = 'snoozeTwoMinutes';
  static const _skipActionId = 'skip';

  final FlutterLocalNotificationsPlugin _plugin;
  final TargetPlatform Function() _targetPlatform;
  Future<void> Function(DesktopNotificationAction action)? _onAction;

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(DesktopNotificationAction action) onAction,
  }) async {
    final platform = _targetPlatform();
    final settings = switch (platform) {
      TargetPlatform.linux => const InitializationSettings(
        linux: LinuxInitializationSettings(defaultActionName: 'Open'),
      ),
      TargetPlatform.windows => const InitializationSettings(
        windows: WindowsInitializationSettings(
          appName: _applicationName,
          appUserModelId: _applicationUserModelId,
          guid: _applicationGuid,
        ),
      ),
      _ => null,
    };
    if (settings == null) {
      return const DesktopCapabilityState.unavailable(
        'Desktop notifications are supported on Windows and Linux only.',
      );
    }

    _onAction = onAction;
    final initialized = await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleResponse,
    );
    if (initialized != true) {
      return const DesktopCapabilityState.unavailable(
        'The notification service did not initialize.',
      );
    }

    if (platform == TargetPlatform.linux) {
      final linuxPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            LinuxFlutterLocalNotificationsPlugin
          >();
      final capabilities = await linuxPlugin?.getCapabilities();
      if (capabilities?.actions != true) {
        return const DesktopCapabilityState.unavailable(
          'The notification service does not support notification actions.',
        );
      }
    }

    return const DesktopCapabilityState.available();
  }

  @override
  Future<void> showWorkCompletion() async {
    final platform = _targetPlatform();
    final details = switch (platform) {
      TargetPlatform.linux => const NotificationDetails(
        linux: LinuxNotificationDetails(
          suppressSound: true,
          actions: [
            LinuxNotificationAction(
              key: _snoozeActionId,
              label: 'Snooze 2 min',
            ),
            LinuxNotificationAction(key: _skipActionId, label: 'Skip'),
          ],
        ),
      ),
      TargetPlatform.windows => NotificationDetails(
        windows: WindowsNotificationDetails(
          audio: WindowsNotificationAudio.silent(),
          actions: const [
            WindowsAction(content: 'Snooze 2 min', arguments: _snoozeActionId),
            WindowsAction(content: 'Skip', arguments: _skipActionId),
          ],
        ),
      ),
      _ => null,
    };
    if (details == null) {
      throw UnsupportedError('Desktop notifications are not supported here.');
    }

    await _plugin.show(
      id: 1,
      title: 'Work interval complete',
      body: 'Your focused work time is over. Take a short break, or skip it.',
      notificationDetails: details,
      payload: 'work_completion',
    );
  }

  @override
  Future<void> dispose() async {
    _onAction = null;
  }

  void _handleResponse(NotificationResponse response) {
    final action = switch (response.actionId) {
      _snoozeActionId => DesktopNotificationAction.snoozeTwoMinutes,
      _skipActionId => DesktopNotificationAction.skip,
      _ => null,
    };
    final handler = _onAction;
    if (action != null && handler != null) {
      unawaited(handler(action));
    }
  }
}
