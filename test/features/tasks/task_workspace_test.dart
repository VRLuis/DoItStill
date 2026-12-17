import 'dart:ui' show Tristate;

import 'package:do_right_now/app/main_shell.dart';
import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_coordinator.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/sessions/session_settings_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:do_right_now/features/tasks/task_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('task, note, and session actions are usable from the workspace', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final sessionRepository = _MemorySessionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('No tasks yet. Create one to begin.'));

    await tester.tap(find.byTooltip('Create task'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).first, 'Prepare release');
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    expect(find.byKey(const Key('task-title-field')), findsOneWidget);
    expect(find.text('Prepare release'), findsWidgets);

    const noteMarkdown =
        '- [ ] Review **release**\n- [x] Ship\n\n```dart\nprint(\'done\');\n```';
    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      noteMarkdown,
    );
    await tester.pump();
    expect(find.text('Preview'), findsNothing);
    expect(find.text('Save note'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Saved automatically'), findsOneWidget);
    final task = taskRepository.tasks.single;
    expect(task.note, noteMarkdown);

    await tester.ensureVisible(find.text('Start session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start session'));
    await _pumpUntil(tester, find.text('Pause'));
    await tester.ensureVisible(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(sessionRepository.activeSession?.taskId, task.id);

    await tester.tap(find.text('Pause'));
    await _pumpUntil(tester, find.text('Resume'));
    await tester.ensureVisible(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await _pumpUntil(tester, find.text('Finish and record'));
    await tester.ensureVisible(find.text('Finish and record'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish and record'));
    await _pumpUntil(tester, find.text('stopwatch · completed'));
    await tester.ensureVisible(find.text('stopwatch · completed'));
    await tester.pumpAndSettle();
    expect(find.text('Session history'), findsOneWidget);
    expect(
      sessionRepository.getSessions(task.id).single.status,
      SessionStatus.completed,
    );
  });

  testWidgets('quick play starts and focuses the same task session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Quick play task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );
    final sessionRepository = _MemorySessionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    final quickPlayButton = find.byKey(const Key('task-quick-play-1'));
    await _pumpUntil(tester, quickPlayButton);

    await tester.tap(quickPlayButton);
    await _pumpUntil(tester, find.text('Pause'));
    final firstSession = sessionRepository.getSessions(1).single;
    expect(firstSession.status, SessionStatus.running);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();

    expect(sessionRepository.getSessions(1), hasLength(1));
    expect(sessionRepository.activeSession?.id, firstSession.id);
    expect(sessionRepository.activeSession?.taskId, 1);

    await tester.ensureVisible(find.text('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause'));
    await _pumpUntil(tester, find.text('Resume'));
    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();

    expect(sessionRepository.getSessions(1), hasLength(1));
    expect(sessionRepository.activeSession?.id, firstSession.id);
    expect(sessionRepository.activeSession?.status, SessionStatus.paused);
  });

  testWidgets('quick play has an accessible name and keyboard activation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Keyboard task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );
    final sessionRepository = _MemorySessionStore();
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    final quickPlayButton = find.byKey(const Key('task-quick-play-1'));
    await _pumpUntil(tester, quickPlayButton);

    expect(
      tester.getSemantics(quickPlayButton).label,
      'Quick play: Keyboard task',
    );
    var quickPlayFocused =
        tester.getSemantics(quickPlayButton).flagsCollection.isFocused ==
        Tristate.isTrue;
    for (var index = 0; index < 20 && !quickPlayFocused; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      quickPlayFocused =
          tester.getSemantics(quickPlayButton).flagsCollection.isFocused ==
          Tristate.isTrue;
    }
    expect(quickPlayFocused, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _pumpUntil(tester, find.text('Pause'));
    expect(sessionRepository.activeSession?.taskId, 1);
    semantics.dispose();
  });

  testWidgets('quick play respects paused cross-task confirmation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        const TaskRecord(
          id: 1,
          title: 'Paused task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
        const TaskRecord(
          id: 2,
          title: 'Quick play target',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      ]);
    final sessionRepository = _MemorySessionStore();
    final pausedSession = await sessionRepository.startSession(
      taskId: 1,
      taskTitle: 'Paused task',
      mode: SessionMode.stopwatch,
    );
    await sessionRepository.pauseSession(pausedSession.id);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    final quickPlayButton = find.byKey(const Key('task-quick-play-2'));
    await _pumpUntil(tester, quickPlayButton);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();
    expect(find.text('Start a session for another task?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(sessionRepository.activeSession?.taskId, 1);
    expect(sessionRepository.getSessions(2), isEmpty);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start session'));
    await _pumpUntil(tester, find.text('Pause'));

    expect(sessionRepository.getSessions(1), hasLength(1));
    expect(sessionRepository.getSessions(2), hasLength(1));
    expect(sessionRepository.activeSession?.taskId, 2);
    expect(sessionRepository.activeSession?.status, SessionStatus.running);

    await tester.tap(find.byKey(const Key('task-quick-play-1')));
    await tester.pumpAndSettle();
    expect(
      find.text('Pause or finish the running session before starting another.'),
      findsOneWidget,
    );
    expect(sessionRepository.getSessions(1), hasLength(1));
    expect(sessionRepository.getSessions(2), hasLength(1));
    expect(sessionRepository.activeSession?.taskId, 2);
    expect(sessionRepository.activeSession?.status, SessionStatus.running);
  });

  testWidgets('task title shortcuts set due date, priority, and project', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
            section: TaskWorkspaceSection.projects,
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('No tasks yet. Create one to begin.'));

    await tester.tap(find.byTooltip('Create task'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.byType(TextField).first,
      'Ship release Today p1 #product_launch',
    );
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    final task = taskRepository.tasks.single;
    final now = DateTime.now();
    expect(task.title, 'Ship release');
    expect(task.dueDate, DateTime(now.year, now.month, now.day));
    expect(task.priority, TaskPriority.high);
    expect(task.projectName, 'product launch');
  });

  testWidgets('highlights detected shortcuts and shows live badges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: _MemoryTaskStore(),
            sessionCoordinator: _coordinator(_MemorySessionStore()),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('No tasks yet. Create one to begin.'));

    await tester.tap(find.byTooltip('Create task'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Shortcuts:'), findsNothing);
    expect(find.text('Today'), findsNothing);

    await tester.enterText(
      find.byType(TextField).first,
      'Ship release today p1 #product_launch',
    );
    await tester.pump();

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('product launch'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
    expect(find.byIcon(Icons.folder_outlined), findsOneWidget);

    final editableText = tester.widget<EditableText>(find.byType(EditableText));
    final renderedTitle = editableText.controller.buildTextSpan(
      context: tester.element(find.byType(EditableText)),
      style: editableText.style,
      withComposing: false,
    );
    final highlightedTokens = renderedTitle.children!
        .whereType<TextSpan>()
        .where((span) => span.style?.backgroundColor != null)
        .map((span) => span.text)
        .toList();
    expect(highlightedTokens, containsAll(['today', 'p1', '#product_launch']));
  });

  testWidgets(
    'saves Pomodoro settings and waits for the user to start next phase',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore()
        ..tasks.add(
          const TaskRecord(
            id: 1,
            title: 'Focus task',
            statusId: 1,
            statusName: 'To do',
            priority: TaskPriority.medium,
            note: '',
            isArchived: false,
          ),
        );
      final sessionRepository = _MemorySessionStore();
      final settingsStore = _MemoryPomodoroSettingsStore();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskWorkspace(
              taskRepository: taskRepository,
              sessionCoordinator: _coordinator(
                sessionRepository,
                settingsStore: settingsStore,
              ),
            ),
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Focus task'));
      await tester.tap(find.text('Focus task').first);
      await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

      await tester.ensureVisible(
        find.byKey(const Key('pomodoro-settings-expansion')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pomodoro-settings-expansion')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('pomodoro-work-minutes')),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-work-minutes')),
        '1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('pomodoro-short-break-minutes')),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-short-break-minutes')),
        '2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('pomodoro-long-break-minutes')),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-long-break-minutes')),
        '10',
      );
      await tester.ensureVisible(
        find.byKey(const Key('pomodoro-long-break-interval')),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-long-break-interval')),
        '3',
      );
      await tester.ensureVisible(
        find.byKey(const Key('save-pomodoro-settings')),
      );
      await tester.tap(find.byKey(const Key('save-pomodoro-settings')));
      await tester.pumpAndSettle();
      expect(settingsStore.settings.workDurationSeconds, 60);
      expect(settingsStore.settings.shortBreakDurationSeconds, 120);
      expect(settingsStore.settings.longBreakDurationSeconds, 600);
      expect(settingsStore.settings.longBreakInterval, 3);

      await tester.ensureVisible(
        find.byKey(const Key('session-mode-dropdown')),
      );
      await tester.tap(find.byKey(const Key('session-mode-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pomodoro work').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start session'));
      await tester.tap(find.text('Start session'));
      await _pumpUntil(tester, find.text('Pause'));
      expect(sessionRepository.activeSession?.targetSeconds, 60);

      sessionRepository.elapse(const Duration(minutes: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(sessionRepository.activeSession, isNull);
      expect(
        sessionRepository.getSessions(1).single.status,
        SessionStatus.completed,
      );
      expect(
        find.text('Recommended next: Short break. Start when you are ready.'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Pomodoro work completed. Next: Short break. Start it when ready.',
        ),
        findsOneWidget,
      );
      expect(find.text('Start session'), findsOneWidget);
      expect(find.text('Pause'), findsNothing);
    },
  );

  testWidgets('confirms task switching and requires explicit session discard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    TaskRecord task(int id, String title) => TaskRecord(
      id: id,
      title: title,
      statusId: 1,
      statusName: 'To do',
      priority: TaskPriority.medium,
      note: '',
      isArchived: false,
    );
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([task(1, 'First task'), task(2, 'Second task')]);
    final sessionRepository = _MemorySessionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('First task'));
    await tester.tap(find.text('First task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));
    await tester.ensureVisible(find.text('Start session'));
    await tester.tap(find.text('Start session'));
    await _pumpUntil(tester, find.text('Pause'));
    await tester.tap(find.text('Pause'));
    await _pumpUntil(tester, find.text('Resume'));

    await tester.tap(find.text('Second task').first);
    final titleField = find.byKey(const Key('task-title-field'));
    for (var frame = 0; frame < 100; frame++) {
      if (tester.widget<TextField>(titleField).controller?.text ==
          'Second task') {
        break;
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      tester.widget<TextField>(titleField).controller?.text,
      'Second task',
    );
    await tester.pump();
    await tester.pump();
    expect(sessionRepository.activeSession?.status, SessionStatus.paused);
    expect(sessionRepository.activeSession?.taskId, 1);
    expect(
      find.text('Start for this task'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .join(' | '),
    );
    await tester.ensureVisible(find.text('Start for this task'));
    await tester.tap(find.text('Start for this task'));
    await tester.pumpAndSettle();
    expect(find.text('Start a session for another task?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(sessionRepository.getSessions(1), hasLength(1));
    expect(
      sessionRepository.getSessions(1).single.status,
      SessionStatus.paused,
    );
    expect(sessionRepository.getSessions(2), isEmpty);

    await tester.ensureVisible(find.text('Start for this task'));
    await tester.tap(find.text('Start for this task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start session').last);
    await _pumpUntil(tester, find.text('Pause'));
    expect(sessionRepository.getSessions(2), hasLength(1));

    await tester.ensureVisible(find.text('Discard'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this session?'), findsOneWidget);
    await tester.tap(find.text('Keep session'));
    await tester.pumpAndSettle();
    expect(sessionRepository.getSessions(2), hasLength(1));

    await tester.ensureVisible(find.text('Discard'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard').last);
    await _pumpUntil(tester, find.text('Resume'));
    expect(sessionRepository.getSessions(2), isEmpty);
    expect(
      sessionRepository.getSessions(1).single.status,
      SessionStatus.paused,
    );
  });

  testWidgets('compact workspace switches between task list and details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('No tasks yet. Create one to begin.'));

    expect(find.byKey(const Key('compact-workspace-switcher')), findsOneWidget);
    expect(find.text('Task details'), findsNothing);

    await tester.tap(find.byTooltip('Create task'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).first, 'Sketch next sprint');
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    expect(find.text('Sketch next sprint'), findsWidgets);

    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();
    expect(find.text('Sketch next sprint'), findsOneWidget);
    expect(find.byKey(const Key('task-title-field')), findsNothing);

    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-title-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      'Saved when leaving the note board',
    );
    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();
    expect(
      taskRepository.tasks.single.note,
      'Saved when leaving the note board',
    );
  });

  testWidgets('compact task details remain usable with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Scaled details task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
          child: Scaffold(
            body: TaskWorkspace(
              taskRepository: taskRepository,
              sessionCoordinator: _coordinator(_MemorySessionStore()),
            ),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Scaled details task'));
    await tester.tap(find.text('Scaled details task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    expect(find.byKey(const Key('compact-workspace-switcher')), findsOneWidget);
    expect(find.byKey(const Key('task-note-field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('task editor groups its key controls in the details header', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Review launch plan',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Review launch plan'));
    await tester.tap(find.text('Review launch plan'));
    await _pumpUntil(tester, find.byKey(const Key('task-editor-header')));

    final editorHeader = find.byKey(const Key('task-editor-header'));
    expect(
      find.descendant(
        of: editorHeader,
        matching: find.byKey(const Key('task-title-field')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: editorHeader,
        matching: find.byKey(const Key('task-status-dropdown')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: editorHeader,
        matching: find.byKey(const Key('task-priority-dropdown')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('task-actions-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Archive task'), findsOneWidget);
    expect(find.text('Delete permanently'), findsOneWidget);
  });

  testWidgets('shows a safe banner when a task read fails', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore(failReads: true);
    final sessionRepository = _MemorySessionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    await _pumpUntil(
      tester,
      find.textContaining('Your local data could not be read'),
    );

    expect(
      find.textContaining('Your local data could not be read'),
      findsWidgets,
    );
    expect(find.textContaining('sqlite'), findsNothing);
  });

  testWidgets('shows a safe banner when saving a note fails', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore(failWrites: true)
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Existing task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );
    final sessionRepository = _MemorySessionStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(sessionRepository),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Existing task'));
    await tester.tap(find.text('Existing task'));
    await _pumpUntil(tester, find.byKey(const Key('task-note-field')));
    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      'Unsaved note',
    );
    await _pumpUntil(
      tester,
      find.textContaining('Your changes could not be saved'),
    );

    expect(find.textContaining('private database details'), findsNothing);
  });

  testWidgets('saves project and tag metadata from task details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: 1,
          title: 'Organize task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
        ),
      );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
            section: TaskWorkspaceSection.highPriority,
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Organize task'));
    await tester.tap(find.text('Organize task'));
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    await tester.scrollUntilVisible(
      find.byKey(const Key('task-project-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    await tester.enterText(
      find.byKey(const Key('task-project-field')),
      'Launch',
    );
    await tester.enterText(
      find.byKey(const Key('task-tags-field')),
      'Work, UI',
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('save-task-metadata-button')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    await tester.tap(find.byKey(const Key('save-task-metadata-button')));
    await tester.pump(const Duration(milliseconds: 300));

    final savedTask = taskRepository.tasks.single;
    expect(savedTask.projectName, 'Launch');
    expect(savedTask.tags, ['Work', 'UI']);
    expect(find.byKey(const Key('task-due-date-button')), findsOneWidget);
    expect(find.byKey(const Key('task-reminder-button')), findsOneWidget);
  });

  testWidgets('filters tasks by today, upcoming, project, and tag', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        TaskRecord(
          id: 1,
          title: 'Due today',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          dueDate: today,
          projectName: 'Project A',
          tags: const ['Design'],
        ),
        TaskRecord(
          id: 2,
          title: 'Due upcoming',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          dueDate: today.add(const Duration(days: 1)),
          projectName: 'Project B',
          tags: const ['Release'],
        ),
        TaskRecord(
          id: 3,
          title: 'Overdue task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          dueDate: today.subtract(const Duration(days: 1)),
          projectName: 'Project A',
          tags: const ['Design'],
        ),
      ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
            section: TaskWorkspaceSection.projects,
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Due upcoming'));
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-date-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Due today').last);
    await tester.pumpAndSettle();
    expect(find.text('Due today'), findsWidgets);
    expect(find.text('Due upcoming'), findsNothing);
    expect(find.text('Overdue task'), findsNothing);

    await tester.tap(find.byKey(const Key('task-date-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('High priority').last);
    await tester.pumpAndSettle();
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Overdue task'), findsOneWidget);
    expect(find.text('Due upcoming'), findsNothing);

    await tester.tap(find.byKey(const Key('task-date-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upcoming').last);
    await tester.pumpAndSettle();
    expect(find.text('Due upcoming'), findsOneWidget);
    expect(find.text('Due today'), findsNothing);
    expect(find.text('Overdue task'), findsNothing);

    await tester.tap(find.byKey(const Key('task-date-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All tasks').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-project-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Project A').last);
    await tester.pumpAndSettle();
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Overdue task'), findsOneWidget);
    expect(find.text('Due upcoming'), findsNothing);

    await tester.tap(find.byKey(const Key('task-tag-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design').last);
    await tester.pumpAndSettle();
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Overdue task'), findsOneWidget);
    expect(find.text('Due upcoming'), findsNothing);
  });

  testWidgets('Inbox empty state offers task creation when no tasks match', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        const TaskRecord(
          id: 1,
          title: 'Completed task',
          statusId: 3,
          statusName: 'Done',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
        const TaskRecord(
          id: 2,
          title: 'Project task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          projectName: 'Launch',
        ),
      ])
      .._nextId = 3;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: _coordinator(_MemorySessionStore()),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('No inbox tasks yet.'));

    expect(find.text('Completed task'), findsNothing);
    expect(find.text('Project task'), findsNothing);
    await tester.tap(find.byKey(const Key('inbox-empty-create-task')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).first, 'A new inbox task');
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    expect(taskRepository.tasks.last.title, 'A new inbox task');
    expect(taskRepository.tasks.last.projectName, isNull);
  });

  testWidgets('sidebar opens Inbox and routes to task sections', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateTime.now();
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        TaskRecord(
          id: 1,
          title: 'High priority work',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
        ),
        TaskRecord(
          id: 2,
          title: 'Undated inbox work',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
        TaskRecord(
          id: 3,
          title: 'Project work',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.low,
          note: '',
          isArchived: false,
          projectName: 'Launch',
        ),
        TaskRecord(
          id: 4,
          title: 'Due today work',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          dueDate: DateTime(today.year, today.month, today.day),
        ),
        const TaskRecord(
          id: 5,
          title: 'Completed work',
          statusId: 3,
          statusName: 'Done',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      ]);
    final sessionStore = _MemorySessionStore();
    final recentSession = await sessionStore.startSession(
      taskId: 2,
      taskTitle: 'Undated inbox work',
      mode: SessionMode.stopwatch,
    );
    await sessionStore.finishSession(recentSession.id);

    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          taskRepository: taskRepository,
          sessionCoordinator: _coordinator(sessionStore),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Undated inbox work'));

    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      1,
    );
    expect(find.text('Recent sessions'), findsOneWidget);
    expect(find.text('High priority work'), findsOneWidget);
    expect(find.text('Due today work'), findsOneWidget);
    expect(find.text('Undated inbox work'), findsWidgets);
    expect(find.text('Project work'), findsNothing);
    expect(find.text('Completed work'), findsNothing);
    expect(find.textContaining('Stopwatch · completed'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Today'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Due today work'), findsOneWidget);
    expect(find.text('Undated inbox work'), findsNothing);
    expect(find.text('Project work'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('High Priority'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('High priority work'), findsOneWidget);
    expect(find.text('Undated inbox work'), findsNothing);
    expect(find.text('Project work'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Projects'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Project work'), findsOneWidget);
    expect(find.text('High priority work'), findsNothing);
  });

  testWidgets('section changes save notes and retain the active task session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateTime.now();
    final dueToday = DateTime(today.year, today.month, today.day);
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        TaskRecord(
          id: 1,
          title: 'Continuity task',
          statusId: 1,
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          dueDate: dueToday,
        ),
      );
    final sessionStore = _MemorySessionStore();
    await sessionStore.startSession(
      taskId: 1,
      taskTitle: 'Continuity task',
      mode: SessionMode.stopwatch,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          taskRepository: taskRepository,
          sessionCoordinator: _coordinator(sessionStore),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Continuity task'));
    await tester.tap(find.text('Continuity task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-note-field')));

    const note = 'Keep this note with the selected task.';
    await tester.enterText(find.byKey(const Key('task-note-field')), note);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Today'),
      ),
    );
    await tester.pumpAndSettle();

    expect(taskRepository.tasks.single.note, note);
    expect(find.text('Continuity task'), findsWidgets);
    expect(find.byKey(const Key('task-note-field')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('task-note-field')))
          .controller
          ?.text,
      note,
    );
    final activeSession = await sessionStore.getActiveSession();
    expect(activeSession?.taskId, 1);
    expect(activeSession?.status, SessionStatus.running);
  });
}

Future<void> _pumpUntil(WidgetTester tester, Finder target) async {
  for (var frame = 0; frame < 100 && target.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(target, findsWidgets);
}

Finder _taskDetailsScrollable() => find
    .descendant(
      of: find.byKey(const Key('task-details-scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

class _MemoryTaskStore implements TaskStore {
  _MemoryTaskStore({this.failReads = false, this.failWrites = false});

  final bool failReads;
  final bool failWrites;
  final statuses = const [
    TaskStatus(id: 1, name: 'To do', sortOrder: 0),
    TaskStatus(id: 2, name: 'In progress', sortOrder: 1),
    TaskStatus(id: 3, name: 'Done', sortOrder: 2),
  ];
  final tasks = <TaskRecord>[];
  var _nextId = 1;

  @override
  Future<List<TaskStatus>> getStatuses() async => statuses;

  @override
  Future<List<TaskRecord>> getTasks({bool includeArchived = false}) async {
    if (failReads) {
      throw const PersistenceException(
        operation: PersistenceOperation.reading,
        cause: 'private database details',
      );
    }
    return tasks
        .where((task) => includeArchived || !task.isArchived)
        .toList(growable: false);
  }

  @override
  Future<TaskRecord?> getTask(int taskId) async => _findTask(taskId);

  @override
  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
  }) async {
    _throwWriteError();
    final status = statuses.firstWhere((item) => item.id == (statusId ?? 1));
    final task = TaskRecord(
      id: _nextId++,
      title: title.trim(),
      statusId: status.id,
      statusName: status.name,
      priority: priority,
      note: note,
      isArchived: false,
      dueDate: dueDate == null
          ? null
          : DateTime(dueDate.year, dueDate.month, dueDate.day),
      projectName: projectName,
    );
    tasks.add(task);
    return task;
  }

  @override
  Future<void> updateTask(
    int taskId, {
    String? title,
    int? statusId,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    String? projectName,
    bool clearProject = false,
    List<String>? tags,
  }) async {
    _throwWriteError();
    final taskIndex = tasks.indexWhere((item) => item.id == taskId);
    if (taskIndex < 0) {
      throw TaskNotFoundException(taskId);
    }
    final previous = tasks[taskIndex];
    final status = statuses.firstWhere(
      (item) => item.id == (statusId ?? previous.statusId),
    );
    final normalizedTags = <String, String>{};
    if (tags != null) {
      for (final tag in tags) {
        final name = tag.trim();
        if (name.isNotEmpty) {
          normalizedTags.putIfAbsent(name.toLowerCase(), () => name);
        }
      }
    }
    tasks[taskIndex] = TaskRecord(
      id: previous.id,
      title: title?.trim() ?? previous.title,
      statusId: status.id,
      statusName: status.name,
      priority: priority ?? previous.priority,
      note: previous.note,
      isArchived: previous.isArchived,
      dueDate: clearDueDate ? null : dueDate ?? previous.dueDate,
      reminderAt: clearReminderAt ? null : reminderAt ?? previous.reminderAt,
      projectName: clearProject
          ? null
          : projectName?.trim() ?? previous.projectName,
      tags: tags == null ? previous.tags : normalizedTags.values.toList(),
    );
  }

  @override
  Future<void> saveNote(int taskId, String markdown) async {
    _throwWriteError();
    final taskIndex = tasks.indexWhere((item) => item.id == taskId);
    if (taskIndex < 0) {
      throw TaskNotFoundException(taskId);
    }
    final previous = tasks[taskIndex];
    tasks[taskIndex] = TaskRecord(
      id: previous.id,
      title: previous.title,
      statusId: previous.statusId,
      statusName: previous.statusName,
      priority: previous.priority,
      note: markdown,
      isArchived: previous.isArchived,
      dueDate: previous.dueDate,
      reminderAt: previous.reminderAt,
      projectName: previous.projectName,
      tags: previous.tags,
    );
  }

  @override
  Future<void> setArchived(int taskId, {required bool archived}) async {
    _throwWriteError();
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index < 0) {
      throw TaskNotFoundException(taskId);
    }
    final task = tasks[index];
    tasks[index] = TaskRecord(
      id: task.id,
      title: task.title,
      statusId: task.statusId,
      statusName: task.statusName,
      priority: task.priority,
      note: task.note,
      isArchived: archived,
      dueDate: task.dueDate,
      reminderAt: task.reminderAt,
      projectName: task.projectName,
      tags: task.tags,
    );
  }

  @override
  Future<void> deleteTask(int taskId) async {
    _throwWriteError();
    tasks.removeWhere((task) => task.id == taskId);
  }

  void _throwWriteError() {
    if (failWrites) {
      throw const PersistenceException(
        operation: PersistenceOperation.writing,
        cause: 'private database details',
      );
    }
  }

  TaskRecord? _findTask(int taskId) {
    for (final task in tasks) {
      if (task.id == taskId) {
        return task;
      }
    }
    return null;
  }
}

class _MemorySessionStore implements SessionStore {
  final _sessions = <SessionRecord>[];
  var _nextId = 1;
  DateTime _now = DateTime.utc(2026, 12, 14, 12);

  DateTime get now => _now;

  void elapse(Duration duration) {
    _now = _now.add(duration);
  }

  SessionRecord? get activeSession {
    for (final session in _sessions) {
      if (session.status == SessionStatus.running) {
        return session;
      }
    }
    for (final session in _sessions.reversed) {
      if (session.status == SessionStatus.paused) {
        return session;
      }
    }
    return null;
  }

  List<SessionRecord> getSessions(int taskId) => _sessions
      .where((session) => session.taskId == taskId)
      .toList(growable: false);

  @override
  Future<SessionRecord?> getActiveSession() async => activeSession;

  @override
  Future<List<SessionRecord>> getSessionsForTask(int taskId) async =>
      getSessions(taskId);

  @override
  Future<List<SessionRecord>> getRecentSessions({int limit = 8}) async {
    final recentSessions = _sessions.toList()
      ..sort((first, second) {
        final byStart = second.startedAt.compareTo(first.startedAt);
        return byStart != 0 ? byStart : second.id.compareTo(first.id);
      });
    return recentSessions.take(limit).toList(growable: false);
  }

  @override
  Future<int> getCompletedPomodoroWorkSessionCount() async => _sessions
      .where(
        (session) =>
            session.mode == SessionMode.pomodoroWork &&
            session.status == SessionStatus.completed,
      )
      .length;

  @override
  Future<SessionRecord> startSession({
    required int taskId,
    required String taskTitle,
    required SessionMode mode,
    int? targetSeconds,
  }) async {
    if (_sessions.any((session) => session.status == SessionStatus.running)) {
      throw StateError(
        'Pause or finish the running session before starting another.',
      );
    }
    final session = SessionRecord(
      id: _nextId++,
      taskId: taskId,
      taskTitle: taskTitle,
      mode: mode,
      status: SessionStatus.running,
      startedAt: _now,
      activeSince: _now,
      targetSeconds: targetSeconds,
      elapsedSeconds: 0,
    );
    _sessions.add(session);
    return session;
  }

  @override
  Future<void> pauseSession(int sessionId) async {
    final session = _findSession(sessionId);
    _replaceSession(
      session,
      status: SessionStatus.paused,
      elapsedSeconds: session.elapsedAt(_now),
      activeSince: null,
    );
  }

  @override
  Future<void> resumeSession(int sessionId) async {
    if (_sessions.any((session) => session.status == SessionStatus.running)) {
      throw StateError(
        'Pause or finish the running session before resuming another.',
      );
    }
    final session = _findSession(sessionId);
    _replaceSession(session, status: SessionStatus.running, activeSince: _now);
  }

  @override
  Future<void> finishSession(int sessionId) async {
    final session = _findSession(sessionId);
    _replaceSession(
      session,
      status: SessionStatus.completed,
      elapsedSeconds: session.elapsedAt(_now),
      activeSince: null,
      endedAt: _now,
    );
  }

  @override
  Future<SessionRecord?> completeTimedSessionAtTarget(int sessionId) async {
    final session = _findSession(sessionId);
    final targetSeconds = session.targetSeconds;
    final activeSince = session.activeSince;
    if (session.status != SessionStatus.running ||
        targetSeconds == null ||
        activeSince == null ||
        session.elapsedAt(_now) < targetSeconds) {
      return null;
    }
    final endedAt = activeSince.add(
      Duration(seconds: targetSeconds - session.elapsedSeconds),
    );
    _replaceSession(
      session,
      status: SessionStatus.completed,
      elapsedSeconds: targetSeconds,
      activeSince: null,
      endedAt: endedAt,
    );
    return _findSession(sessionId);
  }

  @override
  Future<void> discardSession(int sessionId) async {
    _sessions.removeWhere((session) => session.id == sessionId);
  }

  SessionRecord _findSession(int sessionId) =>
      _sessions.firstWhere((session) => session.id == sessionId);

  void _replaceSession(
    SessionRecord previous, {
    required SessionStatus status,
    int? elapsedSeconds,
    DateTime? activeSince,
    DateTime? endedAt,
  }) {
    final index = _sessions.indexOf(previous);
    _sessions[index] = SessionRecord(
      id: previous.id,
      taskId: previous.taskId,
      taskTitle: previous.taskTitle,
      mode: previous.mode,
      status: status,
      startedAt: previous.startedAt,
      activeSince: activeSince,
      endedAt: endedAt,
      targetSeconds: previous.targetSeconds,
      elapsedSeconds: elapsedSeconds ?? previous.elapsedSeconds,
    );
    _now = _now.add(const Duration(seconds: 1));
  }
}

SessionCoordinator _coordinator(
  _MemorySessionStore sessionStore, {
  _MemoryPomodoroSettingsStore? settingsStore,
}) => SessionCoordinator(
  sessionStore: sessionStore,
  settingsStore: settingsStore ?? _MemoryPomodoroSettingsStore(),
  clock: () => sessionStore.now,
);

class _MemoryPomodoroSettingsStore implements SessionSettingsStore {
  PomodoroSettings settings = const PomodoroSettings();

  @override
  Future<PomodoroSettings> load() async => settings;

  @override
  Future<void> save(PomodoroSettings settings) async {
    settings.validate();
    this.settings = settings;
  }
}
