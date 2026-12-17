import 'package:do_right_now/presentation/persistence_error_presenter.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final operation in PersistenceOperation.values) {
    testWidgets('shows and dismisses a safe ${operation.name} error', (
      tester,
    ) async {
      final error = PersistenceException(
        operation: operation,
        cause: StateError('sensitive database details'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showPersistenceError(context, error.userMessage),
                child: const Text('Trigger error'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger error'));
      await tester.pumpAndSettle();

      expect(find.text(error.userMessage), findsOneWidget);
      expect(find.textContaining('sensitive database details'), findsNothing);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text(error.userMessage), findsNothing);
    });
  }
}
