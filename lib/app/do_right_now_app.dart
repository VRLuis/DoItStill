import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../features/persistence/local_database.dart';
import '../features/persistence/sqlite_theme_preference_store.dart';
import '../features/sessions/session_coordinator.dart';
import '../features/sessions/session_repository.dart';
import '../features/sessions/session_settings_repository.dart';
import '../features/tasks/task_repository.dart';
import 'main_shell.dart';
import 'theme_preference.dart';

class DoRightNowApp extends StatefulWidget {
  const DoRightNowApp({super.key, this.localDatabase});

  final LocalDatabase? localDatabase;

  @override
  State<DoRightNowApp> createState() => _DoRightNowAppState();
}

class _DoRightNowAppState extends State<DoRightNowApp> {
  late final LocalDatabase _localDatabase;
  Database? _database;
  TaskRepository? _taskRepository;
  SessionCoordinator? _sessionCoordinator;
  ThemePreferenceStore? _themePreferenceStore;
  AppThemePreference _themePreference = AppThemePreference.system;
  DatabaseRecoveryRequired? _recoveryRequired;
  String? _startupErrorMessage;
  bool _isInitializingPersistence = true;

  @override
  void initState() {
    super.initState();
    _localDatabase = widget.localDatabase ?? LocalDatabase();
    unawaited(_initializePersistence());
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
      _sessionCoordinator = SessionCoordinator(
        sessionStore: sessionRepository,
        settingsStore: settingsRepository,
      );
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

  @override
  void dispose() {
    final database = _database;
    if (database != null) {
      unawaited(database.close());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
              localDatabase: _localDatabase,
              database: _database,
              recoveryRequired: _recoveryRequired,
              onRecoveryComplete: _completeRecovery,
              themePreference: _themePreference,
              onThemePreferenceChanged: _saveThemePreference,
              onPreferencesRestored: _reloadThemePreference,
            ),
    );
  }
}

ThemeData _buildTheme(Brightness brightness) {
  const seedColor = Color(0xFF397564);
  final isDark = brightness == Brightness.dark;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
  );
  final appSurface = isDark ? const Color(0xFF1B2421) : const Color(0xFFFBFAF7);

  return ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,
    scaffoldBackgroundColor: isDark
        ? const Color(0xFF141B19)
        : const Color(0xFFF3F2ED),
    appBarTheme: AppBarTheme(
      backgroundColor: appSurface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 72,
      titleTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: appSurface,
      indicatorColor: colorScheme.primaryContainer,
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
      ),
    ),
    cardTheme: CardThemeData(
      color: appSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}
