import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/window_manager.dart';

import '../features/desktop_integrations/desktop_integration_coordinator.dart';
import '../features/desktop_integrations/desktop_integration_ports.dart';
import '../features/desktop_integrations/desktop_multi_window_mini_player_port.dart';
import '../features/desktop_integrations/file_selector_vault_directory_picker.dart';
import '../features/desktop_integrations/flutter_local_notifications_adapter.dart';
import '../features/desktop_integrations/native_global_shortcut_port.dart';
import '../features/desktop_integrations/native_system_tray_port.dart';
import '../features/persistence/local_database.dart';
import '../features/persistence/sqlite_global_shortcut_preference_store.dart';
import '../features/persistence/sqlite_mini_player_preference_store.dart';
import '../features/persistence/sqlite_notification_preference_store.dart';
import '../features/persistence/sqlite_theme_preference_store.dart';
import '../features/persistence/sqlite_vault_location_preference_store.dart';
import '../features/preferences/theme_preference.dart';
import '../features/preferences/vault_location_preference.dart';
import '../features/sessions/session_coordinator.dart';
import '../features/sessions/session_repository.dart';
import '../features/sessions/session_settings_repository.dart';
import '../features/tasks/markdown_task_store.dart';
import '../features/tasks/task_repository.dart';
import 'main_shell.dart';
import 'quick_task_capture_dialog.dart';
import 'vault_setup_screen.dart';

typedef VaultTaskStoreFactory = TaskStore Function(Directory vaultDirectory);
typedef SessionCoordinatorFactory = SessionCoordinator Function();

class DoRightNowApp extends StatefulWidget {
  const DoRightNowApp({
    super.key,
    this.localDatabase,
    this.notificationPort,
    this.miniPlayerPort,
    this.systemTrayPort,
    this.globalShortcutPort,
    this.vaultDirectoryPicker,
    this.vaultTaskStoreFactory,
    this.sessionCoordinatorFactory,
  });

  final LocalDatabase? localDatabase;
  final NotificationPort? notificationPort;
  final MiniPlayerPort? miniPlayerPort;
  final SystemTrayPort? systemTrayPort;
  final GlobalShortcutPort? globalShortcutPort;
  final VaultDirectoryPicker? vaultDirectoryPicker;
  final VaultTaskStoreFactory? vaultTaskStoreFactory;
  final SessionCoordinatorFactory? sessionCoordinatorFactory;

  @override
  State<DoRightNowApp> createState() => _DoRightNowAppState();
}

class _DoRightNowAppState extends State<DoRightNowApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final LocalDatabase _localDatabase;
  Database? _database;
  TaskStore? _taskRepository;
  SessionCoordinator? _sessionCoordinator;
  DesktopIntegrationCoordinator? _desktopIntegrationCoordinator;
  Window? _mainWindow;
  ListenerId? _mainWindowListener;
  ThemePreferenceStore? _themePreferenceStore;
  VaultLocationPreferenceStore? _vaultLocationPreferenceStore;
  AppThemePreference _themePreference = AppThemePreference.system;
  DatabaseRecoveryRequired? _recoveryRequired;
  String? _startupErrorMessage;
  bool _isInitializingPersistence = true;
  bool _isQuitting = false;
  bool _isVaultSetupRequired = false;
  bool _isInitialVaultSetup = true;
  bool _isSelectingVault = false;
  String? _vaultPath;
  String? _vaultSetupErrorMessage;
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
      final vaultLocationPreferenceStore = SqliteVaultLocationPreferenceStore(
        localDatabase: _localDatabase,
        database: database,
      );
      final savedVaultPath = await vaultLocationPreferenceStore.loadVaultPath();
      final initialVaultSetupComplete = await vaultLocationPreferenceStore
          .hasCompletedInitialSetup();
      TaskStore? taskRepository;
      String? vaultSetupErrorMessage;
      var isVaultSetupRequired = true;
      if (savedVaultPath != null) {
        try {
          taskRepository = _createVaultTaskStore(Directory(savedVaultPath));
          await taskRepository.getTasks();
          isVaultSetupRequired = false;
        } on Object catch (error) {
          taskRepository = null;
          vaultSetupErrorMessage =
              'The saved vault could not be opened: $error';
        }
      } else if (initialVaultSetupComplete) {
        vaultSetupErrorMessage = 'Choose a vault folder to continue.';
      }
      final sessionRepository = SessionRepository(
        localDatabase: _localDatabase,
        database: database,
      );
      final settingsRepository = SessionSettingsRepository(
        localDatabase: _localDatabase,
        database: database,
      );
      final sessionCoordinator =
          widget.sessionCoordinatorFactory?.call() ??
          SessionCoordinator(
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
      _taskRepository = taskRepository;
      _vaultLocationPreferenceStore = vaultLocationPreferenceStore;
      setState(() {
        _database = database;
        _themePreferenceStore = themePreferenceStore;
        _themePreference = themePreference;
        _vaultPath = savedVaultPath;
        _isInitialVaultSetup = !initialVaultSetupComplete;
        _isVaultSetupRequired = isVaultSetupRequired;
        _vaultSetupErrorMessage = vaultSetupErrorMessage;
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

  Future<void> _chooseVault(BuildContext context) async {
    final preferenceStore = _vaultLocationPreferenceStore;
    if (preferenceStore == null) {
      return;
    }
    setState(() {
      _isSelectingVault = true;
      _vaultSetupErrorMessage = null;
    });
    try {
      var initialDirectory = _vaultPath;
      if (initialDirectory != null &&
          !await Directory(initialDirectory).exists()) {
        initialDirectory = null;
      }
      final selectedPath =
          await (widget.vaultDirectoryPicker ??
                  FileSelectorVaultDirectoryPicker())
              .pickDirectory(initialDirectory: initialDirectory);
      if (selectedPath == null || !mounted) {
        return;
      }
      final directory = Directory(selectedPath);
      if (!await directory.exists()) {
        throw FileSystemException(
          'The selected vault folder is not available.',
          selectedPath,
        );
      }
      final taskStore = _createVaultTaskStore(directory);
      if (taskStore is MarkdownTaskStore) {
        await taskStore.validateVault();
      } else {
        await taskStore.getTasks();
      }
      if (!mounted || !context.mounted) {
        return;
      }
      if (_isInitialVaultSetup) {
        final confirmed = await _confirmInitialVaultSetup(
          context,
          selectedPath,
        );
        if (!confirmed || !mounted || !context.mounted) {
          return;
        }
        await preferenceStore.completeInitialSetup(selectedPath);
      } else {
        await preferenceStore.saveVaultPath(selectedPath);
      }
      if (!mounted) {
        return;
      }
      _taskRepository = taskStore;
      setState(() {
        _vaultPath = selectedPath;
        _isVaultSetupRequired = false;
        _isInitialVaultSetup = false;
        _vaultSetupErrorMessage = null;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _vaultSetupErrorMessage = 'The vault could not be opened: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSelectingVault = false);
      }
    }
  }

  TaskStore _createVaultTaskStore(Directory directory) =>
      widget.vaultTaskStoreFactory?.call(directory) ??
      MarkdownTaskStore(vaultDirectory: directory);

  Future<bool> _confirmInitialVaultSetup(
    BuildContext context,
    String vaultPath,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            key: const Key('vault-cleanup-confirmation'),
            icon: const Icon(Icons.warning_amber_rounded),
            title: const Text('Start with a clean task database?'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Text(
                'DoRightNow will use this vault: $vaultPath\n\n'
                'Continuing permanently deletes existing SQLite tasks and '
                'past focus sessions without creating a backup. App '
                'preferences and timer settings will be kept.',
              ),
            ),
            actions: [
              TextButton(
                key: const Key('vault-cancel-cleanup-button'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('vault-confirm-cleanup-button'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Delete old data and continue'),
              ),
            ],
          ),
        ) ??
        false;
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
    } on Object catch (error) {
      if (mounted && dialogContext.mounted) {
        ScaffoldMessenger.maybeOf(dialogContext)?.showSnackBar(
          SnackBar(
            content: Text('Task could not be saved to the vault: $error'),
          ),
        );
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
          : _database != null && _isVaultSetupRequired
          ? Builder(
              builder: (context) => VaultSetupScreen(
                isInitialSetup: _isInitialVaultSetup,
                isBusy: _isSelectingVault,
                currentVaultPath: _vaultPath,
                errorMessage: _vaultSetupErrorMessage,
                onChooseVault: () => unawaited(_chooseVault(context)),
              ),
            )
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
  final isDark = brightness == Brightness.dark;
  final baseColorScheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF4F63D2),
    brightness: brightness,
  );
  final appSurface = isDark ? const Color(0xFF161920) : Colors.white;
  final colorScheme = baseColorScheme.copyWith(
    primary: isDark ? const Color(0xFF7B8FF5) : const Color(0xFF4F63D2),
    onPrimary: isDark ? const Color(0xFF111318) : Colors.white,
    primaryContainer: isDark
        ? const Color(0xFF232834)
        : const Color(0xFFEEF0FB),
    onPrimaryContainer: isDark
        ? const Color(0xFF9BA9FA)
        : const Color(0xFF3E50B8),
    secondary: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
    onSecondary: isDark ? const Color(0xFF0A1A18) : Colors.white,
    secondaryContainer: isDark
        ? const Color(0xFF18312F)
        : const Color(0xFFEAF5F3),
    onSecondaryContainer: isDark
        ? const Color(0xFF2DD4BF)
        : const Color(0xFF0F766E),
    tertiary: isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
    onTertiary: isDark ? const Color(0xFF241403) : Colors.white,
    tertiaryContainer: isDark
        ? const Color(0xFF332717)
        : const Color(0xFFFCF0E2),
    onTertiaryContainer: isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFF9A4F00),
    surface: isDark ? const Color(0xFF1B1F27) : Colors.white,
    onSurface: isDark ? const Color(0xFFF1F3F7) : const Color(0xFF141821),
    onSurfaceVariant: isDark
        ? const Color(0xFF949EB0)
        : const Color(0xFF5A6478),
    outline: isDark ? const Color(0xFF394151) : const Color(0xFFCDD3DE),
    outlineVariant: isDark ? const Color(0xFF2A303C) : const Color(0xFFE4E7EC),
    surfaceContainerLowest: isDark
        ? const Color(0xFF14171D)
        : const Color(0xFFF7F8FA),
    surfaceContainerLow: isDark
        ? const Color(0xFF1B1F27)
        : const Color(0xFFFFFFFF),
    surfaceContainer: isDark
        ? const Color(0xFF232834)
        : const Color(0xFFEEF1F6),
    surfaceContainerHigh: isDark
        ? const Color(0xFF212630)
        : const Color(0xFFF5F7FB),
    surfaceContainerHighest: isDark
        ? const Color(0xFF232834)
        : const Color(0xFFEEF1F6),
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
      shape: CircleBorder(),
    ),
    switchTheme: const SwitchThemeData(
      mouseCursor: WidgetStateMouseCursor.clickable,
    ),
    listTileTheme: const ListTileThemeData(
      mouseCursor: WidgetStateMouseCursor.clickable,
    ),
    scaffoldBackgroundColor: isDark
        ? const Color(0xFF111318)
        : const Color(0xFFF7F8FA),
    appBarTheme: AppBarTheme(
      backgroundColor: appSurface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 60,
      shape: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
      titleTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: isDark
          ? const Color(0xFF161920)
          : const Color(0xFFF2F4F8),
      indicatorColor: colorScheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      minWidth: 82,
      groupAlignment: -0.75,
      selectedIconTheme: IconThemeData(color: colorScheme.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: colorScheme.onSurfaceVariant,
        fontSize: 10.5,
      ),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
      fillColor: colorScheme.surfaceContainerLowest,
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
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
  );
}
