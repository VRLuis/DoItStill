import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:do_right_now/features/tasks/task_workspace.dart';
import 'package:flutter/material.dart';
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
            sessionRepository: sessionRepository,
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
            sessionRepository: _MemorySessionStore(),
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
            sessionRepository: _MemorySessionStore(),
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
            sessionRepository: sessionRepository,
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
            sessionRepository: sessionRepository,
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
            sessionRepository: _MemorySessionStore(),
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
            sessionRepository: _MemorySessionStore(),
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
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
  }) async {
    _throwWriteError();
    final status = statuses.firstWhere((item) => item.id == (statusId ?? 1));
    final task = TaskRecord(
      id: _nextId++,
      title: title.trim(),
      statusId: status.id,
      statusName: status.name,
      priority: priority,
      note: '',
      isArchived: false,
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
