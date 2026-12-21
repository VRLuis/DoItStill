import 'dart:async';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../sessions/session_coordinator.dart';
import '../sessions/session_repository.dart';
import '../preferences/mini_player_preferences.dart';
import 'desktop_integration_ports.dart';
import 'mini_player_window_configuration.dart';

class MiniPlayerWindow extends StatefulWidget {
  const MiniPlayerWindow({required this.configuration, super.key});

  final MiniPlayerWindowConfiguration configuration;

  @override
  State<MiniPlayerWindow> createState() => _MiniPlayerWindowState();
}

class _MiniPlayerWindowState extends State<MiniPlayerWindow> {
  static const _channel = WindowMethodChannel(
    'do_right_now/mini_player',
    mode: ChannelMode.bidirectional,
  );

  late SessionStateSnapshot? _session = widget.configuration.session;
  late MiniPlayerPreferences _preferences = widget.configuration.preferences;
  late bool _isDarkTheme = widget.configuration.isDarkTheme;
  Window? _nativeWindow;
  ListenerId? _windowListener;
  Timer? _geometrySaveTimer;
  bool _isAlwaysOnTop = false;
  bool _isOpacitySupported = true;
  bool _isShuttingDown = false;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_handleParentMessage);
    unawaited(_configureWindow());
  }

  Future<void> _configureWindow() async {
    try {
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        _nativeWindow = window;
        window.title = 'DoRightNow Mini-player';
        window.minimumSize = const Size(300, 200).toNative();
        window.setSize(
          Size(_preferences.width, _preferences.height).toNative(),
          false,
        );
        final left = _preferences.left;
        final top = _preferences.top;
        if (left != null && top != null) {
          window.position = Offset(left, top).toNative();
        } else {
          window.center();
        }
        try {
          window.opacity = _preferences.opacity;
          _isOpacitySupported =
              (window.opacity - _preferences.opacity).abs() < 0.02;
        } on Object {
          _isOpacitySupported = false;
        }
        try {
          window.isAlwaysOnTop = true;
          _isAlwaysOnTop = window.isAlwaysOnTop;
        } on Object {
          _isAlwaysOnTop = false;
        }
        _windowListener = window.addListener(_handleWindowEvent);
      }
    } on Object {
      _isAlwaysOnTop = false;
      _isOpacitySupported = false;
    }
    if (mounted) {
      setState(() {});
    }
    try {
      await _channel.invokeMethod<void>('ready');
    } on Object {
      // The main window may have closed while this window was starting.
    }
  }

  Future<Object?> _handleParentMessage(MethodCall call) async {
    switch (call.method) {
      case 'update_session':
        final encodedConfiguration =
            (call.arguments as Map<Object?, Object?>?)?['session'];
        if (encodedConfiguration is String) {
          final configuration = MiniPlayerWindowConfiguration.tryParse(
            encodedConfiguration,
          );
          if (configuration != null && mounted) {
            setState(() => _session = configuration.session);
          }
        }
        return null;
      case 'update_theme':
        final isDarkTheme =
            (call.arguments as Map<Object?, Object?>?)?['isDarkTheme'];
        if (isDarkTheme is bool && mounted) {
          setState(() => _isDarkTheme = isDarkTheme);
        }
        return null;
      case 'shutdown':
        _isShuttingDown = true;
        final window = _nativeWindow;
        if (window != null && !window.close()) {
          _isShuttingDown = false;
        }
        return null;
      default:
        throw MissingPluginException(
          'Unknown mini-player command: ${call.method}',
        );
    }
  }

  Future<void> _handleWindowEvent(WindowEvent event) async {
    if (event is WindowCloseRequestedEvent) {
      if (_isShuttingDown) {
        return;
      }
      event.request.cancel();
      await _sendAction(MiniPlayerAction.close);
      return;
    }
    if (event is WindowMovedEvent || event is WindowResizedEvent) {
      _scheduleGeometrySave();
    }
  }

  void _scheduleGeometrySave() {
    final window = _nativeWindow;
    if (window == null) {
      return;
    }
    _geometrySaveTimer?.cancel();
    _geometrySaveTimer = Timer(const Duration(milliseconds: 300), () {
      final position = window.position.toOffset();
      final size = window.size.toSize();
      _preferences = _preferences.copyWith(
        left: position.dx,
        top: position.dy,
        width: size.width,
        height: size.height,
      );
      unawaited(_publishPreferences());
    });
  }

  void _updateOpacity(double opacity) {
    setState(() {
      _preferences = _preferences.copyWith(opacity: opacity);
    });
    final window = _nativeWindow;
    if (window != null && _isOpacitySupported) {
      try {
        window.opacity = opacity;
      } on Object {
        setState(() => _isOpacitySupported = false);
      }
    }
    unawaited(_publishPreferences());
  }

  Future<void> _publishPreferences() async {
    try {
      await _channel.invokeMethod<void>('preferences_changed', {
        'preferences': _preferences.toJson(),
      });
    } on Object {
      // Local controls remain usable if the main window is no longer available.
    }
  }

  Future<void> _sendAction(MiniPlayerAction action) async {
    try {
      await _channel.invokeMethod<void>('action', {
        'action': switch (action) {
          MiniPlayerAction.pause => 'pause',
          MiniPlayerAction.resume => 'resume',
          MiniPlayerAction.close => 'close',
        },
      });
    } on Object {
      // The main window owns session actions and may already have exited.
    }
  }

  @override
  void dispose() {
    _geometrySaveTimer?.cancel();
    final listener = _windowListener;
    if (listener != null) {
      _nativeWindow?.removeListener(listener);
    }
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DoRightNow Mini-player',
    debugShowCheckedModeBanner: false,
    theme: _miniPlayerTheme(Brightness.light),
    darkTheme: _miniPlayerTheme(Brightness.dark),
    themeMode: _isDarkTheme ? ThemeMode.dark : ThemeMode.light,
    home: MiniPlayerSurface(
      session: _session,
      preferences: _preferences,
      isAlwaysOnTop: _isAlwaysOnTop,
      isOpacitySupported: _isOpacitySupported,
      onAction: _sendAction,
      onOpacityChanged: _updateOpacity,
    ),
  );
}

class MiniPlayerSurface extends StatefulWidget {
  const MiniPlayerSurface({
    required this.session,
    required this.preferences,
    required this.isAlwaysOnTop,
    required this.isOpacitySupported,
    required this.onAction,
    required this.onOpacityChanged,
    super.key,
  });

  final SessionStateSnapshot? session;
  final MiniPlayerPreferences preferences;
  final bool isAlwaysOnTop;
  final bool isOpacitySupported;
  final Future<void> Function(MiniPlayerAction action) onAction;
  final ValueChanged<double> onOpacityChanged;

  @override
  State<MiniPlayerSurface> createState() => _MiniPlayerSurfaceState();
}

class _MiniPlayerSurfaceState extends State<MiniPlayerSurface> {
  Timer? _displayTimer;

  @override
  void initState() {
    super.initState();
    _displayTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _displayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeSession = widget.session?.activeSession;
    final elapsedSeconds =
        activeSession?.elapsedAt(DateTime.now().toUtc()) ?? 0;
    final targetSeconds = activeSession?.targetSeconds;
    final isRunning = activeSession?.status == SessionStatus.running;
    final isPaused = activeSession?.status == SessionStatus.paused;
    final displayedSeconds = targetSeconds == null
        ? elapsedSeconds
        : (targetSeconds - elapsedSeconds).clamp(0, targetSeconds);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.center_focus_strong, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'FOCUS PLAYER',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close mini-player',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => widget.onAction(MiniPlayerAction.close),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                activeSession?.taskTitle ?? 'No active session',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                activeSession == null
                    ? 'Start a timer from a task to see it here.'
                    : isPaused
                    ? 'Paused'
                    : 'In progress',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              Semantics(
                label: targetSeconds == null
                    ? 'Elapsed time'
                    : 'Time remaining',
                child: Text(
                  _formatDuration(displayedSeconds),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.center,
                child: FilledButton.icon(
                  onPressed: activeSession == null
                      ? null
                      : () => widget.onAction(
                          isRunning
                              ? MiniPlayerAction.pause
                              : MiniPlayerAction.resume,
                        ),
                  icon: Icon(isRunning ? Icons.pause : Icons.play_arrow),
                  label: Text(isRunning ? 'Pause' : 'Resume'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Transparency'),
                  const Spacer(),
                  Text('${(widget.preferences.opacity * 100).round()}%'),
                ],
              ),
              Slider(
                label: 'Window opacity',
                min: 0.5,
                max: 1,
                divisions: 10,
                value: widget.preferences.opacity.clamp(0.5, 1),
                onChanged: widget.onOpacityChanged,
              ),
              if (!widget.isAlwaysOnTop || !widget.isOpacitySupported) ...[
                const SizedBox(height: 4),
                Text(
                  _fallbackMessage(
                    alwaysOnTopAvailable: widget.isAlwaysOnTop,
                    opacitySupported: widget.isOpacitySupported,
                  ),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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

String _fallbackMessage({
  required bool alwaysOnTopAvailable,
  required bool opacitySupported,
}) {
  if (!alwaysOnTopAvailable && !opacitySupported) {
    return 'Always-on-top and transparency are unavailable here; this remains a normal window.';
  }
  if (!alwaysOnTopAvailable) {
    return 'Always-on-top is unavailable here; this remains a normal window.';
  }
  return 'Transparency is unavailable here; the window remains fully opaque.';
}

ThemeData _miniPlayerTheme(Brightness brightness) {
  const buttonStyle = ButtonStyle(
    mouseCursor: WidgetStateMouseCursor.clickable,
  );
  final colorScheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF397564),
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
    iconButtonTheme: IconButtonThemeData(style: buttonStyle),
  );
}
