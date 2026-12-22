import 'package:do_right_now/features/desktop_integrations/desktop_integration_ports.dart';
import 'package:do_right_now/features/desktop_integrations/mini_player_window.dart';
import 'package:do_right_now/features/desktop_integrations/mini_player_window_configuration.dart';
import 'package:do_right_now/features/preferences/mini_player_preferences.dart';
import 'package:do_right_now/features/sessions/session_coordinator.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MiniPlayerWindowConfiguration', () {
    test('round trips the session, theme, and saved preferences', () {
      final configuration = MiniPlayerWindowConfiguration(
        session: _sessionSnapshot(),
        preferences: const MiniPlayerPreferences(
          left: 120,
          top: 240,
          width: 420,
          height: 260,
          opacity: 0.7,
        ),
        isDarkTheme: true,
      );

      final restored = MiniPlayerWindowConfiguration.tryParse(
        configuration.toArguments(),
      );

      expect(restored, isNotNull);
      expect(restored!.isDarkTheme, isTrue);
      expect(restored.preferences.left, 120);
      expect(restored.preferences.top, 240);
      expect(restored.preferences.width, 420);
      expect(restored.preferences.height, 260);
      expect(restored.preferences.opacity, 0.7);
      expect(restored.session!.sampledAt, DateTime.utc(2025, 1, 2, 3, 4, 5));
      expect(restored.session!.activeSession!.taskTitle, 'Prepare release');
      expect(restored.session!.activeSession!.mode, SessionMode.countdown);
      expect(restored.session!.activeSession!.status, SessionStatus.paused);
      expect(restored.session!.activeSession!.elapsedSeconds, 240);
      expect(restored.session!.activeSession!.targetSeconds, 300);
    });

    test('rejects invalid and unrelated window arguments', () {
      expect(MiniPlayerWindowConfiguration.tryParse('not json'), isNull);
      expect(
        MiniPlayerWindowConfiguration.tryParse('{"kind":"another_window"}'),
        isNull,
      );
    });
  });

  group('MiniPlayerSurface', () {
    testWidgets('shows remaining time and sends the resume action', (
      tester,
    ) async {
      final actions = <MiniPlayerAction>[];
      var selectedOpacity = 0.9;
      await tester.pumpWidget(
        MaterialApp(
          home: MiniPlayerSurface(
            session: _sessionSnapshot(),
            preferences: MiniPlayerPreferences.defaults,
            isAlwaysOnTop: true,
            isOpacitySupported: true,
            onAction: (action) async => actions.add(action),
            onOpacityChanged: (opacity) => selectedOpacity = opacity,
          ),
        ),
      );

      expect(find.text('Prepare release'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('01:00'), findsOneWidget);

      await tester.tap(find.text('Resume'));
      await tester.pump();

      expect(actions, [MiniPlayerAction.resume]);
      expect(selectedOpacity, 0.9);
    });

    testWidgets('shows a useful empty state and native-property fallback', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MiniPlayerSurface(
            session: null,
            preferences: MiniPlayerPreferences.defaults,
            isAlwaysOnTop: false,
            isOpacitySupported: false,
            onAction: (_) async {},
            onOpacityChanged: (_) {},
          ),
        ),
      );

      expect(find.text('No active session'), findsOneWidget);
      expect(
        find.text('Start a timer from a task to see it here.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Always-on-top and transparency are unavailable here; this remains a normal window.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });

    testWidgets('uses pointer cursors for mini-player buttons', (tester) async {
      await tester.pumpWidget(
        MiniPlayerWindow(
          configuration: MiniPlayerWindowConfiguration(
            session: _sessionSnapshot(),
            preferences: MiniPlayerPreferences.defaults,
            isDarkTheme: false,
          ),
        ),
      );
      final theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;

      expect(
        theme.iconButtonTheme.style?.mouseCursor?.resolve(
          const <WidgetState>{},
        ),
        SystemMouseCursors.click,
      );
      expect(
        theme.filledButtonTheme.style?.mouseCursor?.resolve(
          const <WidgetState>{},
        ),
        SystemMouseCursors.click,
      );
    });
  });
}

SessionStateSnapshot _sessionSnapshot() => SessionStateSnapshot(
  activeSession: SessionRecord(
    id: 1,
    taskId: 'task-2',
    taskTitle: 'Prepare release',
    mode: SessionMode.countdown,
    status: SessionStatus.paused,
    startedAt: DateTime.utc(2025, 1, 2, 3),
    elapsedSeconds: 240,
    targetSeconds: 300,
  ),
  sampledAt: DateTime.utc(2025, 1, 2, 3, 4, 5),
);
