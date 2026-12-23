import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

enum PersistenceOperation {
  opening,
  reading,
  writing,
  backingUp,
  restoring,
  exporting,
  importing,
  recovering,
}

class PersistenceException implements Exception {
  const PersistenceException({required this.operation, required this.cause});

  final PersistenceOperation operation;
  final Object cause;

  String get userMessage => switch (operation) {
    PersistenceOperation.opening =>
      'The local database could not be opened. Existing data has not been '
          'replaced. If the problem continues, restore a known-good backup.',
    PersistenceOperation.reading =>
      'Your local data could not be read. The database has not been changed. '
          'Try again or restore a known-good backup.',
    PersistenceOperation.writing =>
      'Your changes could not be saved. No partial changes were applied. '
          'Try again; your existing data has not been replaced.',
    PersistenceOperation.backingUp => 'A local backup could not be created. Your database has not been changed.',
    PersistenceOperation.restoring =>
      'The selected backup could not be restored. Your existing database has '
          'been preserved.',
    PersistenceOperation.exporting => 'The data export could not be written. Your database has not been changed.',
    PersistenceOperation.importing =>
      'The selected JSON file could not be imported. Your existing data has '
          'not been changed.',
    PersistenceOperation.recovering =>
      'Recoverable data could not be exported. The damaged database has been '
          'preserved.',
  };

  @override
  String toString() => 'PersistenceException($operation): $cause';
}

class DatabaseRecoveryRequired extends PersistenceException {
  const DatabaseRecoveryRequired({
    required Object cause,
    required this.damagedDatabasePath,
    required this.preservedDatabasePath,
  }) : super(operation: PersistenceOperation.opening, cause: cause);

  final String damagedDatabasePath;
  final String preservedDatabasePath;

  @override
  String get userMessage =>
      'The local database appears to be damaged. The original and a preserved '
      'copy have not been replaced. Restore a known-good backup or export any '
      'data that can still be recovered.';
}

class LocalDatabase {
  LocalDatabase({Directory? supportDirectory, DatabaseFactory? databaseFactory})
    : _supportDirectory = supportDirectory,
      _databaseFactory = databaseFactory ?? _desktopDatabaseFactory;

  static final DatabaseFactory _desktopDatabaseFactory =
      _createDesktopDatabaseFactory();
  static const int _schemaVersion = 11;
  static const int _vaultStorageTransitionSchemaVersion = 11;
  static const String _jsonFormat = 'do_right_now_database';
  static const Map<String, Object?> _defaultSessionSettingsRow = {
    'id': 1,
    'work_duration_seconds': 25 * 60,
    'short_break_duration_seconds': 5 * 60,
    'long_break_duration_seconds': 15 * 60,
    'long_break_interval': 4,
  };
  static const Map<String, Object?> _defaultAppSettingsRow = {
    'id': 1,
    'theme_preference': 'system',
    'notifications_enabled': 0,
    // Keep retired mini-player fields for compatibility with existing data.
    'mini_player_left': null,
    'mini_player_top': null,
    'mini_player_width': 380.0,
    'mini_player_height': 220.0,
    'mini_player_opacity': 0.9,
    'global_shortcut': 'Ctrl+Shift+N',
    'vault_path': null,
    'vault_setup_completed': 0,
  };
  static const List<String> _defaultProjectSectionNames = [
    'To do',
    'In progress',
    'Done',
  ];
  static const List<String> _schemaOneTables = [
    'task_statuses',
    'projects',
    'tags',
    'tasks',
    'notes',
    'task_tags',
    'sessions',
  ];
  static const List<String> _schemaTwoTables = [
    ..._schemaOneTables,
    'session_settings',
  ];
  static const List<String> _schemaSevenTables = [
    ..._schemaTwoTables,
    'app_settings',
  ];
  static const List<String> _tableOrder = [
    'task_statuses',
    'projects',
    'project_sections',
    'tags',
    'tasks',
    'notes',
    'task_tags',
    'sessions',
    'session_settings',
    'app_settings',
  ];
  static const List<String> _legacyTaskTables = [
    'task_tags',
    'notes',
    'tasks',
    'project_sections',
    'projects',
    'tags',
    'task_statuses',
  ];
  static const List<String> _activeVaultTables = [
    'sessions',
    'session_settings',
    'app_settings',
  ];

  final Directory? _supportDirectory;
  final DatabaseFactory _databaseFactory;

  Future<Database> open() => _runPersistenceOperation(
    PersistenceOperation.opening,
    () async {
      final supportDirectory =
          _supportDirectory ?? await getApplicationSupportDirectory();
      await supportDirectory.create(recursive: true);

      final databasePath = p.join(supportDirectory.path, 'do_right_now.sqlite');
      if (await File(databasePath).exists()) {
        await _checkExistingDatabaseIntegrity(databasePath);
        await _upgradeExistingDatabase(databasePath);
      }

      return _databaseFactory.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: _schemaVersion,
          onConfigure: _enableForeignKeys,
          onCreate: (database, version) async {
            for (var oldVersion = 0; oldVersion < version; oldVersion++) {
              await _applyMigration(database, oldVersion);
            }
          },
        ),
      );
    },
  );

  Future<void> createBackup(Database database, String destinationPath) =>
      _runPersistenceOperation(PersistenceOperation.backingUp, () async {
        final backupPath = _normalizedPath(destinationPath);
        _ensureDifferentPath(database.path, backupPath);
        final backupFile = File(backupPath);
        await backupFile.parent.create(recursive: true);
        await backupFile.create(exclusive: true);
        var completed = false;
        try {
          final source = sqlite.sqlite3.open(database.path);
          try {
            final backup = sqlite.sqlite3.open(backupPath);
            try {
              await source.backup(backup).drain();
            } finally {
              backup.close();
            }
          } finally {
            source.close();
          }
          await _validateDatabaseFile(backupPath);
          completed = true;
        } finally {
          if (!completed && await backupFile.exists()) {
            await backupFile.delete().catchError((_) => backupFile);
          }
        }
      });

  Future<void> restoreBackup(String sourcePath, {Database? database}) =>
      _runPersistenceOperation(PersistenceOperation.restoring, () async {
        _ensureDifferentPath(
          database?.path ?? await _getDatabasePath(),
          sourcePath,
        );
        final backupTables = await _readValidatedBackup(sourcePath);
        if (database != null) {
          await database.transaction(
            (transaction) => _replaceTables(transaction, backupTables),
          );
          return;
        }

        final databasePath = await _getDatabasePath();
        await _restoreBackupAtStartup(databasePath, backupTables);
      });

  Future<void> exportJson(Database database, String destinationPath) =>
      _runPersistenceOperation(PersistenceOperation.exporting, () async {
        _ensureDifferentPath(database.path, destinationPath);
        final tables = await _readTables(database);
        await _writeJsonFile(destinationPath, {
          'format': _jsonFormat,
          'schemaVersion': _schemaVersion,
          'exportedAt': DateTime.now().toUtc().toIso8601String(),
          'tables': tables,
        });
      });

  Future<void> importJson(String sourcePath, {Database? database}) =>
      _runPersistenceOperation(PersistenceOperation.importing, () async {
        final tables = await _readJsonTables(sourcePath);
        if (database != null) {
          await database.transaction(
            (transaction) => _replaceTables(transaction, tables),
          );
          return;
        }

        final databasePath = await _getDatabasePath();
        await _restoreBackupAtStartup(databasePath, tables);
      });

  Future<void> exportRecoverableData(
    String damagedDatabasePath,
    String destinationPath, {
    String? preservedDatabasePath,
  }) => _runPersistenceOperation(PersistenceOperation.recovering, () async {
    final originalDatabasePath = _normalizedPath(damagedDatabasePath);
    final databasePath = _normalizedPath(
      preservedDatabasePath ?? originalDatabasePath,
    );
    _ensureDifferentPath(originalDatabasePath, destinationPath);
    if (preservedDatabasePath != null) {
      _ensureDifferentPath(preservedDatabasePath, destinationPath);
    }
    if (!await File(databasePath).exists()) {
      throw FileSystemException(
        'Damaged database file does not exist.',
        databasePath,
      );
    }
    final source = sqlite.sqlite3.open(databasePath);
    final recoveredTables = <String, List<Map<String, Object?>>>{};
    final warnings = <String>[];
    try {
      for (final table in _tableOrder) {
        try {
          final results = source.select('SELECT * FROM "$table"');
          recoveredTables[table] = results
              .map(
                (row) => <String, Object?>{
                  for (
                    var index = 0;
                    index < results.columnNames.length;
                    index++
                  )
                    results.columnNames[index]: row[index],
                },
              )
              .toList();
        } on Exception catch (error) {
          warnings.add('$table: $error');
        }
      }
    } finally {
      source.close();
    }

    await _writeJsonFile(destinationPath, {
      'format': _jsonFormat,
      'schemaVersion': _schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'recovery': {'source': databasePath, 'warnings': warnings},
      'tables': recoveredTables,
    });
  });

  Future<T> read<T>(
    Database database,
    Future<T> Function(DatabaseExecutor) query,
  ) => _runPersistenceOperation(
    PersistenceOperation.reading,
    () => query(database),
  );

  Future<T> write<T>(
    Database database,
    Future<T> Function(Transaction) change,
  ) => _runPersistenceOperation(
    PersistenceOperation.writing,
    () => database.transaction(change),
  );

  Future<void> completeInitialVaultSetup(
    Database database, {
    required String vaultPath,
  }) => _runPersistenceOperation(PersistenceOperation.writing, () async {
    final normalizedPath = vaultPath.trim();
    if (normalizedPath.isEmpty) {
      throw ArgumentError.value(vaultPath, 'vaultPath');
    }
    await database.transaction((transaction) async {
      final settings = await transaction.query(
        'app_settings',
        columns: ['vault_setup_completed'],
        where: 'id = 1',
        limit: 1,
      );
      if (settings.isEmpty) {
        throw const FormatException(
          'Application preferences are missing from the database.',
        );
      }
      if (settings.single['vault_setup_completed'] == 1) {
        throw StateError('Initial vault setup has already been completed.');
      }
      await transaction.delete('sessions');
      await _dropLegacyTaskTables(transaction);
      await transaction.update('app_settings', {
        'vault_path': normalizedPath,
        'vault_setup_completed': 1,
      }, where: 'id = 1');
    });
  });

  Future<T> _runPersistenceOperation<T>(
    PersistenceOperation operation,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on PersistenceException {
      rethrow;
    } on Exception catch (error, stackTrace) {
      Error.throwWithStackTrace(
        PersistenceException(operation: operation, cause: error),
        stackTrace,
      );
    }
  }

  Future<void> _checkExistingDatabaseIntegrity(String databasePath) async {
    sqlite.Database? database;
    Object? failure;
    try {
      database = sqlite.sqlite3.open(databasePath);
      final result = database.select('PRAGMA quick_check');
      final integrityErrors = result
          .map((row) => row[0].toString())
          .where((message) => message != 'ok')
          .toList();
      if (integrityErrors.isNotEmpty) {
        failure = FormatException(integrityErrors.join('; '));
      }
    } on Exception catch (error) {
      failure = error;
    } finally {
      database?.close();
    }

    if (failure != null) {
      final preservedPath = await _preserveDamagedDatabase(databasePath);
      throw DatabaseRecoveryRequired(
        cause: failure,
        damagedDatabasePath: databasePath,
        preservedDatabasePath: preservedPath,
      );
    }
  }

  Future<String> _preserveDamagedDatabase(String databasePath) async {
    final preservedPath = _uniquePath(
      '$databasePath.damaged-${DateTime.now().toUtc().microsecondsSinceEpoch}',
    );
    await File(databasePath).copy(preservedPath);
    for (final suffix in ['-wal', '-shm']) {
      final sidecar = File('$databasePath$suffix');
      if (await sidecar.exists()) {
        await sidecar.copy('$preservedPath$suffix');
      }
    }
    return preservedPath;
  }

  Future<int> _validateDatabaseFile(
    String path, {
    bool allowOlderSchema = false,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('Database file does not exist.', path);
    }
    final database = sqlite.sqlite3.open(path);
    try {
      final integrity = database.select('PRAGMA quick_check');
      if (integrity.isEmpty || integrity.any((row) => row[0] != 'ok')) {
        throw const FormatException('The database failed its integrity check.');
      }
      final version = database.userVersion;
      if (version < 1 ||
          version > _schemaVersion ||
          (!allowOlderSchema && version != _schemaVersion)) {
        throw FormatException(
          'Expected schema version $_schemaVersion, found $version.',
        );
      }
      return version;
    } finally {
      database.close();
    }
  }

  Future<Map<String, List<Map<String, Object?>>>> _readValidatedBackup(
    String sourcePath,
  ) async {
    final backupPath = _normalizedPath(sourcePath);
    if (!await File(backupPath).exists()) {
      throw FileSystemException('Backup file does not exist.', backupPath);
    }
    final schemaVersion = await _validateDatabaseFile(
      backupPath,
      allowOlderSchema: true,
    );
    final source = sqlite.sqlite3.open(backupPath);
    try {
      final tables = _readTablesFromSqlite(
        source,
        tableNames: switch (schemaVersion) {
          1 => _schemaOneTables,
          2 => _schemaTwoTables,
          <= 7 => _schemaSevenTables,
          _ => _tableOrder,
        },
      );
      return _addMissingSchemaTables(tables, schemaVersion);
    } finally {
      source.close();
    }
  }

  Future<Map<String, List<Map<String, Object?>>>> _readTables(
    DatabaseExecutor database,
  ) async {
    final tables = <String, List<Map<String, Object?>>>{};
    for (final table in _tableOrder) {
      if (!await _tableExists(database, table)) {
        continue;
      }
      final rows = await database.query(table);
      tables[table] = rows
          .map((row) => Map<String, Object?>.from(row))
          .toList();
    }
    return tables;
  }

  List<String> _tablesForCurrentSchema(Set<String> tableNames) {
    final fullSchema = _tableOrder.toSet();
    final activeSchema = _activeVaultTables.toSet();
    if (tableNames.length == fullSchema.length &&
        tableNames.containsAll(fullSchema)) {
      return _tableOrder;
    }
    if (tableNames.length == activeSchema.length &&
        tableNames.containsAll(activeSchema)) {
      return _activeVaultTables;
    }
    throw const FormatException('The data export does not contain all tables.');
  }

  Future<_VaultSettings?> _readVaultSettings(DatabaseExecutor database) async {
    if (!await _tableExists(database, 'app_settings')) {
      return null;
    }
    final rows = await database.query(
      'app_settings',
      columns: ['vault_path', 'vault_setup_completed'],
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _VaultSettings(
      path: rows.single['vault_path'] as String?,
      setupComplete: rows.single['vault_setup_completed'] == 1,
    );
  }

  Future<bool> _tableExists(DatabaseExecutor database, String table) async =>
      (await database.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
        [table],
      )).isNotEmpty;

  Future<void> _dropLegacyTaskTables(DatabaseExecutor database) async {
    for (final table in _legacyTaskTables) {
      await database.execute('DROP TABLE IF EXISTS "$table"');
    }
  }

  Map<String, List<Map<String, Object?>>> _readTablesFromSqlite(
    sqlite.Database database, {
    Iterable<String> tableNames = _tableOrder,
  }) {
    final existingTables = database
        .select("SELECT name FROM sqlite_master WHERE type = 'table'")
        .map((row) => row['name'] as String)
        .toSet();
    return {
      for (final table in tableNames)
        if (existingTables.contains(table))
          table: _readTableFromSqlite(database, table),
    };
  }

  List<Map<String, Object?>> _readTableFromSqlite(
    sqlite.Database database,
    String table,
  ) {
    final results = database.select('SELECT * FROM "$table"');
    return results
        .map(
          (row) => <String, Object?>{
            for (var index = 0; index < results.columnNames.length; index++)
              results.columnNames[index]: row[index],
          },
        )
        .toList();
  }

  Future<Map<String, List<Map<String, Object?>>>> _readJsonTables(
    String sourcePath,
  ) async {
    final source = File(_normalizedPath(sourcePath));
    final decoded = jsonDecode(await source.readAsString());
    if (decoded is! Map<String, dynamic> || decoded['format'] != _jsonFormat) {
      throw const FormatException('Unsupported data export format or version.');
    }
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        schemaVersion > _schemaVersion) {
      throw const FormatException('Unsupported data export format or version.');
    }
    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const FormatException(
        'The data export does not contain all tables.',
      );
    }
    final expectedTables = switch (schemaVersion) {
      1 => _schemaOneTables,
      2 => _schemaTwoTables,
      <= 7 => _schemaSevenTables,
      <= 10 => _tableOrder,
      _ => _tablesForCurrentSchema(rawTables.keys.toSet()),
    };

    if (rawTables.keys.toSet().difference(expectedTables.toSet()).isNotEmpty ||
        expectedTables.any((table) => !rawTables.containsKey(table))) {
      throw const FormatException(
        'The data export does not contain all tables.',
      );
    }

    final tables = {
      for (final table in expectedTables)
        table: _decodeTableRows(rawTables[table], table),
    };
    return _addMissingSchemaTables(tables, schemaVersion);
  }

  Map<String, List<Map<String, Object?>>> _addMissingSchemaTables(
    Map<String, List<Map<String, Object?>>> tables,
    int schemaVersion,
  ) {
    final restoredTables = Map<String, List<Map<String, Object?>>>.from(tables);
    if (schemaVersion < 2) {
      restoredTables['session_settings'] = [
        Map<String, Object?>.from(_defaultSessionSettingsRow),
      ];
    }
    if (schemaVersion < 3) {
      restoredTables['app_settings'] = [
        Map<String, Object?>.from(_defaultAppSettingsRow),
      ];
    }
    if (schemaVersion < 8) {
      var sectionId = 0;
      final sections = <Map<String, Object?>>[];
      final defaultSectionByProject = <int, int>{};
      for (final project in restoredTables['projects']!) {
        final projectId = project['id']! as int;
        for (
          var index = 0;
          index < _defaultProjectSectionNames.length;
          index++
        ) {
          sectionId++;
          sections.add({
            'id': sectionId,
            'project_id': projectId,
            'name': _defaultProjectSectionNames[index],
            'sort_order': index,
          });
          if (index == 0) {
            defaultSectionByProject[projectId] = sectionId;
          }
        }
      }
      restoredTables['project_sections'] = sections;
      for (final task in restoredTables['tasks']!) {
        task['project_section_id'] =
            defaultSectionByProject[task['project_id'] as int?];
      }
    }
    return restoredTables;
  }

  List<Map<String, Object?>> _decodeTableRows(Object? value, String table) {
    if (value is! List) {
      throw FormatException('The $table table must be a list of records.');
    }
    return value.map((row) {
      if (row is! Map<String, dynamic>) {
        throw FormatException('The $table table contains an invalid record.');
      }
      return Map<String, Object?>.from(row);
    }).toList();
  }

  Future<void> _replaceTables(
    DatabaseExecutor database,
    Map<String, List<Map<String, Object?>>> tables,
  ) async {
    final currentSettings = await _readVaultSettings(database);
    final wasVaultSetupComplete = currentSettings?.setupComplete ?? false;
    for (final table in _tableOrder.reversed) {
      if (await _tableExists(database, table)) {
        await database.delete(table);
      }
    }
    for (final table in _tableOrder) {
      if (!await _tableExists(database, table) ||
          (wasVaultSetupComplete && _legacyTaskTables.contains(table))) {
        continue;
      }
      for (final row in tables[table] ?? const []) {
        await database.insert(table, row);
      }
    }
    final restoredSettings = await _readVaultSettings(database);
    final shouldDropLegacyTables =
        wasVaultSetupComplete ||
        (restoredSettings?.setupComplete == true &&
            !_legacyTaskTables.any(tables.containsKey));
    if (wasVaultSetupComplete && currentSettings != null) {
      await database.update('app_settings', {
        'vault_path': currentSettings.path,
        'vault_setup_completed': 1,
      }, where: 'id = 1');
    }
    if (shouldDropLegacyTables) {
      await _dropLegacyTaskTables(database);
    }
  }

  Future<void> _restoreBackupAtStartup(
    String databasePath,
    Map<String, List<Map<String, Object?>>> tables,
  ) async {
    final stagingPath = _uniquePath(
      '$databasePath.restore-${DateTime.now().toUtc().microsecondsSinceEpoch}',
    );
    try {
      final stagingDatabase = await _databaseFactory.openDatabase(
        stagingPath,
        options: OpenDatabaseOptions(
          version: _schemaVersion,
          onConfigure: _enableForeignKeys,
          onCreate: (database, version) async {
            for (var oldVersion = 0; oldVersion < version; oldVersion++) {
              await _applyMigration(database, oldVersion);
            }
          },
        ),
      );
      try {
        await stagingDatabase.transaction(
          (transaction) => _replaceTables(transaction, tables),
        );
      } finally {
        await stagingDatabase.close();
      }
      await _validateDatabaseFile(stagingPath);
    } catch (_) {
      for (final suffix in ['', '-wal', '-shm']) {
        final stagingFile = File('$stagingPath$suffix');
        if (await stagingFile.exists()) {
          await stagingFile.delete();
        }
      }
      rethrow;
    }

    String? preservedPath;
    try {
      if (await File(databasePath).exists()) {
        preservedPath = _uniquePath(
          '$databasePath.pre-restore-${DateTime.now().toUtc().microsecondsSinceEpoch}',
        );
        await _moveDatabaseFiles(databasePath, preservedPath);
      }
      await File(stagingPath).rename(databasePath);
    } catch (_) {
      if (preservedPath != null && !await File(databasePath).exists()) {
        await _moveDatabaseFiles(preservedPath, databasePath);
      }
      rethrow;
    }
  }

  Future<void> _moveDatabaseFiles(
    String sourcePath,
    String destinationPath,
  ) async {
    await File(sourcePath).rename(destinationPath);
    for (final suffix in ['-wal', '-shm']) {
      final sourceSidecar = File('$sourcePath$suffix');
      if (await sourceSidecar.exists()) {
        await sourceSidecar.rename('$destinationPath$suffix');
      }
    }
  }

  Future<void> _writeJsonFile(
    String destinationPath,
    Map<String, Object?> document,
  ) async {
    final path = _normalizedPath(destinationPath);
    final destination = File(path);
    await destination.parent.create(recursive: true);
    final temporaryPath = _uniquePath(
      '$path.tmp-${DateTime.now().toUtc().microsecondsSinceEpoch}',
    );
    final temporaryFile = File(temporaryPath);
    try {
      await temporaryFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(document),
        flush: true,
      );
      await temporaryFile.rename(path);
    } catch (_) {
      if (await temporaryFile.exists()) {
        await temporaryFile.delete();
      }
      rethrow;
    }
  }

  Future<String> _getDatabasePath() async {
    final supportDirectory =
        _supportDirectory ?? await getApplicationSupportDirectory();
    await supportDirectory.create(recursive: true);
    return p.join(supportDirectory.path, 'do_right_now.sqlite');
  }

  String _normalizedPath(String path) => p.normalize(p.absolute(path));

  String _uniquePath(String path) {
    var candidate = path;
    var suffix = 0;
    while (File(candidate).existsSync()) {
      suffix++;
      candidate = '$path-$suffix';
    }
    return candidate;
  }

  void _ensureDifferentPath(String firstPath, String secondPath) {
    if (_normalizedPath(firstPath) == _normalizedPath(secondPath)) {
      throw const FormatException('Choose a different file from the database.');
    }
  }

  Future<void> _upgradeExistingDatabase(String databasePath) async {
    final existingDatabase = sqlite.sqlite3.open(databasePath);
    late final int currentVersion;
    try {
      currentVersion = existingDatabase.userVersion;
    } finally {
      existingDatabase.close();
    }

    if (currentVersion > _schemaVersion) {
      throw StateError(
        'Database schema version $currentVersion is newer than the '
        'supported version $_schemaVersion.',
      );
    }

    final isPreVaultDatabase =
        currentVersion < _vaultStorageTransitionSchemaVersion;

    for (
      var oldVersion = currentVersion;
      oldVersion < _schemaVersion;
      oldVersion++
    ) {
      if (!isPreVaultDatabase) {
        await _createMigrationBackup(databasePath, oldVersion);
      }

      final database = await _databaseFactory.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(onConfigure: _enableForeignKeys),
      );
      try {
        await database.transaction((transaction) async {
          await _applyMigration(transaction, oldVersion);
          await transaction.execute('PRAGMA user_version = ${oldVersion + 1}');
        });
      } finally {
        await database.close();
      }
    }
  }

  Future<void> _createMigrationBackup(
    String databasePath,
    int oldVersion,
  ) async {
    final newVersion = oldVersion + 1;
    var timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    var backupPath =
        '$databasePath.backup-v$oldVersion-to-v$newVersion-$timestamp.sqlite';
    while (await File(backupPath).exists()) {
      timestamp++;
      backupPath =
          '$databasePath.backup-v$oldVersion-to-v$newVersion-$timestamp.sqlite';
    }

    final source = sqlite.sqlite3.open(databasePath);
    final backup = sqlite.sqlite3.open(backupPath);
    try {
      await source.backup(backup).drain();
    } finally {
      backup.close();
      source.close();
    }
  }

  Future<void> _enableForeignKeys(Database database) async {
    await database.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _applyMigration(
    DatabaseExecutor database,
    int oldVersion,
  ) async {
    switch (oldVersion) {
      case 0:
        await _createSchemaV1(database);
      case 1:
        await _createSchemaV2(database);
      case 2:
        await _createSchemaV3(database);
      case 3:
        await _createSchemaV4(database);
      case 4:
        await _createSchemaV5(database);
      case 5:
        await _createSchemaV6(database);
      case 6:
        await _createSchemaV7(database);
      case 7:
        await _createSchemaV8(database);
      case 8:
        await _createSchemaV9(database);
      case 9:
        await _createSchemaV10(database);
      case 10:
        await _createSchemaV11(database);
      default:
        throw StateError('No migration is defined from schema $oldVersion.');
    }
  }

  Future<void> _createSchemaV1(DatabaseExecutor database) async {
    final statements = [
      '''
      CREATE TABLE task_statuses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0),
        sort_order INTEGER NOT NULL
      )
      ''',
      '''
      CREATE TABLE projects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0),
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL CHECK (length(trim(title)) > 0),
        status_id INTEGER NOT NULL REFERENCES task_statuses(id) ON DELETE RESTRICT,
        priority TEXT NOT NULL DEFAULT 'medium'
          CHECK (priority IN ('high', 'medium', 'low')),
        due_date TEXT,
        reminder_at TEXT,
        project_id INTEGER REFERENCES projects(id) ON DELETE RESTRICT,
        archived_at TEXT,
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE notes (
        task_id INTEGER PRIMARY KEY REFERENCES tasks(id) ON DELETE CASCADE,
        markdown TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
      ''',
      '''
      CREATE TABLE task_tags (
        task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (task_id, tag_id)
      )
      ''',
      '''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL,
        task_title TEXT NOT NULL,
        mode TEXT NOT NULL CHECK (
          mode IN ('pomodoro_work', 'short_break', 'long_break', 'stopwatch', 'countdown')
        ),
        target_seconds INTEGER,
        status TEXT NOT NULL CHECK (status IN ('running', 'paused', 'completed')),
        started_at TEXT NOT NULL,
        active_since TEXT,
        ended_at TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0 CHECK (elapsed_seconds >= 0),
        CHECK (
          (mode = 'stopwatch' AND target_seconds IS NULL) OR
          (mode <> 'stopwatch' AND target_seconds IS NOT NULL AND target_seconds > 0)
        ),
        CHECK (
          (status = 'running' AND active_since IS NOT NULL AND ended_at IS NULL) OR
          (status = 'paused' AND active_since IS NULL AND ended_at IS NULL) OR
          (status = 'completed' AND active_since IS NULL AND ended_at IS NOT NULL)
        )
      )
      ''',
    ];

    for (final statement in statements) {
      await database.execute(statement);
    }

    await database.insert('task_statuses', {'name': 'To do', 'sort_order': 0});
    await database.insert('task_statuses', {
      'name': 'In progress',
      'sort_order': 1,
    });
    await database.insert('task_statuses', {'name': 'Done', 'sort_order': 2});
  }

  Future<void> _createSchemaV2(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE session_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        work_duration_seconds INTEGER NOT NULL CHECK (work_duration_seconds > 0),
        short_break_duration_seconds INTEGER NOT NULL CHECK (short_break_duration_seconds > 0),
        long_break_duration_seconds INTEGER NOT NULL CHECK (long_break_duration_seconds > 0),
        long_break_interval INTEGER NOT NULL CHECK (long_break_interval > 0)
      )
    ''');
    await database.insert('session_settings', {..._defaultSessionSettingsRow});
  }

  Future<void> _createSchemaV3(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        theme_preference TEXT NOT NULL
          CHECK (theme_preference IN ('system', 'light', 'dark'))
      )
    ''');
    await database.insert('app_settings', {
      'id': 1,
      'theme_preference': 'system',
    });
  }

  Future<void> _createSchemaV4(DatabaseExecutor database) async {
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN notifications_enabled INTEGER NOT NULL DEFAULT 0
        CHECK (notifications_enabled IN (0, 1))
    ''');
  }

  Future<void> _createSchemaV5(DatabaseExecutor database) async {
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN mini_player_left REAL
    ''');
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN mini_player_top REAL
    ''');
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN mini_player_width REAL NOT NULL DEFAULT 380
        CHECK (mini_player_width >= 300)
    ''');
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN mini_player_height REAL NOT NULL DEFAULT 220
        CHECK (mini_player_height >= 180)
    ''');
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN mini_player_opacity REAL NOT NULL DEFAULT 0.9
        CHECK (mini_player_opacity >= 0.5 AND mini_player_opacity <= 1)
    ''');
  }

  Future<void> _createSchemaV6(DatabaseExecutor database) async {
    await database.execute('''
      ALTER TABLE app_settings
      ADD COLUMN global_shortcut TEXT DEFAULT 'Ctrl+Shift+N'
        CHECK (global_shortcut IS NULL OR length(trim(global_shortcut)) > 0)
    ''');
  }

  Future<void> _createSchemaV7(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE tasks_v7 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL CHECK (length(trim(title)) > 0),
        status_id INTEGER NOT NULL REFERENCES task_statuses(id) ON DELETE RESTRICT,
        priority TEXT NOT NULL DEFAULT 'medium'
          CHECK (priority IN ('high', 'medium', 'low', 'none')),
        due_date TEXT,
        reminder_at TEXT,
        project_id INTEGER REFERENCES projects(id) ON DELETE RESTRICT,
        archived_at TEXT,
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
    ''');
    await database.execute('''
      INSERT INTO tasks_v7 (
        id, title, status_id, priority, due_date, reminder_at, project_id,
        archived_at, created_at, updated_at
      )
      SELECT id, title, status_id, priority, due_date, reminder_at, project_id,
        archived_at, created_at, updated_at
      FROM tasks
    ''');
    await database.execute(
      'CREATE TABLE notes_v7_backup AS SELECT * FROM notes',
    );
    await database.execute(
      'CREATE TABLE task_tags_v7_backup AS SELECT * FROM task_tags',
    );
    await database.execute('DROP TABLE notes');
    await database.execute('DROP TABLE task_tags');
    await database.execute('DROP TABLE tasks');
    await database.execute('ALTER TABLE tasks_v7 RENAME TO tasks');
    await database.execute('''
      CREATE TABLE notes (
        task_id INTEGER PRIMARY KEY REFERENCES tasks(id) ON DELETE CASCADE,
        markdown TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
        updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
      )
    ''');
    await database.execute('''
      INSERT INTO notes (task_id, markdown, created_at, updated_at)
      SELECT task_id, markdown, created_at, updated_at FROM notes_v7_backup
    ''');
    await database.execute('''
      CREATE TABLE task_tags (
        task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (task_id, tag_id)
      )
    ''');
    await database.execute('''
      INSERT INTO task_tags (task_id, tag_id)
      SELECT task_id, tag_id FROM task_tags_v7_backup
    ''');
    await database.execute('DROP TABLE notes_v7_backup');
    await database.execute('DROP TABLE task_tags_v7_backup');
    await database.execute('''
      CREATE TABLE sessions_v7 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title TEXT NOT NULL,
        mode TEXT NOT NULL CHECK (
          mode IN ('pomodoro_work', 'short_break', 'long_break', 'stopwatch', 'countdown')
        ),
        target_seconds INTEGER,
        status TEXT NOT NULL CHECK (status IN ('running', 'paused', 'completed')),
        started_at TEXT NOT NULL,
        active_since TEXT,
        ended_at TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0 CHECK (elapsed_seconds >= 0),
        CHECK (
          (mode = 'stopwatch' AND target_seconds IS NULL) OR
          (mode <> 'stopwatch' AND target_seconds IS NOT NULL AND target_seconds > 0)
        ),
        CHECK (
          (status = 'running' AND active_since IS NOT NULL AND ended_at IS NULL) OR
          (status = 'paused' AND active_since IS NULL AND ended_at IS NULL) OR
          (status = 'completed' AND active_since IS NULL AND ended_at IS NOT NULL)
        )
      )
    ''');
    await database.execute('''
      INSERT INTO sessions_v7 (
        id, task_id, task_title, mode, target_seconds, status, started_at,
        active_since, ended_at, elapsed_seconds
      )
      SELECT id, task_id, task_title, mode, target_seconds, status, started_at,
        active_since, ended_at, elapsed_seconds
      FROM sessions
    ''');
    await database.execute('DROP TABLE sessions');
    await database.execute('ALTER TABLE sessions_v7 RENAME TO sessions');
  }

  Future<void> _createSchemaV8(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS project_sections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        sort_order INTEGER NOT NULL,
        UNIQUE (project_id, name COLLATE NOCASE)
      )
    ''');
    final taskColumns = await database.rawQuery('PRAGMA table_info(tasks)');
    if (!taskColumns.any((column) => column['name'] == 'project_section_id')) {
      await database.execute('''
        ALTER TABLE tasks
        ADD COLUMN project_section_id INTEGER
          REFERENCES project_sections(id) ON DELETE SET NULL
      ''');
    }

    final projects = await database.query('projects', columns: ['id']);
    for (final project in projects) {
      final projectId = project['id']! as int;
      final existingSections = await database.query(
        'project_sections',
        columns: ['id'],
        where: 'project_id = ?',
        whereArgs: [projectId],
        limit: 1,
      );
      if (existingSections.isEmpty) {
        for (
          var index = 0;
          index < _defaultProjectSectionNames.length;
          index++
        ) {
          await database.insert('project_sections', {
            'project_id': projectId,
            'name': _defaultProjectSectionNames[index],
            'sort_order': index,
          });
        }
      }
      final defaultSections = await database.query(
        'project_sections',
        columns: ['id'],
        where: 'project_id = ? AND name = ? COLLATE NOCASE',
        whereArgs: [projectId, _defaultProjectSectionNames.first],
        limit: 1,
      );
      final firstSections = defaultSections.isEmpty
          ? await database.query(
              'project_sections',
              columns: ['id'],
              where: 'project_id = ?',
              whereArgs: [projectId],
              orderBy: 'sort_order, id',
              limit: 1,
            )
          : defaultSections;
      if (firstSections.isNotEmpty) {
        await database.update(
          'tasks',
          {'project_section_id': firstSections.single['id']},
          where: 'project_id = ? AND project_section_id IS NULL',
          whereArgs: [projectId],
        );
      }
    }
  }

  Future<void> _createSchemaV9(DatabaseExecutor database) async {
    await database.execute('''
      ALTER TABLE projects
      ADD COLUMN view_mode TEXT NOT NULL DEFAULT 'list'
        CHECK (view_mode IN ('list', 'kanban'))
    ''');
  }

  Future<void> _createSchemaV10(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE sessions_v10 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT,
        task_title TEXT NOT NULL,
        mode TEXT NOT NULL CHECK (
          mode IN ('pomodoro_work', 'short_break', 'long_break', 'stopwatch', 'countdown')
        ),
        target_seconds INTEGER,
        status TEXT NOT NULL CHECK (status IN ('running', 'paused', 'completed')),
        started_at TEXT NOT NULL,
        active_since TEXT,
        ended_at TEXT,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0 CHECK (elapsed_seconds >= 0),
        CHECK (
          (mode = 'stopwatch' AND target_seconds IS NULL) OR
          (mode <> 'stopwatch' AND target_seconds IS NOT NULL AND target_seconds > 0)
        ),
        CHECK (
          (status = 'running' AND active_since IS NOT NULL AND ended_at IS NULL) OR
          (status = 'paused' AND active_since IS NULL AND ended_at IS NULL) OR
          (status = 'completed' AND active_since IS NULL AND ended_at IS NOT NULL)
        )
      )
    ''');
    await database.execute('''
      INSERT INTO sessions_v10 (
        id, task_id, task_title, mode, target_seconds, status, started_at,
        active_since, ended_at, elapsed_seconds
      )
      SELECT id, CAST(task_id AS TEXT), task_title, mode, target_seconds,
        status, started_at, active_since, ended_at, elapsed_seconds
      FROM sessions
    ''');
    await database.execute('DROP TABLE sessions');
    await database.execute('ALTER TABLE sessions_v10 RENAME TO sessions');
  }

  Future<void> _createSchemaV11(DatabaseExecutor database) async {
    final columns = (await database.rawQuery('PRAGMA table_info(app_settings)'))
        .map((column) => column['name'])
        .toSet();
    if (!columns.contains('vault_path')) {
      await database.execute('''
        ALTER TABLE app_settings
        ADD COLUMN vault_path TEXT
      ''');
    }
    if (!columns.contains('vault_setup_completed')) {
      await database.execute('''
        ALTER TABLE app_settings
        ADD COLUMN vault_setup_completed INTEGER NOT NULL DEFAULT 0
          CHECK (vault_setup_completed IN (0, 1))
      ''');
    }
  }

  static DatabaseFactory _createDesktopDatabaseFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }
}

class _VaultSettings {
  const _VaultSettings({required this.path, required this.setupComplete});

  final String? path;
  final bool setupComplete;
}
