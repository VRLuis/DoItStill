import 'dart:io';

import 'package:tray_manager/tray_manager.dart';

import '../sessions/session_coordinator.dart';
import '../sessions/session_repository.dart';
import 'desktop_integration_ports.dart';

class NativeSystemTrayPort implements SystemTrayPort {
  static const _iconAsset = 'assets/icons/tray_icon.png';

  TrayIcon? _trayIcon;
  Menu? _menu;
  Image? _iconImage;
  List<MenuItem> _menuItems = [];
  ListenerId? _trayListener;
  ListenerId? _menuListener;
  MenuItem? _statusItem;
  MenuItem? _pauseResumeItem;
  Future<void> Function(SystemTrayAction action)? _onAction;

  late final _menuItemActions = <MenuItemId, SystemTrayAction>{};

  @override
  Future<DesktopCapabilityState> initialize({
    required Future<void> Function(SystemTrayAction action) onAction,
  }) async {
    if (!Platform.isWindows && !Platform.isLinux) {
      return const DesktopCapabilityState.unavailable(
        'The system tray is supported only on Windows and Linux.',
      );
    }
    try {
      final trayIcon = TrayIcon.create();
      final menu = Menu.create();
      final iconImage = ImageAsset.fromAsset(_iconAsset);
      if (trayIcon == null || menu == null || iconImage == null) {
        trayIcon?.dispose();
        menu?.dispose();
        iconImage?.dispose();
        return const DesktopCapabilityState.unavailable(
          'A system tray icon could not be created on this desktop.',
        );
      }

      _trayIcon = trayIcon;
      _menu = menu;
      _iconImage = iconImage;
      _onAction = onAction;
      trayIcon.icon = iconImage;
      trayIcon.setTitle('DoRightNow');
      trayIcon.setTooltip('DoRightNow');

      final statusItem = _createMenuItem('No active focus session');
      statusItem.isEnabled = false;
      final openItem = _createMenuItem('Open DoRightNow');
      final pauseResumeItem = _createMenuItem('Pause focus timer');
      pauseResumeItem.isEnabled = false;
      final quitItem = _createMenuItem('Quit');
      _statusItem = statusItem;
      _pauseResumeItem = pauseResumeItem;
      _menuItemActions[openItem.id] = SystemTrayAction.open;
      _menuItemActions[pauseResumeItem.id] = SystemTrayAction.pauseResume;
      _menuItemActions[quitItem.id] = SystemTrayAction.quit;
      menu.addItem(statusItem);
      menu.addSeparator();
      menu.addItem(openItem);
      menu.addItem(pauseResumeItem);
      menu.addSeparator();
      menu.addItem(quitItem);

      trayIcon.setContextMenu(menu);
      trayIcon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      _trayListener = trayIcon.addListener(_handleTrayEvent);
      _menuListener = menu.addListener(_handleMenuEvent);
      if (!trayIcon.setVisible(true)) {
        await dispose();
        return const DesktopCapabilityState.unavailable(
          'The operating system did not make the system tray icon visible.',
        );
      }
      return const DesktopCapabilityState.available();
    } on Object {
      await dispose();
      return const DesktopCapabilityState.unavailable(
        'The system tray is not available in this desktop session.',
      );
    }
  }

  MenuItem _createMenuItem(String label) {
    final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
    if (item == null) {
      throw StateError('A system tray menu item could not be created.');
    }
    _menuItems.add(item);
    return item;
  }

  @override
  Future<void> updateSessionState(SessionStateSnapshot state) async {
    final statusItem = _statusItem;
    final item = _pauseResumeItem;
    if (statusItem == null || item == null) {
      return;
    }
    final activeSession = state.activeSession;
    if (activeSession == null) {
      statusItem.label = 'No active focus session';
      item.label = 'Pause focus timer';
      item.isEnabled = false;
      return;
    }
    final isRunning = activeSession.status == SessionStatus.running;
    final isPaused = activeSession.status == SessionStatus.paused;
    final elapsedSeconds = activeSession.elapsedAt(state.sampledAt);
    final targetSeconds = activeSession.targetSeconds;
    final displayedSeconds = targetSeconds == null
        ? elapsedSeconds
        : (targetSeconds - elapsedSeconds).clamp(0, targetSeconds).toInt();
    final timeLabel = _formatDuration(displayedSeconds);
    final modeLabel = switch (activeSession.mode) {
      SessionMode.pomodoroWork => 'Focus',
      SessionMode.shortBreak => 'Short break',
      SessionMode.longBreak => 'Long break',
      SessionMode.stopwatch => 'Stopwatch',
      SessionMode.countdown => 'Countdown',
    };
    final statusLabel = isPaused ? 'Paused' : 'Running';
    statusItem.label = '$modeLabel · $timeLabel · $statusLabel';
    item.label = isPaused ? 'Resume focus timer' : 'Pause focus timer';
    item.isEnabled = isRunning || isPaused;
  }

  Future<void> _handleTrayEvent(TrayIconEvent event) async {
    if (event is TrayIconClickedEvent || event is TrayIconDoubleClickedEvent) {
      await _onAction?.call(SystemTrayAction.open);
    }
  }

  Future<void> _handleMenuEvent(MenuEvent event) async {
    if (event is! MenuItemClickedEvent) {
      return;
    }
    final action = _menuItemActions[event.itemId];
    if (action != null) {
      await _onAction?.call(action);
    }
  }

  @override
  Future<void> dispose() async {
    final trayIcon = _trayIcon;
    final menu = _menu;
    final trayListener = _trayListener;
    final menuListener = _menuListener;
    if (trayIcon != null) {
      trayIcon.setVisible(false);
      if (trayListener != null) {
        trayIcon.removeListener(trayListener);
      }
      trayIcon.setContextMenu(null);
    }
    if (menu != null) {
      if (menuListener != null) {
        menu.removeListener(menuListener);
      }
      menu.clear();
    }
    for (final item in _menuItems) {
      item.dispose();
    }
    _menuItems = [];
    menu?.dispose();
    trayIcon?.dispose();
    _iconImage?.dispose();
    _trayIcon = null;
    _menu = null;
    _iconImage = null;
    _trayListener = null;
    _menuListener = null;
    _statusItem = null;
    _pauseResumeItem = null;
    _menuItemActions.clear();
    _onAction = null;
  }
}

String _formatDuration(int seconds) {
  final hours = seconds ~/ Duration.secondsPerHour;
  final minutes = (seconds ~/ Duration.secondsPerMinute) % 60;
  final remainingSeconds = seconds % Duration.secondsPerMinute;
  final minuteText = minutes.toString().padLeft(2, '0');
  final secondText = remainingSeconds.toString().padLeft(2, '0');
  return hours > 0
      ? '${hours.toString().padLeft(2, '0')}:$minuteText:$secondText'
      : '$minuteText:$secondText';
}
