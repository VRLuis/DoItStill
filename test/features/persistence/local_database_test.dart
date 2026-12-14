import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('stores SQLite data in application support and reopens it', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_database_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    final supportDirectory = Directory(
      p.join(temporaryDirectory.path, 'application_support'),
    );
    expect(await supportDirectory.exists(), isFalse);

    final localDatabase = LocalDatabase(supportDirectory: supportDirectory);
    final database = await localDatabase.open();
    try {
      expect(
        database.path,
        p.join(supportDirectory.path, 'do_right_now.sqlite'),
      );
      await database.execute('CREATE TABLE test_data (value TEXT NOT NULL)');
      await database.insert('test_data', {'value': 'persisted'});
    } finally {
      await database.close();
    }

    final reopenedDatabase = await localDatabase.open();
    try {
      expect(await reopenedDatabase.query('test_data'), [
        {'value': 'persisted'},
      ]);
    } finally {
      await reopenedDatabase.close();
    }
  });
}