import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/window_manager.dart';

import '../features/desktop_integrations/desktop_integration_coordinator.dart';
import '../features/desktop_integrations/desktop_integration_ports.dart';
import '../features/desktop_integrations/desktop_multi_window_mini_player_port.dart';
import '../features/desktop_integrations/flutter_local_notifications_adapter.dart';
import '../features/desktop_integrations/native_global_shortcut_port.dart';
import '../features/desktop_integrations/native_system_tray_port.dart';
import '../features/persistence/local_database.dart';
import '../features/persistence/sqlite_global_shortcut_preference_store.dart';
import '../features/persistence/sqlite_mini_player_preference_store.dart';
import '../features/persistence/sqlite_notification_preference_store.dart';
import '../features/persistence/sqlite_theme_preference_store.dart';
import '../features/preferences/theme_preference.dart';
import '../features/sessions/session_coordinator.dart';
import '../features/sessions/session_repository.dart';
import '../features/sessions/session_settings_repository.dart';
import '../features/tasks/task_repository.dart';
import 'main_shell.dart';
import 'quick_task_capture_dialog.dart';

class DoRightNowApp extends StatefulWidget {
  const DoRightNowApp({
    super.key,
    this.localDatabase,
    this.notificationPort,
    this.miniPlayerPort,
    this.systemTrayPort,
    this.globalShortcutPort,
  });

  final LocalDatabase? localDatabase;
  final NotificationPort? notificationPort;
  final MiniPlayerPort? miniPlayerPort;
  final SystemTrayPort? systemTrayPort;
  final GlobalShortcutPort? globalShortcutPort;

  @override
  State<DoRightNowApp> createState() => _DoRightNowAppState();
}

class _DoRightNowAppState extends State<DoRightNowApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final LocalDatabase _localDatabase;
  Database? _database;
  TaskRepository? _taskRepository;
  SessionCoordinator? _sessionCoordinator;
  DesktopIntegrationCoordinator? _desktopIntegrationCoordinator;
  Window? _mainWindow;
  ListenerId? _mainWindowListener;
  ThemePreferenceStore? _themePreferenceStore;
  AppThemePreference _themePreference = AppThemePreference.system;
  DatabaseRecoveryRequired? _recoveryRequired;
  String? _startupErrorMessage;
  bool _isInitializingPersistence = true;
  bool _isQuitting = false;
  int _quickCaptureGeneration = 0;

  @override
  void initState() {
    super.initState();
    _localDatabase = widget.localDatabase ?? LocalDatabase();
    _captureMainWindow();
    unawaited(_initializePersistence());
  }

  void _captureMainWindow() {
    if (!Platform.isWindows && !Platform.isLinux) {
      return;
    }
    try {
      final window = WindowManager.instance.getCurrent();
      if (window == null) {
        return;
      }
      _mainWindow = window;
      _mainWindowListener = window.addListener(_handleMainWindowEvent);
    } on Object {
      // The app can still run when native window management is unavailable.
    }
  }

  Future<void> _handleMainWindowEvent(WindowEvent event) async {
    if (event is! WindowCloseRequestedEvent || _isQuitting) {
      return;
    }
    final trayAvailable =
        _desktopIntegrationCoordinator?.state
            .capability(DesktopIntegrationCapability.systemTray)
            .isAvailable ??
        false;
    if (trayAvailable) {
      event.request.cancel();
      _mainWindow?.hide();
      return;
    }
    event.request.cancel();
    await _closeApplication();
  }

  Future<void> _showMainWindow() async {
    final window = _mainWindow;
    if (window == null) {
      throw StateError('The main window is unavailable.');
    }
    window.show();
    window.focus();
  }

  Future<void> _quitApplication() => _closeApplication();

  Future<void> _closeApplication() async {
    if (_isQuitting) {
      return;
    }
    final window = _mainWindow;
    if (window == null) {
      throw StateError('The main window is unavailable.');
    }
    _isQuitting = true;
    try {
      await _desktopIntegrationCoordinator?.dispose();
      if (!window.close()) {
        throw StateError('The main window could not be closed.');
      }
    } on Object {
      _isQuitting = false;
      rethrow;
    }
  }

  Future<void> _initializePersistence() async {
    try {
      final database = await _localDatabase.open();
      if (!mounted) {
        await database.close();
        return;
      }
      final themePreferenceStore = SqliteThemePreferenceStore(
        localDatabase: _localDatabase,
        database: database,
      );
      final themePreference = await themePreferenceStore.load();
      _taskRepository = TaskRepository(
        localDatabase: _localDatabase,
        database: database,
      );
      final sessionRepository = SessionRepository(
        localDatabase: _localDatabase,
        database: database,
      );
      final settingsRepository = SessionSettingsRepository(
        localDatabase: _localDatabase,
        database: database,
      );
      final sessionCoordinator = SessionCoordinator(
        sessionStore: sessionRepository,
        settingsStore: settingsRepository,
      );
      final desktopIntegrationCoordinator = DesktopIntegrationCoordinator(
        sessionCoordinator: sessionCoordinator,
        notificationPort:
            widget.notificationPort ?? FlutterLocalNotificationsAdapter(),
        miniPlayerPort:
            widget.miniPlayerPort ?? DesktopMultiWindowMiniPlayerPort(),
        systemTrayPort: widget.systemTrayPort ?? NativeSystemTrayPort(),
        globalShortcutPort:
            widget.globalShortcutPort ?? NativeGlobalShortcutPort(),
        globalShortcutPreferenceStore: SqliteGlobalShortcutPreferenceStore(
          localDatabase: _localDatabase,
          database: database,
        ),
        notificationPreferenceStore: SqliteNotificationPreferenceStore(
          localDatabase: _localDatabase,
          database: database,
        ),
        miniPlayerPreferenceStore: SqliteMiniPlayerPreferenceStore(
          localDatabase: _localDatabase,
          database: database,
        ),
        onOpenMainWindow: _showMainWindow,
        onQuickCaptureRequested: _requestQuickCapture,
        onQuitRequested: _quitApplication,
      );
      try {
        await desktopIntegrationCoordinator.initialize();
      } on Object {
        await desktopIntegrationCoordinator.dispose();
        await sessionCoordinator.dispose();
        await database.close();
        rethrow;
      }
      if (!mounted) {
        await desktopIntegrationCoordinator.dispose();
        await sessionCoordinator.dispose();
        await database.close();
        return;
      }
      _sessionCoordinator = sessionCoordinator;
      _desktopIntegrationCoordinator = desktopIntegrationCoordinator;
      setState(() {
        _database = database;
        _themePreferenceStore = themePreferenceStore;
        _themePreference = themePreference;
        _recoveryRequired = null;
        _startupErrorMessage = null;
        _isInitializingPersistence = false;
      });
    } on DatabaseRecoveryRequired catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _recoveryRequired = error;
        _startupErrorMessage = error.userMessage;
        _isInitializingPersistence = false;
      });
    } on PersistenceException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _startupErrorMessage = error.userMessage;
        _isInitializingPersistence = false;
      });
    }
  }

  Future<void> _completeRecovery() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _isInitializingPersistence = true;
      _startupErrorMessage = null;
    });
    await _initializePersistence();
  }

  Future<void> _saveThemePreference(AppThemePreference preference) async {
    final themePreferenceStore = _themePreferenceStore;
    if (themePreferenceStore == null || preference == _themePreference) {
      return;
    }
    await themePreferenceStore.save(preference);
    if (mounted) {
      setState(() => _themePreference = preference);
    }
  }

  Future<void> _reloadThemePreference() async {
    final themePreferenceStore = _themePreferenceStore;
    if (themePreferenceStore == null) {
      return;
    }
    final themePreference = await themePreferenceStore.load();
    if (mounted) {
      setState(() => _themePreference = themePreference);
    }
  }

  Future<void> _requestQuickCapture() async {
    final taskRepository = _taskRepository;
    var dialogContext = _navigatorKey.currentContext;
    if (taskRepository == null || dialogContext == null) {
      return;
    }
    if (_mainWindow != null) {
      await _showMainWindow();
      if (!mounted) {
        return;
      }
      dialogContext = _navigatorKey.currentContext;
      if (dialogContext == null || !dialogContext.mounted) {
        return;
      }
    }
    if (!dialogContext.mounted) {
      return;
    }
    final capture = await showDialog<QuickTaskCapture>(
      context: dialogContext,
      builder: (context) => const QuickTaskCaptureDialog(),
    );
    if (capture == null || !mounted || !dialogContext.mounted) {
      return;
    }
    try {
      await taskRepository.createTask(title: capture.title, note: capture.note);
      if (!mounted || !dialogContext.mounted) {
        return;
      }
      setState(() => _quickCaptureGeneration++);
      ScaffoldMessenger.maybeOf(dialogContext)
          ?.showSnackBar(const SnackBar(content: Text('Task captured.')));
    } on PersistenceException catch (error) {
      if (mounted && dialogContext.mounted) {
        ScaffoldMessenger.maybeOf(dialogContext)
            ?.showSnackBar(SnackBar(content: Text(error.userMessage)));
      }
    }
  }

  @override
  void dispose() {
    final listener = _mainWindowListener;
    if (listener != null) {
      _mainWindow?.removeListener(listener);
    }
    unawaited(_disposeServices());
    super.dispose();
  }

  Future<void> _disposeServices() async {
    await _desktopIntegrationCoordinator?.dispose();
    await _sessionCoordinator?.dispose();
    await _database?.close();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'DoRightNow',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: switch (_themePreference) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
      },
      home: _isInitializingPersistence
          ? const Scaffold(body: Center(child: Text('Preparing local data…')))
          : MainShell(
              persistenceErrorMessage: _recoveryRequired == null
                  ? _startupErrorMessage
                  : null,
              taskRepository: _taskRepository,
              sessionCoordinator: _sessionCoordinator,
              desktopIntegrationCoordinator: _desktopIntegrationCoordinator,
              localDatabase: _localDatabase,
              database: _database,
              recoveryRequired: _recoveryRequired,
              onRecoveryComplete: _completeRecovery,
              themePreference: _themePreference,
              onThemePreferenceChanged: _saveThemePreference,
              onPreferencesRestored: _reloadThemePreference,
              onQuickCaptureRequested: _requestQuickCapture,
              quickCaptureGeneration: _quickCaptureGeneration,
            ),
    );
  }
}

ThemeData _buildTheme(Brightness brightness) {
  const seedColor = Color(0xFF397564);
  final isDark = brightness == Brightness.dark;
  final baseColorScheme = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
  );
  final appSurface = isDark ? const Color(0xFF1D2823) : const Color(0xFFFCFBF8);
  final colorScheme = baseColorScheme.copyWith(
    surface: isDark ? const Color(0xFF202A26) : const Color(0xFFFFFEFA),
    surfaceContainerLowest: isDark
        ? const Color(0xFF141B18)
        : const Color(0xFFFFFFFF),
    surfaceContainerLow: appSurface,
    surfaceContainer: isDark
        ? const Color(0xFF25302B)
        : const Color(0xFFF5F3EE),
    surfaceContainerHigh: isDark
        ? const Color(0xFF2C3832)
        : const Color(0xFFEDEBE5),
    surfaceContainerHighest: isDark
        ? const Color(0xFF36433D)
        : const Color(0xFFE5E3DC),
    outlineVariant: isDark ? const Color(0xFF46534C) : const Color(0xFFDEDDD6),
  );
  const buttonStyle = ButtonStyle(
    mouseCursor: WidgetStateMouseCursor.clickable,
  );
  final textTheme = ThemeData(brightness: brightness, useMaterial3: true)
      .textTheme
      .apply(
        bodyColor: colorScheme.onSurface,
        displayColor: colorScheme.onSurface,
      );

  return ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,
    textTheme: textTheme.copyWith(
      headlineSmall: textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.15,
      ),
      titleLarge: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.2,
      ),
      titleMedium: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    textButtonTheme: TextButtonThemeData(style: buttonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
    elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
    iconButtonTheme: IconButtonThemeData(style: buttonStyle),
    checkboxTheme: const CheckboxThemeData(
      mouseCursor: WidgetStateMouseCursor.clickable,
    ),
    switchTheme: const SwitchThemeData(
      mouseCursor: WidgetStateMouseCursor.clickable,
    ),
    listTileTheme: const ListTileThemeData(
      mouseCursor: WidgetStateMouseCursor.clickable,
    ),
    scaffoldBackgroundColor: isDark
        ? const Color(0xFF141B18)
        : const Color(0xFFF4F2ED),
    appBarTheme: AppBarTheme(
      backgroundColor: appSurface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 76,
      titleTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: appSurface,
      indicatorColor: colorScheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      minWidth: 76,
      groupAlignment: -0.75,
      selectedIconTheme: IconThemeData(color: colorScheme.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(color: colorScheme.onSurfaceVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: appSurface,
      indicatorColor: colorScheme.primaryContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: appSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colorScheme.inverseSurface,
      contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      decoration: BoxDecoration(
        color: colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: colorScheme.onInverseSurface),
    ),
    dividerTheme: DividerThemeData(
      color: colorScheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark
          ? colorScheme.surfaceContainerLow
          : const Color(0xFFF8F7F2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ).copyWith(mouseCursor: buttonStyle.mouseCursor),
    ),
    cardTheme: CardThemeData(
      color: appSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
  );
}
