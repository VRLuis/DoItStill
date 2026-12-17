import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import 'desktop_integration_ports.dart';

class NativeGlobalShortcutPort implements GlobalShortcutPort {
  HotKey? _activeHotKey;
  Future<void> Function()? _onShortcutPressed;

  @override
  Future<DesktopCapabilityState> initialize({
    required String? accelerator,
    required Future<void> Function() onShortcutPressed,
  }) async {
    if (!Platform.isWindows && !Platform.isLinux) {
      return const DesktopCapabilityState.unavailable(
        'Global shortcuts are supported only on Windows and Linux.',
      );
    }
    _onShortcutPressed = onShortcutPressed;
    try {
      await hotKeyManager.unregisterAll();
    } on Object {
      return const DesktopCapabilityState.failed(
        'Existing shortcut registrations could not be cleared.',
      );
    }
    if (accelerator == null) {
      return const DesktopCapabilityState.available(
        message: 'Global quick capture is disabled; use the in-app button.',
      );
    }
    return setShortcut(accelerator);
  }

  @override
  Future<DesktopCapabilityState> setShortcut(String? accelerator) async {
    final previousHotKey = _activeHotKey;
    if (accelerator == null) {
      if (previousHotKey != null) {
        try {
          await hotKeyManager.unregister(previousHotKey);
        } on Object {
          return const DesktopCapabilityState.failed(
            'The existing global shortcut could not be removed.',
          );
        }
      }
      _activeHotKey = null;
      return const DesktopCapabilityState.available(
        message: 'Global quick capture is disabled; use the in-app button.',
      );
    }
    final onShortcutPressed = _onShortcutPressed;
    if (onShortcutPressed == null) {
      return const DesktopCapabilityState.failed(
        'The global shortcut service has not been initialized.',
      );
    }
    final hotKey = _hotKeyFor(accelerator, previousHotKey?.identifier);
    if (hotKey == null) {
      return const DesktopCapabilityState.failed(
        'Choose one of the supported quick-capture shortcuts.',
      );
    }
    if (previousHotKey != null &&
        previousHotKey.key == hotKey.key &&
        _sameModifiers(previousHotKey.modifiers, hotKey.modifiers)) {
      return const DesktopCapabilityState.available();
    }
    try {
      await hotKeyManager.register(
        hotKey,
        keyDownHandler: (_) => onShortcutPressed(),
      );
      _activeHotKey = hotKey;
      return const DesktopCapabilityState.available();
    } on PlatformException {
      return DesktopCapabilityState.failed(
        'Could not register $accelerator. It may already be in use or blocked by the desktop session.',
      );
    } on Object {
      return DesktopCapabilityState.failed(
        'Could not register $accelerator. The existing shortcut remains active.',
      );
    }
  }

  HotKey? _hotKeyFor(String accelerator, String? identifier) =>
      switch (accelerator) {
        'Ctrl+Shift+N' => HotKey(
          identifier: identifier,
          key: PhysicalKeyboardKey.keyN,
          modifiers: [HotKeyModifier.control, HotKeyModifier.shift],
          scope: HotKeyScope.system,
        ),
        'Ctrl+Alt+N' => HotKey(
          identifier: identifier,
          key: PhysicalKeyboardKey.keyN,
          modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
          scope: HotKeyScope.system,
        ),
        'Alt+Shift+N' => HotKey(
          identifier: identifier,
          key: PhysicalKeyboardKey.keyN,
          modifiers: [HotKeyModifier.alt, HotKeyModifier.shift],
          scope: HotKeyScope.system,
        ),
        _ => null,
      };

  bool _sameModifiers(
    List<HotKeyModifier>? first,
    List<HotKeyModifier>? second,
  ) =>
      first?.toSet().difference(second?.toSet() ?? {}).isEmpty == true &&
      second?.toSet().difference(first?.toSet() ?? {}).isEmpty == true;

  @override
  Future<void> dispose() async {
    final activeHotKey = _activeHotKey;
    _activeHotKey = null;
    _onShortcutPressed = null;
    if (activeHotKey != null) {
      await hotKeyManager.unregister(activeHotKey);
    }
  }
}
