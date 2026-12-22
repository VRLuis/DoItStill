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
  testWidgets(
    'Markdown task editor provides split, preview and formatting views',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore();
      await taskRepository.createTask(title: 'Markdown editor task');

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
      await _pumpUntil(tester, find.text('Markdown editor task'));
      await tester.tap(find.text('Markdown editor task').first);
      await _pumpUntil(tester, find.byKey(const Key('task-note-field')));
      await tester.pumpAndSettle();

      expect(find.text('Split'), findsOneWidget);
      expect(find.byKey(const Key('note-markdown-preview')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('task-note-field')),
        '# Markdown editor preview\n- [ ] Preview checkbox\nA **focused** note.',
      );
      await tester.pump();
      final previewCheckbox = find.descendant(
        of: find.byKey(const Key('markdown-checklist-item-1')),
        matching: find.byType(Checkbox),
      );
      await tester.ensureVisible(previewCheckbox);
      await tester.pumpAndSettle();
      await tester.tap(previewCheckbox);
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('task-note-field')))
            .controller!
            .text,
        contains('- [x] Preview checkbox'),
      );
      await tester.ensureVisible(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('task-note-field')), findsNothing);
      expect(find.text('Markdown editor preview'), findsOneWidget);

      await tester.tap(find.text('Write'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task-note-field')),
        'focused',
      );
      tester
          .widget<TextField>(find.byKey(const Key('task-note-field')))
          .controller!
          .selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 7,
      );
      await tester.tap(find.byKey(const Key('note-format-bold')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('task-note-field')))
            .controller!
            .text,
        '**focused**',
      );
    },
  );

  testWidgets('header timer follows the active session and toggles pause', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final sessionStore = _MemorySessionStore()..setNow(DateTime.now());
    final coordinator = _coordinator(sessionStore);
    await coordinator.startSession(
      taskId: null,
      taskTitle: 'Focused writing',
      mode: SessionMode.stopwatch,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          taskRepository: taskRepository,
          sessionCoordinator: coordinator,
        ),
      ),
    );

    final timerPill = find.byKey(const Key('active-session-timer-pill'));
    await _pumpUntil(tester, timerPill);
    expect(
      find.descendant(of: timerPill, matching: find.text('Focused writing')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: timerPill, matching: find.text('00:00')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Pause timer'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Resume timer'), findsOneWidget);

    await tester.tap(find.byTooltip('Resume timer'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause timer'), findsOneWidget);
  });

  testWidgets('opens task details in a popup over the section content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Centered task');
    final sessionCoordinator = _coordinator(_MemorySessionStore());
    await sessionCoordinator.startSession(
      taskId: task.id,
      taskTitle: task.title,
      mode: SessionMode.stopwatch,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskWorkspace(
            taskRepository: taskRepository,
            sessionCoordinator: sessionCoordinator,
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Centered task'));

    final centeredContent = find.byKey(const Key('centered-section-content'));
    expect(tester.getSize(centeredContent).width, 760);
    expect(tester.getRect(centeredContent).center.dx, 640);
    expect(find.text('Select a task to view its details.'), findsNothing);
    await tester.tap(find.text('Centered task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-details-dialog')));

    expect(find.byKey(const Key('task-title-field')), findsOneWidget);
    expect(find.byKey(const Key('task-details-dialog')), findsOneWidget);
    expect(find.text('Focus session'), findsNothing);
    expect(find.text('Start session'), findsNothing);
    expect(find.byKey(const Key('session-clock')), findsNothing);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('task-details-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-details-dialog')), findsNothing);
  });

  testWidgets('refreshes task content when the vault refresh action is used', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Before external edit');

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
    await _pumpUntil(tester, find.text('Before external edit'));

    taskRepository.tasks[0] = TaskRecord(
      id: task.id,
      title: 'After external edit',
      statusId: task.statusId,
      statusName: task.statusName,
      priority: task.priority,
      note: 'Updated Markdown note',
      isArchived: false,
    );
    await tester.tap(find.byKey(const Key('task-refresh-button')));
    await _pumpUntil(tester, find.text('After external edit'));
    expect(find.text('Before external edit'), findsNothing);
  });

  testWidgets('keeps task details selected by stable ID after refresh', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Selected task');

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
    await _pumpUntil(tester, find.text('Selected task'));
    await tester.tap(find.text('Selected task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-details-dialog')));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('task-title-field')))
          .controller!
          .text,
      'Selected task',
    );

    taskRepository.tasks[0] = TaskRecord(
      id: task.id,
      title: 'Edited outside the app',
      statusId: task.statusId,
      statusName: task.statusName,
      priority: task.priority,
      note: 'External note update',
      isArchived: false,
    );
    await tester.tap(find.byKey(const Key('task-details-refresh')));
    await tester.pump();
    await tester.pump();

    expect(
      tester
          .widget<TextField>(find.byKey(const Key('task-title-field')))
          .controller!
          .text,
      'Edited outside the app',
    );
    expect(find.byKey(const Key('task-details-dialog')), findsOneWidget);
  });

  testWidgets(
    'creates a task from the bottom of Today with today as its due date',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await taskRepository.createTask(
        title: 'Existing today task',
        dueDate: today,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskWorkspace(
              taskRepository: taskRepository,
              sessionCoordinator: _coordinator(_MemorySessionStore()),
              section: TaskWorkspaceSection.today,
            ),
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Existing today task'));
      final createTaskButton = find.byKey(const Key('task-list-create-task'));
      await tester.ensureVisible(createTaskButton);
      expect(
        tester.getTopLeft(createTaskButton).dy,
        greaterThan(tester.getTopLeft(find.text('Existing today task')).dy),
      );
      await tester.tap(createTaskButton);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('create-task-title-field')),
        'Draft agenda',
      );
      await tester.tap(find.text('Create'));
      await _pumpUntil(tester, find.text('Draft agenda'));

      final createdTask = taskRepository.tasks.singleWhere(
        (task) => task.title == 'Draft agenda',
      );
      expect(createdTask.dueDate, today);
    },
  );

  testWidgets('creates a project-list task in its first board section', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final project = await taskRepository.createProject(name: 'Inline project');
    final firstSection = (await taskRepository.getProjectSections(project.id))
        .first;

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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-list-create-task')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('create-task-title-field')),
      'Project task',
    );
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.text('Project task'));

    final createdTask = taskRepository.tasks.single;
    expect(createdTask.projectId, project.id);
    expect(createdTask.projectSectionId, firstSection.id);
  });

  testWidgets('task and note actions are usable from the workspace', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Prepare release');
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
    await _pumpUntil(tester, find.text('Prepare release'));
    await tester.tap(find.text('Prepare release').first);
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));
    expect(find.byKey(const Key('task-title-field')), findsOneWidget);
    expect(find.text('Focus session'), findsNothing);
    expect(find.text('Start session'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );

    expect(find.text('Prepare release'), findsWidgets);

    const noteMarkdown =
        '- [ ] Review **release**\n- [x] Ship\n\n```dart\nprint(\'done\');\n```';
    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      noteMarkdown,
    );
    await tester.pump();
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Save note'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect((await taskRepository.getTask(task.id))?.note, '');

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('Saved automatically'), findsOneWidget);
    expect((await taskRepository.getTask(task.id))?.note, noteMarkdown);

    await tester.scrollUntilVisible(
      find.text('Session history'),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    expect(find.text('Session history'), findsOneWidget);
  });

  testWidgets('creates a project board and assigns tasks to its section', (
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
    await _pumpUntil(tester, find.byKey(const Key('projects-create-button')));
    await tester.tap(find.byKey(const Key('projects-create-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'Product launch',
    );
    await tester.tap(find.byKey(const Key('project-create-submit')));
    await _pumpUntil(tester, find.text('Project workspace'));

    final project = taskRepository.projects.single;
    expect(
      taskRepository.projectSections
          .where((section) => section.projectId == project.id)
          .map((section) => section.name),
      ['To do', 'In progress', 'Done'],
    );
    await tester.tap(find.text('Kanban'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('projects-add-section-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-section-name-field')),
      'Review',
    );
    await tester.tap(find.byKey(const Key('project-section-create-submit')));

    final reviewSection = taskRepository.projectSections.singleWhere(
      (section) => section.name == 'Review',
    );
    final createTaskInReviewSection = find.byKey(
      Key('project-section-create-task-${reviewSection.id}'),
    );
    await _pumpUntil(tester, createTaskInReviewSection);
    await tester.ensureVisible(createTaskInReviewSection);
    await tester.tap(createTaskInReviewSection);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Review launch plan');
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.text('Review launch plan'));

    final task = taskRepository.tasks.single;
    expect(task.projectId, project.id);
    expect(task.projectName, project.name);
    expect(task.projectSectionId, reviewSection.id);
    expect(task.projectSectionName, 'Review');
    expect(task.statusName, 'To do');
    final taskCard = find.byKey(
      Key('project-task-card-${task.id}'),
      skipOffstage: false,
    );
    await _pumpUntil(tester, taskCard);
    await tester.ensureVisible(taskCard);
    await tester.pump();
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(Key('project-task-completion-${task.id}')),
          )
          .semanticLabel,
      'Mark Review launch plan as complete',
    );
    expect(
      tester
          .widget<AnimatedContainer>(
            find.byKey(Key('project-task-completion-animation-${task.id}')),
          )
          .duration,
      const Duration(milliseconds: 350),
    );
    expect(
      (tester
                  .widget<Container>(
                    find.byKey(Key('project-task-priority-${task.id}')),
                  )
                  .decoration!
              as BoxDecoration)
          .color,
      const Color(0xFFF9A825),
    );
  });

  testWidgets('deletes a project-board task from its actions menu', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final project = await taskRepository.createProject(name: 'Board project');
    final section = (await taskRepository.getProjectSections(project.id)).first;
    final task = await taskRepository.createTask(
      title: 'Delete board task',
      projectId: project.id,
      projectSectionId: section.id,
    );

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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kanban'));
    await tester.pumpAndSettle();

    final taskActions = find.byKey(Key('task-actions-menu-${task.id}'));
    await tester.ensureVisible(taskActions);
    await tester.tap(taskActions);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('task-delete-action-${task.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Delete task permanently?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('task-delete-confirm')));
    await tester.pumpAndSettle();

    expect(await taskRepository.getTask(task.id), isNull);
    expect(find.text('Delete board task'), findsNothing);
  });

  testWidgets('manages project sections and safely deletes a project', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final project = await taskRepository.createProject(name: 'Project to keep');
    final sections = await taskRepository.getProjectSections(project.id);
    final task = await taskRepository.createTask(
      title: 'Keep this project task',
      note: 'Keep these notes.',
      projectId: project.id,
      projectSectionId: sections.first.id,
    );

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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kanban'));
    await tester.pumpAndSettle();

    final sectionActions = find.byKey(
      Key('project-section-actions-${sections.first.id}'),
    );
    await tester.tap(sectionActions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename section'));
    await tester.pumpAndSettle();
    final renameField = find.byKey(
      Key('project-section-rename-field-${sections.first.id}'),
    );
    await tester.enterText(renameField, 'Planning');
    await tester.tap(
      find.byKey(Key('project-section-rename-submit-${sections.first.id}')),
    );
    await _pumpUntil(tester, find.text('Planning'));
    expect(
      (await taskRepository.getTask(task.id))?.projectSectionName,
      'Planning',
    );

    await tester.ensureVisible(sectionActions);
    await tester.pumpAndSettle();
    await tester.tap(sectionActions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete section'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(Key('project-section-move-target-${sections.first.id}')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(Key('project-section-delete-confirm-${sections.first.id}')),
    );
    await _pumpUntil(tester, find.text('Keep this project task'));
    final reassignedTask = (await taskRepository.getTask(task.id))!;
    expect(reassignedTask.projectSectionId, sections[1].id);
    expect(reassignedTask.projectSectionName, sections[1].name);
    expect(
      taskRepository.projectSections.any(
        (section) => section.id == sections.first.id,
      ),
      isFalse,
    );

    final projectsBackButton = find.byKey(const Key('projects-back-button'));
    await tester.ensureVisible(projectsBackButton);
    await tester.pumpAndSettle();
    await tester.tap(projectsBackButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('project-actions-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete project'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('project-delete-confirm-${project.id}')));
    await _pumpUntil(tester, find.textContaining('No projects yet'));

    expect(taskRepository.projects, isEmpty);
    final preservedTask = (await taskRepository.getTask(task.id))!;
    expect(preservedTask.projectId, isNull);
    expect(preservedTask.projectSectionId, isNull);
    expect(preservedTask.note, 'Keep these notes.');
  });

  testWidgets('quick play starts and focuses the same task session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: '1',
          title: 'Quick play task',
          statusId: 'status-1',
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
    await tester.pumpAndSettle();
    final firstSession = sessionRepository.getSessions('1').single;
    expect(firstSession.status, SessionStatus.running);
    expect(find.text('Started Quick play task.'), findsOneWidget);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();

    expect(
      find.text('Timer already running for Quick play task.'),
      findsOneWidget,
    );
    expect(sessionRepository.getSessions('1'), hasLength(1));
    expect(sessionRepository.activeSession?.id, firstSession.id);
    expect(sessionRepository.activeSession?.taskId, '1');
    expect(sessionRepository.activeSession?.status, SessionStatus.running);
  });

  testWidgets('quick play has an accessible name and keyboard activation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: '1',
          title: 'Keyboard task',
          statusId: 'status-1',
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
    await tester.pumpAndSettle();
    expect(sessionRepository.activeSession?.taskId, '1');
    semantics.dispose();
  });

  testWidgets('quick play reports when its task session is paused', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: '1',
          title: 'Paused quick play task',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      );
    final sessionRepository = _MemorySessionStore();
    final pausedSession = await sessionRepository.startSession(
      taskId: '1',
      taskTitle: 'Paused quick play task',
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
    final quickPlayButton = find.byKey(const Key('task-quick-play-1'));
    await _pumpUntil(tester, quickPlayButton);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();

    expect(
      find.text('A session for Paused quick play task is paused.'),
      findsOneWidget,
    );
    expect(sessionRepository.activeSession?.status, SessionStatus.paused);
  });

  testWidgets('quick play respects paused cross-task confirmation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        const TaskRecord(
          id: '1',
          title: 'Paused task',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
        const TaskRecord(
          id: '2',
          title: 'Quick play target',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      ]);
    final sessionRepository = _MemorySessionStore();
    final pausedSession = await sessionRepository.startSession(
      taskId: '1',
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
    expect(sessionRepository.activeSession?.taskId, '1');
    expect(sessionRepository.getSessions('2'), isEmpty);

    await tester.tap(quickPlayButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start session'));
    await tester.pumpAndSettle();

    expect(sessionRepository.getSessions('1'), hasLength(1));
    expect(sessionRepository.getSessions('2'), hasLength(1));
    expect(sessionRepository.activeSession?.taskId, '2');
    expect(sessionRepository.activeSession?.status, SessionStatus.running);

    await tester.tap(find.byKey(const Key('task-quick-play-1')));
    await tester.pumpAndSettle();
    expect(
      find.text('Pause or finish the running session before starting another.'),
      findsOneWidget,
    );
    expect(sessionRepository.getSessions('1'), hasLength(1));
    expect(sessionRepository.getSessions('2'), hasLength(1));
    expect(sessionRepository.activeSession?.taskId, '2');
    expect(sessionRepository.activeSession?.status, SessionStatus.running);
  });

  testWidgets('task title shortcuts set due date, priority, and project', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final project = await taskRepository.createProject(name: 'product launch');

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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kanban'));
    await tester.pumpAndSettle();
    final defaultSection = taskRepository.projectSections.first;
    await tester.tap(
      find.byKey(Key('project-section-create-task-${defaultSection.id}')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Ship release Today p1 #product_launch',
    );
    await tester.tap(find.text('Create'));
    await _pumpUntil(tester, find.text('Ship release'));

    final task = taskRepository.tasks.single;
    final now = DateTime.now();
    expect(task.title, 'Ship release');
    expect(task.dueDate, DateTime(now.year, now.month, now.day));
    expect(task.priority, TaskPriority.high);
    expect(task.projectId, project.id);
    expect(task.projectName, project.name);
    expect(task.projectSectionId, defaultSection.id);
  });

  testWidgets(
    'editing a task title saves on focus loss and applies shortcuts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore();
      final project = await taskRepository.createProject(
        name: 'product launch',
      );
      final task = await taskRepository.createTask(title: 'Initial title');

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
      await _pumpUntil(tester, find.text('Initial title'));
      await tester.tap(find.text('Initial title').first);
      await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

      final titleField = find.byKey(const Key('task-title-field'));
      await tester.enterText(titleField, 'Review roadmap');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(taskRepository.tasks.single.title, 'Initial title');

      await tester.tap(find.text('Properties'));
      await tester.pumpAndSettle();
      expect(taskRepository.tasks.single.title, 'Review roadmap');

      await tester.enterText(
        titleField,
        'Review roadmap Tomorrow p1 #product_launch',
      );
      await tester.tap(find.byKey(const Key('task-details-close')));
      await tester.pumpAndSettle();

      final updatedTask = taskRepository.tasks.single;
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(updatedTask.id, task.id);
      expect(updatedTask.title, 'Review roadmap');
      expect(
        updatedTask.dueDate,
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
      );
      expect(updatedTask.priority, TaskPriority.high);
      expect(updatedTask.projectId, project.id);
      expect(find.byKey(const Key('save-task-title-button')), findsNothing);
    },
  );

  testWidgets('editing a task title shows live shortcut feedback', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    await taskRepository.createProject(name: 'product launch');
    await taskRepository.createTask(title: 'Initial title');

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
    await _pumpUntil(tester, find.text('Initial title'));
    await tester.tap(find.text('Initial title').first);
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));

    final titleField = find.byKey(const Key('task-title-field'));
    await tester.enterText(
      titleField,
      'Plan release tomorrow p1 #product_launch',
    );
    await tester.pump();

    final badges = find.byKey(const Key('task-title-shortcut-badges'));
    expect(badges, findsOneWidget);
    expect(
      find.descendant(of: badges, matching: find.text('Tomorrow')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: badges, matching: find.text('High')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: badges, matching: find.text('product launch')),
      findsOneWidget,
    );

    final editableText = tester.widget<EditableText>(
      find.descendant(of: titleField, matching: find.byType(EditableText)),
    );
    final renderedTitle = editableText.controller.buildTextSpan(
      context: tester.element(titleField),
      style: editableText.style,
      withComposing: false,
    );
    final highlightedTokens = renderedTitle.children!
        .whereType<TextSpan>()
        .where((span) => span.style?.backgroundColor != null)
        .map((span) => span.text)
        .toList();
    expect(
      highlightedTokens,
      containsAll(['tomorrow', 'p1', '#product_launch']),
    );
  });

  testWidgets('highlights detected shortcuts and shows live badges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final project = await taskRepository.createProject(name: 'product launch');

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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kanban'));
    await tester.pumpAndSettle();
    final defaultSection = taskRepository.projectSections.first;
    await tester.tap(
      find.byKey(Key('project-section-create-task-${defaultSection.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Shortcuts:'), findsNothing);
    expect(find.text('Today'), findsNothing);

    await tester.enterText(
      find.byType(TextField).first,
      'Ship release today p1 #product_launch',
    );
    await tester.pump();

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('product launch'), findsWidgets);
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

  testWidgets('sidebar plus opens task quick capture', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var requests = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: MainShell(
          taskRepository: _MemoryTaskStore(),
          sessionCoordinator: _coordinator(_MemorySessionStore()),
          onQuickCaptureRequested: () async {
            requests++;
          },
        ),
      ),
    );
    final createTaskButton = find.byKey(const Key('sidebar-create-task'));
    await _pumpUntil(tester, createTaskButton);

    expect(
      find.ancestor(
        of: createTaskButton,
        matching: find.byType(NavigationRail),
      ),
      findsOneWidget,
    );
    await tester.tap(createTaskButton);
    await tester.pumpAndSettle();

    expect(requests, 1);
  });

  testWidgets(
    'saves Pomodoro settings and waits for the user to start next phase',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore()
        ..tasks.add(
          const TaskRecord(
            id: '1',
            title: 'Focus task',
            statusId: 'status-1',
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
              section: TaskWorkspaceSection.pomodoro,
            ),
          ),
        ),
      );
      final taskSelector = find.byKey(const Key('pomodoro-task-selector'));
      await _pumpUntil(tester, taskSelector);
      await tester.pumpAndSettle();
      await tester.tap(taskSelector);
      await tester.pumpAndSettle();
      await _pumpUntil(tester, find.text('Focus task'));
      await tester.tap(find.text('Focus task').last);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('pomodoro-settings-expansion')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pomodoro-settings-expansion')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('pomodoro-work-minutes')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-work-minutes')),
        '1',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('pomodoro-short-break-minutes')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-short-break-minutes')),
        '2',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('pomodoro-long-break-minutes')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-long-break-minutes')),
        '10',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('pomodoro-long-break-interval')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.enterText(
        find.byKey(const Key('pomodoro-long-break-interval')),
        '3',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('save-pomodoro-settings')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.byKey(const Key('save-pomodoro-settings')));
      await tester.pumpAndSettle();
      expect(settingsStore.settings.workDurationSeconds, 60);
      expect(settingsStore.settings.shortBreakDurationSeconds, 120);
      expect(settingsStore.settings.longBreakDurationSeconds, 600);
      expect(settingsStore.settings.longBreakInterval, 3);

      await tester.scrollUntilVisible(
        find.byKey(const Key('session-mode-dropdown')),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.byKey(const Key('session-mode-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pomodoro work').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Start session'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.text('Start session'));
      await _pumpUntil(tester, find.text('Pause'));
      expect(sessionRepository.activeSession?.targetSeconds, 60);

      sessionRepository.elapse(const Duration(minutes: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(sessionRepository.activeSession, isNull);
      expect(
        sessionRepository.getSessions('1').single.status,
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

  testWidgets(
    'confirms Pomodoro task switching and requires explicit session discard',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      TaskRecord task(int id, String title) => TaskRecord(
        id: id.toString(),
        title: title,
        statusId: 'status-1',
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
              section: TaskWorkspaceSection.pomodoro,
            ),
          ),
        ),
      );
      final taskSelector = find.byKey(const Key('pomodoro-task-selector'));
      await _pumpUntil(tester, taskSelector);
      await tester.pumpAndSettle();
      await tester.tap(taskSelector);
      await tester.pumpAndSettle();
      await _pumpUntil(tester, find.text('First task'));
      await tester.tap(find.text('First task').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Start session'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.text('Start session'));
      await _pumpUntil(tester, find.text('Pause'));
      await tester.tap(find.text('Pause'));
      await _pumpUntil(tester, find.text('Resume'));

      await tester.tap(taskSelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second task').last);
      await tester.pumpAndSettle();
      expect(sessionRepository.activeSession?.status, SessionStatus.paused);
      expect(sessionRepository.activeSession?.taskId, '1');
      await tester.scrollUntilVisible(
        find.text('Start for this task'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      expect(
        find.text('Start for this task'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join(' | '),
      );
      await tester.tap(find.text('Start for this task'));
      await tester.pumpAndSettle();
      expect(find.text('Start a session for another task?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(sessionRepository.getSessions('1'), hasLength(1));
      expect(
        sessionRepository.getSessions('1').single.status,
        SessionStatus.paused,
      );
      expect(sessionRepository.getSessions('2'), isEmpty);

      await tester.scrollUntilVisible(
        find.text('Start for this task'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.text('Start for this task'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start session').last);
      await _pumpUntil(tester, find.text('Pause'));
      expect(sessionRepository.getSessions('2'), hasLength(1));

      await tester.scrollUntilVisible(
        find.text('Discard'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this session?'), findsOneWidget);
      await tester.tap(find.text('Keep session'));
      await tester.pumpAndSettle();
      expect(sessionRepository.getSessions('2'), hasLength(1));

      await tester.scrollUntilVisible(
        find.text('Discard'),
        100,
        scrollable: _pomodoroScrollable(),
      );
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard').last);
      await _pumpUntil(tester, find.text('Resume'));
      expect(sessionRepository.getSessions('2'), isEmpty);
      expect(
        sessionRepository.getSessions('1').single.status,
        SessionStatus.paused,
      );
    },
  );

  testWidgets('task details open in a compact popup and save notes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Sketch next sprint');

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
    await _pumpUntil(tester, find.text('Sketch next sprint'));

    expect(find.byKey(const Key('compact-workspace-switcher')), findsNothing);
    expect(find.byKey(const Key('task-details-dialog')), findsNothing);

    await tester.tap(find.text('Sketch next sprint').first);
    await _pumpUntil(tester, find.byKey(const Key('task-details-dialog')));
    expect(find.text('Sketch next sprint'), findsWidgets);
    expect(find.byKey(const Key('task-title-field')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );

    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      'Saved when closing task details',
    );
    await tester.tap(find.byKey(const Key('task-details-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-details-dialog')), findsNothing);
    expect(
      (await taskRepository.getTask(task.id))!.note,
      'Saved when closing task details',
    );
  });

  testWidgets('task details popup remains usable with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: '1',
          title: 'Scaled details task',
          statusId: 'status-1',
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

    expect(find.byKey(const Key('compact-workspace-switcher')), findsNothing);
    expect(find.byKey(const Key('task-details-dialog')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    expect(find.byKey(const Key('task-note-field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('task editor groups properties above its notes canvas', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.add(
        const TaskRecord(
          id: '1',
          title: 'Review launch plan',
          statusId: 'status-1',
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
    final propertiesPanel = find.byKey(const Key('task-properties-panel'));
    expect(propertiesPanel, findsOneWidget);
    expect(
      find.descendant(
        of: propertiesPanel,
        matching: find.byKey(const Key('task-status-dropdown')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: propertiesPanel,
        matching: find.byKey(const Key('task-priority-dropdown')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('task-note-canvas')), findsOneWidget);

    await tester.tap(find.text('Properties'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-status-dropdown')), findsNothing);
    expect(find.byKey(const Key('task-note-field')), findsOneWidget);
    await tester.tap(find.text('Properties'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-status-dropdown')), findsOneWidget);

    await tester.tap(find.byKey(const Key('task-actions-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Archive task'), findsOneWidget);
    expect(find.text('Delete permanently'), findsOneWidget);
  });

  testWidgets('permanently deletes a completed task from its details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final completedTask = await taskRepository.createTask(
      title: 'Remove completed task',
    );
    await taskRepository.updateTask(completedTask.id, statusId: 'status-3');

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
    await _pumpUntil(tester, find.text('Remove completed task'));
    await tester.tap(find.text('Remove completed task').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-actions-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-delete-confirm')));
    await _pumpUntil(tester, find.textContaining('No inbox tasks yet'));
    await tester.pumpAndSettle();

    expect(await taskRepository.getTask(completedTask.id), isNull);
    expect(find.byKey(const Key('task-details-dialog')), findsNothing);
  });

  testWidgets('deletes a task from its list actions menu', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final task = await taskRepository.createTask(title: 'Delete list task');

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
    await _pumpUntil(tester, find.text('Delete list task'));
    await tester.tap(find.byKey(Key('task-actions-menu-${task.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('task-delete-action-${task.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Delete task permanently?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('task-delete-confirm')));
    await _pumpUntil(tester, find.textContaining('No inbox tasks yet'));

    expect(await taskRepository.getTask(task.id), isNull);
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
          id: '1',
          title: 'Existing task',
          statusId: 'status-1',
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
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    await tester.enterText(
      find.byKey(const Key('task-note-field')),
      'Unsaved note',
    );
    FocusManager.instance.primaryFocus?.unfocus();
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
          id: '1',
          title: 'Organize task',
          statusId: 'status-1',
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
    await tester.tap(find.byKey(const Key('task-tags-field')));
    await tester.enterText(
      find.byKey(const Key('task-tags-field')),
      'Work, UI',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final partiallySavedTask = taskRepository.tasks.single;
    expect(partiallySavedTask.projectName, 'Launch');
    expect(partiallySavedTask.tags, isEmpty);

    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    await tester.tap(find.byKey(const Key('task-note-field')));
    await tester.pumpAndSettle();
    final savedTask = taskRepository.tasks.single;
    expect(savedTask.projectName, 'Launch');
    expect(savedTask.tags, ['Work', 'UI']);
    expect(find.byKey(const Key('save-task-title-button')), findsNothing);
    expect(find.byKey(const Key('save-task-metadata-button')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-due-date-button')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    expect(find.byKey(const Key('task-due-date-button')), findsOneWidget);
    expect(find.byKey(const Key('task-reminder-button')), findsOneWidget);
  });

  testWidgets('shows section tasks without optional task-list filters', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        TaskRecord(
          id: '1',
          title: 'Due today',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          dueDate: today,
          projectName: 'Project A',
          tags: const ['Design'],
        ),
        TaskRecord(
          id: '2',
          title: 'Due upcoming',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          dueDate: today.add(const Duration(days: 1)),
          projectName: 'Project B',
          tags: const ['Release'],
        ),
        TaskRecord(
          id: '3',
          title: 'Overdue task',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          dueDate: today.subtract(const Duration(days: 1)),
          projectName: 'Project A',
          tags: const ['Design'],
        ),
        TaskRecord(
          id: '4',
          title: 'Low priority task',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.low,
          note: '',
          isArchived: false,
          projectName: 'Project C',
          tags: const ['Personal'],
        ),
      ]);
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
    await _pumpUntil(tester, find.text('Due upcoming'));
    expect(find.text('Filters'), findsNothing);
    expect(find.byKey(const Key('task-date-filter')), findsNothing);
    expect(find.byKey(const Key('task-project-filter')), findsNothing);
    expect(find.byKey(const Key('task-tag-filter')), findsNothing);
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Due upcoming'), findsOneWidget);
    expect(find.text('Overdue task'), findsOneWidget);
    expect(find.text('Low priority task'), findsNothing);
  });

  testWidgets('remembers the selected view independently for each project', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore();
    final kanbanProject = await taskRepository.createProject(name: 'Kanban');
    final listProject = await taskRepository.createProject(name: 'List');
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

    final kanbanProjectTile = find.byKey(
      Key('project-open-${kanbanProject.id}'),
    );
    await _pumpUntil(tester, kanbanProjectTile);
    await tester.tap(kanbanProjectTile);
    await _pumpUntil(tester, find.text('Project workspace'));
    final viewSelector = find.byType(SegmentedButton<ProjectViewMode>);
    Set<ProjectViewMode> selectedView() =>
        tester.widget<SegmentedButton<ProjectViewMode>>(viewSelector).selected;

    expect(selectedView(), {ProjectViewMode.list});
    await tester.tap(
      find.descendant(of: viewSelector, matching: find.text('Kanban')),
    );
    await tester.pumpAndSettle();
    expect(selectedView(), {ProjectViewMode.kanban});

    await tester.tap(find.byKey(const Key('projects-back-button')));
    await _pumpUntil(tester, find.byKey(Key('project-open-${listProject.id}')));
    await tester.tap(find.byKey(Key('project-open-${listProject.id}')));
    await _pumpUntil(tester, find.text('Project workspace'));
    expect(selectedView(), {ProjectViewMode.list});

    await tester.tap(find.byKey(const Key('projects-back-button')));
    await _pumpUntil(tester, kanbanProjectTile);
    await tester.tap(kanbanProjectTile);
    await _pumpUntil(tester, find.text('Project workspace'));
    expect(selectedView(), {ProjectViewMode.kanban});
    expect(
      taskRepository.projects
          .singleWhere((project) => project.id == kanbanProject.id)
          .viewMode,
      ProjectViewMode.kanban,
    );
  });

  testWidgets('Inbox empty state offers inline task creation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        const TaskRecord(
          id: '1',
          title: 'Completed task',
          statusId: 'status-3',
          statusName: 'Done',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          projectName: 'Completed project',
        ),
        const TaskRecord(
          id: '2',
          title: 'Project task',
          statusId: 'status-1',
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
    await _pumpUntil(
      tester,
      find.text('No inbox tasks yet. Add one below or use the + button.'),
    );

    expect(find.text('Completed task'), findsNothing);
    expect(find.text('Project task'), findsNothing);
    expect(find.byKey(const Key('inbox-empty-create-task')), findsNothing);
    expect(find.text('Create task'), findsNothing);
    expect(find.text('Add task'), findsOneWidget);
    expect(taskRepository.tasks, hasLength(2));
  });

  testWidgets(
    'completes tasks from the list and moves them below active work',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final platformCalls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final taskRepository = _MemoryTaskStore()
        ..tasks.addAll([
          const TaskRecord(
            id: '1',
            title: 'Finish first',
            statusId: 'status-1',
            statusName: 'To do',
            priority: TaskPriority.high,
            note: '',
            isArchived: false,
          ),
          const TaskRecord(
            id: '2',
            title: 'Keep working',
            statusId: 'status-1',
            statusName: 'To do',
            priority: TaskPriority.low,
            note: '',
            isArchived: false,
          ),
          const TaskRecord(
            id: '3',
            title: 'Medium priority work',
            statusId: 'status-1',
            statusName: 'To do',
            priority: TaskPriority.medium,
            note: '',
            isArchived: false,
          ),
          const TaskRecord(
            id: '4',
            title: 'No priority work',
            statusId: 'status-1',
            statusName: 'To do',
            priority: TaskPriority.none,
            note: '',
            isArchived: false,
          ),
        ]);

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
      final completionCheckbox = find.byKey(const Key('task-completion-1'));
      final completionAnimation = find.byKey(
        const Key('task-completion-animation-1'),
      );
      await _pumpUntil(tester, completionCheckbox);
      final renderedCardDecoration = find
          .descendant(
            of: completionAnimation,
            matching: find.byType(DecoratedBox),
          )
          .first;
      Color? renderedCardColor() =>
          (tester.widget<DecoratedBox>(renderedCardDecoration).decoration
                  as BoxDecoration)
              .color;
      final initialCardColor = renderedCardColor();
      Color priorityColor(int taskId) =>
          (tester
                      .widget<Container>(
                        find.byKey(Key('task-priority-$taskId')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;

      expect(priorityColor(1), const Color(0xFFD97706));
      expect(priorityColor(2), const Color(0xFF2E7D32));
      expect(priorityColor(3), const Color(0xFFF9A825));
      expect(priorityColor(4), const Color(0xFF9E9E9E));

      await tester.tap(completionCheckbox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(taskRepository.tasks.first.statusName, 'Done');
      expect(tester.widget<Checkbox>(completionCheckbox).value, isTrue);
      final transitioningCardColor = renderedCardColor();
      final completedCardColor =
          (tester.widget<AnimatedContainer>(completionAnimation).decoration!
                  as BoxDecoration)
              .color;
      expect(transitioningCardColor, isNot(initialCardColor));
      expect(transitioningCardColor, isNot(completedCardColor));
      expect(
        tester.getTopLeft(find.text('Finish first').first).dy,
        greaterThan(tester.getTopLeft(find.text('Keep working').first).dy),
      );
      expect(
        platformCalls.any(
          (call) =>
              call.method == 'SystemSound.play' &&
              call.arguments == SystemSoundType.alert.toString(),
        ),
        isTrue,
      );

      await tester.tap(completionCheckbox);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(taskRepository.tasks.first.statusName, 'To do');
      expect(tester.widget<Checkbox>(completionCheckbox).value, isFalse);
      expect(
        platformCalls.where((call) => call.method == 'SystemSound.play'),
        hasLength(1),
      );
    },
  );

  testWidgets('groups project tasks under project headings', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        const TaskRecord(
          id: '1',
          title: 'Beta work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          projectName: 'Beta',
        ),
        const TaskRecord(
          id: '2',
          title: 'Alpha work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
          projectName: 'Alpha',
        ),
      ]);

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
    await _pumpUntil(tester, find.text('Project · Alpha'));

    expect(find.text('Project · Alpha'), findsOneWidget);
    expect(find.text('Project · Beta'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Project · Alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Project · Beta')).dy),
    );
  });

  testWidgets(
    'standalone Pomodoro defaults to no task and supports selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final taskRepository = _MemoryTaskStore()
        ..tasks.add(
          const TaskRecord(
            id: '1',
            title: 'Pomodoro target',
            statusId: 'status-1',
            statusName: 'To do',
            priority: TaskPriority.medium,
            note: '',
            isArchived: false,
          ),
        );
      final sessionRepository = _MemorySessionStore();
      final sessionCoordinator = _coordinator(sessionRepository);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskWorkspace(
              taskRepository: taskRepository,
              sessionCoordinator: sessionCoordinator,
              section: TaskWorkspaceSection.pomodoro,
            ),
          ),
        ),
      );
      final taskSelector = find.byKey(const Key('pomodoro-task-selector'));
      await _pumpUntil(tester, taskSelector);

      expect(
        tester
            .widget<DropdownButtonFormField<String?>>(taskSelector)
            .initialValue,
        isNull,
      );
      expect(
        tester
            .widget<DropdownButton<SessionMode>>(
              find.byKey(const Key('session-mode-dropdown')),
            )
            .items!
            .map((item) => item.value),
        [
          SessionMode.pomodoroWork,
          SessionMode.shortBreak,
          SessionMode.longBreak,
        ],
      );

      await tester.tap(find.text('Start session'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(sessionRepository.activeSession?.taskId, isNull);

      await tester.tap(taskSelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pomodoro target').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start for this task'));
      await tester.pumpAndSettle();
      expect(find.text('Start a session for another task?'), findsOneWidget);
      await tester.tap(find.text('Start session').last);
      await tester.pumpAndSettle();

      expect(sessionRepository.activeSession?.taskId, '1');
      await sessionCoordinator.dispose();
    },
  );

  testWidgets('sidebar opens Inbox and routes to task sections', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateTime.now();
    final taskRepository = _MemoryTaskStore()
      ..tasks.addAll([
        TaskRecord(
          id: '1',
          title: 'High priority work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.high,
          note: '',
          isArchived: false,
        ),
        TaskRecord(
          id: '2',
          title: 'Undated inbox work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
        TaskRecord(
          id: '3',
          title: 'Project work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.low,
          note: '',
          isArchived: false,
          projectName: 'Launch',
        ),
        TaskRecord(
          id: '4',
          title: 'Due today work',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          dueDate: DateTime(today.year, today.month, today.day),
        ),
        const TaskRecord(
          id: '5',
          title: 'Completed work',
          statusId: 'status-3',
          statusName: 'Done',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
        ),
      ]);
    final project = (await taskRepository.getProjects()).singleWhere(
      (item) => item.name == 'Launch',
    );
    final sessionStore = _MemorySessionStore();
    final recentSession = await sessionStore.startSession(
      taskId: '2',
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
    expect(find.text('Completed work'), findsOneWidget);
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
    await _pumpUntil(tester, find.byKey(Key('project-open-${project.id}')));
    await tester.tap(find.byKey(Key('project-open-${project.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Project work'), findsWidgets);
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
          id: '1',
          title: 'Continuity task',
          statusId: 'status-1',
          statusName: 'To do',
          priority: TaskPriority.medium,
          note: '',
          isArchived: false,
          dueDate: dueToday,
        ),
      );
    final sessionStore = _MemorySessionStore();
    await sessionStore.startSession(
      taskId: '1',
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
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );

    const note = 'Keep this note with the selected task.';
    await tester.enterText(find.byKey(const Key('task-note-field')), note);
    await tester.tap(find.byKey(const Key('task-details-close')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Today'),
      ),
    );
    await tester.pumpAndSettle();

    expect(taskRepository.tasks.single.note, note);
    expect(find.text('Continuity task'), findsWidgets);
    expect(find.byKey(const Key('task-details-dialog')), findsNothing);
    await tester.tap(find.text('Continuity task').first);
    await _pumpUntil(tester, find.byKey(const Key('task-title-field')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('task-note-field')),
      100,
      scrollable: _taskDetailsScrollable(),
    );
    expect(find.byKey(const Key('task-note-field')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('task-note-field')))
          .controller
          ?.text,
      note,
    );
    final activeSession = await sessionStore.getActiveSession();
    expect(activeSession?.taskId, '1');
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

Finder _pomodoroScrollable() => find.byType(Scrollable).first;

class _MemoryTaskStore implements TaskStore {
  _MemoryTaskStore({this.failReads = false, this.failWrites = false});

  final bool failReads;
  final bool failWrites;
  final statuses = const [
    TaskStatus(id: 'status-1', name: 'To do', sortOrder: 0),
    TaskStatus(id: 'status-2', name: 'In progress', sortOrder: 1),
    TaskStatus(id: 'status-3', name: 'Done', sortOrder: 2),
  ];
  final tasks = <TaskRecord>[];
  final projects = <ProjectRecord>[];
  final projectSections = <ProjectSectionRecord>[];
  var _nextId = 1;
  var _nextProjectId = 1;
  var _nextProjectSectionId = 1;

  @override
  Future<void> refresh() async {}

  @override
  Future<List<ProjectRecord>> getProjects() async {
    for (var index = 0; index < tasks.length; index++) {
      final task = tasks[index];
      if (task.projectId == null && task.projectName != null) {
        final project = _projectForName(task.projectName!);
        final section = _sectionsFor(project.id).first;
        tasks[index] = TaskRecord(
          id: task.id,
          title: task.title,
          statusId: task.statusId,
          statusName: task.statusName,
          priority: task.priority,
          note: task.note,
          isArchived: task.isArchived,
          dueDate: task.dueDate,
          reminderAt: task.reminderAt,
          projectId: project.id,
          projectName: project.name,
          projectSectionId: section.id,
          projectSectionName: section.name,
          tags: task.tags,
        );
      }
    }
    return List.unmodifiable(projects);
  }

  @override
  Future<ProjectRecord> createProject({required String name}) async =>
      _projectForName(name.trim(), createIfMissing: true);

  @override
  Future<void> updateProjectView(
    String projectId, {
    required ProjectViewMode viewMode,
  }) async {
    _throwWriteError();
    final index = projects.indexWhere((project) => project.id == projectId);
    if (index < 0) {
      throw StateError('The selected project no longer exists.');
    }
    final project = projects[index];
    projects[index] = ProjectRecord(
      id: project.id,
      name: project.name,
      viewMode: viewMode,
    );
  }

  @override
  Future<void> deleteProject(String projectId) async {
    _throwWriteError();
    final project = projects.where((item) => item.id == projectId).firstOrNull;
    if (project == null) {
      throw StateError('The selected project no longer exists.');
    }
    projects.removeWhere((item) => item.id == projectId);
    projectSections.removeWhere((section) => section.projectId == projectId);
    for (var index = 0; index < tasks.length; index++) {
      final task = tasks[index];
      if (task.projectId == projectId) {
        tasks[index] = TaskRecord(
          id: task.id,
          title: task.title,
          statusId: task.statusId,
          statusName: task.statusName,
          priority: task.priority,
          note: task.note,
          isArchived: task.isArchived,
          dueDate: task.dueDate,
          reminderAt: task.reminderAt,
          tags: task.tags,
        );
      }
    }
  }

  @override
  Future<List<ProjectSectionRecord>> getProjectSections(
    String projectId,
  ) async => _sectionsFor(projectId);

  @override
  Future<ProjectSectionRecord> createProjectSection({
    required String projectId,
    required String name,
  }) async {
    final trimmedName = name.trim();
    if (projectSections.any(
      (section) =>
          section.projectId == projectId &&
          section.name.toLowerCase() == trimmedName.toLowerCase(),
    )) {
      throw StateError('A section with this name already exists.');
    }
    final sections = _sectionsFor(projectId);
    final section = ProjectSectionRecord(
      id: 'section-${_nextProjectSectionId++}',
      projectId: projectId,
      name: trimmedName,
      sortOrder: sections.length,
    );
    projectSections.add(section);
    return section;
  }

  @override
  Future<void> updateProjectSection(
    String sectionId, {
    required String name,
  }) async {
    _throwWriteError();
    final index = projectSections.indexWhere(
      (section) => section.id == sectionId,
    );
    if (index < 0) {
      throw StateError('The selected project section no longer exists.');
    }
    final section = projectSections[index];
    final normalizedName = name.trim();
    if (projectSections.any(
      (candidate) =>
          candidate.projectId == section.projectId &&
          candidate.id != sectionId &&
          candidate.name.toLowerCase() == normalizedName.toLowerCase(),
    )) {
      throw StateError('A section with this name already exists.');
    }
    projectSections[index] = ProjectSectionRecord(
      id: section.id,
      projectId: section.projectId,
      name: normalizedName,
      sortOrder: section.sortOrder,
    );
    for (var taskIndex = 0; taskIndex < tasks.length; taskIndex++) {
      final task = tasks[taskIndex];
      if (task.projectSectionId == sectionId) {
        tasks[taskIndex] = TaskRecord(
          id: task.id,
          title: task.title,
          statusId: task.statusId,
          statusName: task.statusName,
          priority: task.priority,
          note: task.note,
          isArchived: task.isArchived,
          dueDate: task.dueDate,
          reminderAt: task.reminderAt,
          projectId: task.projectId,
          projectName: task.projectName,
          projectSectionId: sectionId,
          projectSectionName: normalizedName,
          tags: task.tags,
        );
      }
    }
  }

  @override
  Future<void> deleteProjectSection(
    String sectionId, {
    String? moveTasksToSectionId,
  }) async {
    _throwWriteError();
    final section = projectSections
        .where((candidate) => candidate.id == sectionId)
        .firstOrNull;
    if (section == null) {
      throw StateError('The selected project section no longer exists.');
    }
    final destination = moveTasksToSectionId == null
        ? null
        : projectSections
              .where(
                (candidate) =>
                    candidate.id == moveTasksToSectionId &&
                    candidate.projectId == section.projectId,
              )
              .firstOrNull;
    if (moveTasksToSectionId != null && destination == null) {
      throw ArgumentError(
        'Tasks can only be moved to another section in this project.',
      );
    }
    final assignedTasks = tasks
        .where((task) => task.projectSectionId == sectionId)
        .toList(growable: false);
    if (assignedTasks.isNotEmpty && destination == null) {
      throw StateError('Move this section’s tasks before deleting it.');
    }
    if (destination != null) {
      for (var index = 0; index < tasks.length; index++) {
        final task = tasks[index];
        if (task.projectSectionId == sectionId) {
          tasks[index] = TaskRecord(
            id: task.id,
            title: task.title,
            statusId: task.statusId,
            statusName: task.statusName,
            priority: task.priority,
            note: task.note,
            isArchived: task.isArchived,
            dueDate: task.dueDate,
            reminderAt: task.reminderAt,
            projectId: task.projectId,
            projectName: task.projectName,
            projectSectionId: destination.id,
            projectSectionName: destination.name,
            tags: task.tags,
          );
        }
      }
    }
    projectSections.removeWhere((candidate) => candidate.id == sectionId);
  }

  ProjectRecord _projectForName(String name, {bool createIfMissing = true}) {
    final normalizedName = name.trim();
    for (final project in projects) {
      if (project.name.toLowerCase() == normalizedName.toLowerCase()) {
        return project;
      }
    }
    if (!createIfMissing) {
      throw StateError('The selected project does not exist.');
    }
    final project = ProjectRecord(
      id: 'project-${_nextProjectId++}',
      name: normalizedName,
    );
    projects.add(project);
    for (final sectionName in ['To do', 'In progress', 'Done']) {
      projectSections.add(
        ProjectSectionRecord(
          id: 'section-${_nextProjectSectionId++}',
          projectId: project.id,
          name: sectionName,
          sortOrder: projectSections
              .where((section) => section.projectId == project.id)
              .length,
        ),
      );
    }
    return project;
  }

  List<ProjectSectionRecord> _sectionsFor(String projectId) => projectSections
      .where((section) => section.projectId == projectId)
      .toList(growable: false);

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
  Future<TaskRecord?> getTask(String taskId) async => _findTask(taskId);

  @override
  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    String? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
    String? projectId,
    String? projectSectionId,
  }) async {
    _throwWriteError();
    final status = statuses.firstWhere(
      (item) => item.id == (statusId ?? statuses.first.id),
    );
    final project = projectId != null
        ? projects.firstWhere((item) => item.id == projectId)
        : projectName == null
        ? null
        : _projectForName(projectName);
    if (projectSectionId != null && project == null) {
      throw ArgumentError('A project section requires a project.');
    }
    final section = project == null
        ? null
        : projectSectionId == null
        ? _sectionsFor(project.id).first
        : _sectionsFor(project.id)
              .firstWhere((item) => item.id == projectSectionId);
    final task = TaskRecord(
      id: 'task-${_nextId++}',
      title: title.trim(),
      statusId: status.id,
      statusName: status.name,
      priority: priority,
      note: note,
      isArchived: false,
      dueDate: dueDate == null
          ? null
          : DateTime(dueDate.year, dueDate.month, dueDate.day),
      projectId: project?.id,
      projectName: project?.name,
      projectSectionId: section?.id,
      projectSectionName: section?.name,
    );
    tasks.add(task);
    return task;
  }

  @override
  Future<void> updateTask(
    String taskId, {
    String? title,
    String? statusId,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    String? projectName,
    bool clearProject = false,
    String? projectSectionId,
    List<String>? tags,
  }) async {
    _throwWriteError();
    final taskIndex = tasks.indexWhere((item) => item.id == taskId);
    if (taskIndex < 0) {
      throw TaskNotFoundException(taskId);
    }
    final previous = tasks[taskIndex];
    final project = projectName != null
        ? _projectForName(projectName)
        : clearProject
        ? null
        : previous.projectId == null
        ? null
        : projects.firstWhere((item) => item.id == previous.projectId);
    if (projectSectionId != null && project == null) {
      throw ArgumentError('A project section requires a project.');
    }
    final section = project == null
        ? null
        : projectSectionId == null
        ? project.id == previous.projectId
              ? _sectionsFor(project.id)
                    .firstWhere((item) => item.id == previous.projectSectionId)
              : _sectionsFor(project.id).first
        : _sectionsFor(project.id)
              .firstWhere((item) => item.id == projectSectionId);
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
      projectId: project?.id,
      projectName: project?.name,
      projectSectionId: section?.id,
      projectSectionName: section?.name,
      tags: tags == null ? previous.tags : normalizedTags.values.toList(),
    );
  }

  @override
  Future<void> saveNote(String taskId, String markdown) async {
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
      projectId: previous.projectId,
      projectName: previous.projectName,
      projectSectionId: previous.projectSectionId,
      projectSectionName: previous.projectSectionName,
      tags: previous.tags,
    );
  }

  @override
  Future<void> setArchived(String taskId, {required bool archived}) async {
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
      projectId: task.projectId,
      projectName: task.projectName,
      projectSectionId: task.projectSectionId,
      projectSectionName: task.projectSectionName,
      tags: task.tags,
    );
  }

  @override
  Future<void> deleteTask(String taskId) async {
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

  TaskRecord? _findTask(String taskId) {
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

  void setNow(DateTime now) => _now = now;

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

  List<SessionRecord> getSessions(String taskId) => _sessions
      .where((session) => session.taskId == taskId)
      .toList(growable: false);

  @override
  Future<SessionRecord?> getActiveSession() async => activeSession;

  @override
  Future<List<SessionRecord>> getSessionsForTask(String taskId) async =>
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
    required String? taskId,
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
