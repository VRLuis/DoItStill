import 'package:do_right_now/app/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('wide layout navigates between sections', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Inbox view'), findsOneWidget);

    await tester.tap(find.text('Today').first);
    await tester.pumpAndSettle();

    expect(find.text('Today view'), findsOneWidget);
  });

  testWidgets('sidebar provides a standalone Pomodoro destination', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(find.text('Pomodoro'), findsOneWidget);
    await tester.tap(find.text('Pomodoro'));
    await tester.pumpAndSettle();

    expect(find.text('Pomodoro view'), findsOneWidget);
  });

  testWidgets('compact layout uses bottom navigation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Inbox view'), findsOneWidget);
  });

  testWidgets('narrow desktop layout uses the compact navigation rail', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(540, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));

    expect(tester.getSize(find.byType(NavigationRail)).width, 68);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('wide navigation is reachable and activatable by keyboard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: MainShell()));
    final inboxLabel = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Today'),
    );
    final inboxFocus = Focus.of(tester.element(inboxLabel));
    var inboxFocused = inboxFocus.hasFocus;
    for (var index = 0; index < 12 && !inboxFocused; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      inboxFocused = inboxFocus.hasFocus;
    }
    expect(inboxFocused, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Today view'), findsOneWidget);
  });

  testWidgets('narrow layout adapts to larger text in both themes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(540, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final theme in [
      ThemeData.light(useMaterial3: true),
      ThemeData.dark(useMaterial3: true),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: const MainShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.text('Projects').last);
      await tester.pumpAndSettle();
      expect(find.text('Projects view'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
