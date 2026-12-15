import 'package:do_right_now/app/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('wide layout navigates between sections', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Today view'), findsOneWidget);

    await tester.tap(find.text('Inbox').first);
    await tester.pumpAndSettle();

    expect(find.text('Inbox view'), findsOneWidget);
  });

  testWidgets('compact layout uses bottom navigation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Today view'), findsOneWidget);
  });
}
