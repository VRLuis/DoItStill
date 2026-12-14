import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class LocalDatabase {
  LocalDatabase({
    Directory? supportDirectory,
    DatabaseFactory? databaseFactory,
  }) : _supportDirectory = supportDirectory,
       _databaseFactory = databaseFactory ?? _desktopDatabaseFactory;

  static final DatabaseFactory _desktopDatabaseFactory =
      _createDesktopDatabaseFactory();

  final Directory? _supportDirectory;
  final DatabaseFactory _databaseFactory;

  Future<Database> open() async {
    final supportDirectory =
        _supportDirectory ?? await getApplicationSupportDirectory();
    await supportDirectory.create(recursive: true);

    final databasePath = p.join(supportDirectory.path, 'do_right_now.sqlite');
    return _databaseFactory.openDatabase(databasePath);
  }

  static DatabaseFactory _createDesktopDatabaseFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }
}