import 'package:do_right_now/app/quick_task_capture_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('captures a title and optional note', (tester) async {
    QuickTaskCapture? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showDialog<QuickTaskCapture>(
                  context: context,
                  builder: (_) => const QuickTaskCaptureDialog(),
                );
              },
              child: const Text('Open capture'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open capture'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '  Review release  ');
    await tester.enterText(
      find.byType(TextField).last,
      'Check the Linux package.',
    );
    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();

    expect(result?.title, 'Review release');
    expect(result?.note, 'Check the Linux package.');
  });

  testWidgets('requires a title before closing the dialog', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const QuickTaskCaptureDialog(),
              ),
              child: const Text('Open capture'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open capture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a task title.'), findsOneWidget);
    expect(find.byType(QuickTaskCaptureDialog), findsOneWidget);
  });
}
