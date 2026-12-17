import 'dart:async';
import 'dart:io';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/services.dart';

import '../sessions/session_coordinator.dart';
import '../preferences/mini_player_preferences.dart';
import 'desktop_integration_ports.dart';
import 'mini_player_window_configuration.dart';

class DesktopMultiWindowMiniPlayerPort implements MiniPlayerPort {
  static const _channelName = 'do_right_now/mini_player';
  static const _readyTimeout = Duration(seconds: 10);

  final _channel = const WindowMethodChannel(
    _channelName,
    mode: ChannelMode.bidirectional,
  );
  WindowController? _miniPlayerController;
  Future<void> Function(MiniPlayerAction action)? _onAction;
  Future<void> Function(MiniPlayerPreferences preferences)?
  _onPreferencesChanged;
  SessionStateSnapshot? _session;
  MiniPlayerPreferences _preferences = MiniPlayerPreferences.defaults;
  bool _isDarkTheme = false;
  Completer<void>? _windowReady;
  bool _isDisposed = false;

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(MiniPlayerAction action) onAction,
    required Future<void> Function(MiniPlayerPreferences preferences)
    onPreferencesChanged,
    required MiniPlayerPreferences initialPreferences,
    required bool isDarkTheme,
  }) async {
    if (!Platform.isWindows && !Platform.isLinux) {
      return const DesktopCapabilityState.unavailable(
        'The mini-player is supported only on Windows and Linux.',
      );
    }
    try {
      await WindowController.fromCurrentEngine();
      _onAction = onAction;
      _onPreferencesChanged = onPreferencesChanged;
      _preferences = initialPreferences;
      _isDarkTheme = isDarkTheme;
      _channel.setMethodCallHandler(_handleWindowMessage);
      return const DesktopCapabilityState.available();
    } on Object {
      return const DesktopCapabilityState.unavailable(
        'The native multi-window service is not available on this desktop.',
      );
    }
  }

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {
    _session = state;
    await _sendToWindow('update_session', {
      'session': MiniPlayerWindowConfiguration(
        session: state,
        preferences: _preferences,
        isDarkTheme: _isDarkTheme,
      ).toArguments(),
    });
  }

  @override
  Future<void> updateTheme(bool isDarkTheme) async {
    _isDarkTheme = isDarkTheme;
    await _sendToWindow('update_theme', {'isDarkTheme': isDarkTheme});
  }

  @override
  Future<void> open() async {
    if (_isDisposed) {
      throw StateError('The mini-player adapter has been disposed.');
    }
    var controller = _miniPlayerController;
    if (controller == null) {
      _windowReady = Completer<void>();
      controller = await WindowController.create(
        WindowConfiguration(
          hiddenAtLaunch: true,
          arguments: MiniPlayerWindowConfiguration(
            session: _session,
            preferences: _preferences,
            isDarkTheme: _isDarkTheme,
          ).toArguments(),
        ),
      );
      _miniPlayerController = controller;
      try {
        await _windowReady!.future.timeout(_readyTimeout);
      } on Object {
        _miniPlayerController = null;
        rethrow;
      } finally {
        _windowReady = null;
      }
    }
    await controller.show();
  }

  @override
  Future<void> close() async {
    await _miniPlayerController?.hide();
  }

  @override
  Future<void> dispose() async {
    _isDisposed = true;
    _channel.setMethodCallHandler(null);
    final controller = _miniPlayerController;
    _miniPlayerController = null;
    if (controller != null) {
      try {
        await controller.invokeMethod<void>('shutdown');
      } on Object {
        await controller.hide();
      }
    }
  }

  Future<void> _sendToWindow(String method, Object? arguments) async {
    final controller = _miniPlayerController;
    if (controller == null) {
      return;
    }
    await controller.invokeMethod(method, arguments);
  }

  Future<Object?> _handleWindowMessage(MethodCall call) async {
    final arguments = call.arguments;
    switch (call.method) {
      case 'ready':
        final ready = _windowReady;
        if (ready != null && !ready.isCompleted) {
          ready.complete();
        }
        return null;
      case 'action':
        final actionName = (arguments as Map<Object?, Object?>?)?['action'];
        final action = switch (actionName) {
          'pause' => MiniPlayerAction.pause,
          'resume' => MiniPlayerAction.resume,
          'close' => MiniPlayerAction.close,
          _ => null,
        };
        if (action != null) {
          await _onAction?.call(action);
        }
        return null;
      case 'preferences_changed':
        final preferenceJson =
            (arguments as Map<Object?, Object?>?)?['preferences'];
        if (preferenceJson is Map<Object?, Object?>) {
          _preferences = MiniPlayerPreferences.fromJson(preferenceJson);
          await _onPreferencesChanged?.call(_preferences);
        }
        return null;
      default:
        throw MissingPluginException(
          'Unknown mini-player message: ${call.method}',
        );
    }
  }
}
