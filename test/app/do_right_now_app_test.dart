import 'dart:io';

import 'package:do_right_now/app/do_right_now_app.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('shows a safe banner when the database cannot open', (
    tester,
  ) async {
    await tester.pumpWidget(
      DoRightNowApp(localDatabase: _FailingLocalDatabase()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today view'), findsOneWidget);
    expect(find.text(_openError.userMessage), findsOneWidget);
    expect(find.textContaining('private database details'), findsNothing);
  });

  testWidgets(
    'blocks the workspace and offers recovery for a corrupt database',
    (tester) async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'do_right_now_corrupt_app_test_',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));
      final databasePath = p.join(
        temporaryDirectory.path,
        'do_right_now.sqlite',
      );
      await File(databasePath).writeAsString('not a SQLite database');

      await tester.pumpWidget(
        DoRightNowApp(
          localDatabase: LocalDatabase(supportDirectory: temporaryDirectory),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Local data recovery required'), findsOneWidget);
      expect(find.text('Today view'), findsNothing);
      expect(find.text('Open recovery options'), findsOneWidget);

      await tester.tap(find.text('Open recovery options'));
      await tester.pumpAndSettle();
      expect(find.text('Restore a known-good backup'), findsOneWidget);
      expect(find.text('Restore from a JSON export'), findsOneWidget);
      expect(find.text('Export recoverable data'), findsOneWidget);
    },
  );
}

const _openError = PersistenceException(
  operation: PersistenceOperation.opening,
  cause: 'private database details',
);

class _FailingLocalDatabase extends LocalDatabase {
  _FailingLocalDatabase() : super(databaseFactory: databaseFactoryFfi);

  @override
  Future<Database> open() async => throw _openError;
}
