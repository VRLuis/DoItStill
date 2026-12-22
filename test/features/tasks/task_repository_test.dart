import 'dart:io';

import 'package:do_right_now/features/persistence/local_database.dart';
import 'package:do_right_now/features/sessions/session_repository.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase localDatabase;
  late Database database;
  late TaskRepository tasks;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_tasks_test_',
    );
    localDatabase = LocalDatabase(supportDirectory: temporaryDirectory);
    database = await localDatabase.open();
    tasks = TaskRepository(localDatabase: localDatabase, database: database);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'creates, edits, selects, and persists task notes and metadata',
    () async {
      final statuses = await tasks.getStatuses();
      final task = await tasks.createTask(
        title: '  Write the report  ',
        priority: TaskPriority.high,
      );

      expect(task.title, 'Write the report');
      expect(task.statusName, 'To do');
      expect(task.priority, TaskPriority.high);
      expect(task.note, isEmpty);

      await tasks.updateTask(
        task.id,
        title: 'Finish the report',
        statusId: statuses[1].id,
        priority: TaskPriority.medium,
      );
      await tasks.saveNote(task.id, '**Key findings**\n\n- Review data');

      final updatedTask = await tasks.getTask(task.id);
      expect(updatedTask?.title, 'Finish the report');
      expect(updatedTask?.statusName, 'In progress');
      expect(updatedTask?.priority, TaskPriority.medium);
      expect(updatedTask?.note, '**Key findings**\n\n- Review data');

      await database.close();
      database = await localDatabase.open();
      tasks = TaskRepository(localDatabase: localDatabase, database: database);

      final reopenedTask = await tasks.getTask(task.id);
      expect(reopenedTask?.title, 'Finish the report');
      expect(reopenedTask?.note, '**Key findings**\n\n- Review data');
    },
  );

  test('persists due dates, reminders, projects, and multiple tags', () async {
    final task = await tasks.createTask(title: 'Plan release');
    await tasks.updateTask(
      task.id,
      dueDate: DateTime(2026, 12, 20, 18),
      reminderAt: DateTime(2026, 12, 19, 9, 30),
      projectName: '  Product launch  ',
      tags: ['Design', 'Review', 'design', '  '],
    );

    var updatedTask = (await tasks.getTask(task.id))!;
    expect(updatedTask.dueDate, DateTime(2026, 12, 20));
    expect(updatedTask.reminderAt, DateTime(2026, 12, 19, 9, 30));
    expect(updatedTask.projectName, 'Product launch');
    expect(updatedTask.tags, ['Design', 'Review']);
    expect(await database.query('projects'), hasLength(1));
    expect(await database.query('tags'), hasLength(2));

    await database.close();
    database = await localDatabase.open();
    tasks = TaskRepository(localDatabase: localDatabase, database: database);
    updatedTask = (await tasks.getTask(task.id))!;
    expect(updatedTask.dueDate, DateTime(2026, 12, 20));
    expect(updatedTask.reminderAt, DateTime(2026, 12, 19, 9, 30));
    expect(updatedTask.projectName, 'Product launch');
    expect(updatedTask.tags, ['Design', 'Review']);

    await tasks.updateTask(
      task.id,
      clearDueDate: true,
      clearReminderAt: true,
      clearProject: true,
      tags: const [],
    );
    updatedTask = (await tasks.getTask(task.id))!;
    expect(updatedTask.dueDate, isNull);
    expect(updatedTask.reminderAt, isNull);
    expect(updatedTask.projectName, isNull);
    expect(updatedTask.tags, isEmpty);
  });

  test(
    'persists projects, board sections, and task section assignments',
    () async {
      final project = await tasks.createProject(name: 'Product launch');
      final sections = await tasks.getProjectSections(project.id);

      expect(sections.map((section) => section.name), [
        'To do',
        'In progress',
        'Done',
      ]);
      final reviewSection = await tasks.createProjectSection(
        projectId: project.id,
        name: 'Review',
      );
      final task = await tasks.createTask(
        title: 'Review launch plan',
        projectId: project.id,
        projectSectionId: reviewSection.id,
      );

      expect(task.projectName, project.name);
      expect(task.projectId, project.id);
      expect(task.projectSectionId, reviewSection.id);
      expect(task.projectSectionName, 'Review');
      expect((await tasks.getProjects()).map((project) => project.name), [
        'Product launch',
      ]);

      await tasks.updateTask(task.id, projectSectionId: sections[1].id);
      final movedTask = (await tasks.getTask(task.id))!;
      expect(movedTask.projectSectionId, sections[1].id);
      expect(movedTask.projectSectionName, 'In progress');

      final anotherProject = await tasks.createProject(name: 'Another project');
      final anotherProjectSection = (await tasks.getProjectSections(
        anotherProject.id,
      )).first;
      await expectLater(
        tasks.updateTask(task.id, projectSectionId: anotherProjectSection.id),
        throwsArgumentError,
      );
      expect((await tasks.getTask(task.id))?.projectSectionId, sections[1].id);
    },
  );

  test(
    'remembers each project workspace view after reopening the database',
    () async {
      final kanbanProject = await tasks.createProject(name: 'Board project');
      final listProject = await tasks.createProject(name: 'List project');
      await tasks.updateProjectView(
        kanbanProject.id,
        viewMode: ProjectViewMode.kanban,
      );

      await database.close();
      database = await localDatabase.open();
      tasks = TaskRepository(localDatabase: localDatabase, database: database);

      final reopenedProjects = await tasks.getProjects();
      expect(
        reopenedProjects
            .singleWhere((project) => project.id == kanbanProject.id)
            .viewMode,
        ProjectViewMode.kanban,
      );
      expect(
        reopenedProjects
            .singleWhere((project) => project.id == listProject.id)
            .viewMode,
        ProjectViewMode.list,
      );
    },
  );

  test('renames and deletes sections after reassigning their tasks', () async {
    final project = await tasks.createProject(name: 'Section management');
    final sections = await tasks.getProjectSections(project.id);
    final reviewSection = await tasks.createProjectSection(
      projectId: project.id,
      name: 'Review',
    );
    final task = await tasks.createTask(
      title: 'Review the plan',
      projectId: project.id,
      projectSectionId: reviewSection.id,
    );

    await tasks.updateProjectSection(reviewSection.id, name: 'Planning');
    expect((await tasks.getTask(task.id))?.projectSectionName, 'Planning');
    await expectLater(
      tasks.updateProjectSection(reviewSection.id, name: sections.first.name),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      tasks.deleteProjectSection(reviewSection.id),
      throwsA(isA<StateError>()),
    );

    final anotherProject = await tasks.createProject(name: 'Other project');
    final otherProjectSection = (await tasks.getProjectSections(
      anotherProject.id,
    )).first;
    await expectLater(
      tasks.deleteProjectSection(
        reviewSection.id,
        moveTasksToSectionId: otherProjectSection.id,
      ),
      throwsArgumentError,
    );
    expect((await tasks.getTask(task.id))?.projectSectionId, reviewSection.id);

    await tasks.deleteProjectSection(
      reviewSection.id,
      moveTasksToSectionId: sections.first.id,
    );
    final movedTask = (await tasks.getTask(task.id))!;
    expect(movedTask.projectSectionId, sections.first.id);
    expect(movedTask.projectSectionName, sections.first.name);
    expect(
      (await tasks.getProjectSections(project.id)).map((section) => section.id),
      isNot(contains(reviewSection.id)),
    );
  });

  test(
    'deleting a project keeps its tasks and session history in Inbox',
    () async {
      final project = await tasks.createProject(name: 'Keep the work');
      final section = (await tasks.getProjectSections(project.id)).first;
      final task = await tasks.createTask(
        title: 'Preserve this task',
        note: 'Keep my notes.',
        projectId: project.id,
        projectSectionId: section.id,
      );
      final sessions = SessionRepository(
        localDatabase: localDatabase,
        database: database,
      );
      await sessions.startSession(
        taskId: task.id,
        taskTitle: task.title,
        mode: SessionMode.stopwatch,
      );

      await tasks.deleteProject(project.id);

      final preservedTask = (await tasks.getTask(task.id))!;
      expect(preservedTask.projectId, isNull);
      expect(preservedTask.projectName, isNull);
      expect(preservedTask.projectSectionId, isNull);
      expect(preservedTask.note, 'Keep my notes.');
      expect(await tasks.getProjectSections(project.id), isEmpty);
      expect(
        (await tasks.getProjects()).map((item) => item.id),
        isNot(contains(project.id)),
      );
      expect(
        (await sessions.getSessionsForTask(task.id)).single.taskTitle,
        task.title,
      );
    },
  );

  test('sorts completed tasks after active tasks', () async {
    final statuses = await tasks.getStatuses();
    final completed = await tasks.createTask(
      title: 'Completed first',
      priority: TaskPriority.high,
    );
    await tasks.createTask(title: 'Active task', priority: TaskPriority.low);
    await tasks.updateTask(completed.id, statusId: statuses.last.id);

    expect((await tasks.getTasks()).map((task) => task.title), [
      'Active task',
      'Completed first',
    ]);
  });

  test('supports a zero-priority task', () async {
    final noPriority = TaskPriority.values.last;
    final task = await tasks.createTask(
      title: 'Unprioritized task',
      priority: noPriority,
    );

    expect(noPriority.databaseValue, 'none');
    expect(task.priority, noPriority);
    expect((await database.query('tasks')).single['priority'], 'none');
  });

  test('creates task with due date, priority, and project metadata', () async {
    final task = await tasks.createTask(
      title: 'Ship release',
      dueDate: DateTime(2026, 12, 20, 18),
      priority: TaskPriority.high,
      projectName: 'Product launch',
    );

    expect(task.title, 'Ship release');
    expect(task.dueDate, DateTime(2026, 12, 20));
    expect(task.priority, TaskPriority.high);
    expect(task.projectName, 'Product launch');
    expect(await database.query('projects'), hasLength(1));
  });

  test('creates a quick-captured task with its initial note', () async {
    final task = await tasks.createTask(
      title: 'Review the release build',
      note: 'Check the Linux package and verify startup.',
    );

    expect(task.title, 'Review the release build');
    expect(task.note, 'Check the Linux package and verify startup.');
    final note = (await database.query('notes')).single;
    expect(note['task_id'], int.parse(task.id));
    expect(note['markdown'], 'Check the Linux package and verify startup.');
  });

  test('reuses projects and tags without case-sensitive duplicates', () async {
    final firstTask = await tasks.createTask(title: 'First task');
    final secondTask = await tasks.createTask(title: 'Second task');
    await tasks.updateTask(
      firstTask.id,
      projectName: 'Planning',
      tags: ['Important'],
    );
    await tasks.updateTask(
      secondTask.id,
      projectName: 'planning',
      tags: ['important'],
    );

    expect(await database.query('projects'), hasLength(1));
    expect(await database.query('tags'), hasLength(1));
    expect((await tasks.getTask(secondTask.id))?.projectName, 'Planning');
    expect((await tasks.getTask(secondTask.id))?.tags, ['Important']);
  });

  test('orders tasks by priority and then by due date', () async {
    await tasks.createTask(
      title: 'High without date',
      priority: TaskPriority.high,
    );
    final highWithLaterDate = await tasks.createTask(
      title: 'High with later date',
      priority: TaskPriority.high,
    );
    final highWithEarlierDate = await tasks.createTask(
      title: 'High with earlier date',
      priority: TaskPriority.high,
    );
    final mediumTask = await tasks.createTask(
      title: 'Medium task',
      priority: TaskPriority.medium,
    );
    await tasks.updateTask(
      highWithLaterDate.id,
      dueDate: DateTime(2026, 12, 21),
    );
    await tasks.updateTask(
      highWithEarlierDate.id,
      dueDate: DateTime(2026, 12, 20),
    );
    await tasks.updateTask(mediumTask.id, dueDate: DateTime(2026, 12, 19));

    expect((await tasks.getTasks()).map((task) => task.title), [
      'High with earlier date',
      'High with later date',
      'High without date',
      'Medium task',
    ]);
  });

  test(
    'archives reversibly and permanent deletion removes task and note',
    () async {
      final task = await tasks.createTask(title: 'Keep my notes');
      await tasks.saveNote(task.id, 'Persistent note');

      await tasks.setArchived(task.id, archived: true);
      expect(await tasks.getTasks(), isEmpty);
      expect(
        (await tasks.getTasks(includeArchived: true)).single.isArchived,
        isTrue,
      );

      await tasks.setArchived(task.id, archived: false);
      expect((await tasks.getTask(task.id))?.note, 'Persistent note');

      await tasks.deleteTask(task.id);
      expect(await tasks.getTask(task.id), isNull);
      expect(
        await database.query(
          'notes',
          where: 'task_id = ?',
          whereArgs: [task.id],
        ),
        isEmpty,
      );
    },
  );

  test('keeps each task note associated with its own task', () async {
    final firstTask = await tasks.createTask(title: 'First task');
    final secondTask = await tasks.createTask(title: 'Second task');

    await tasks.saveNote(firstTask.id, 'First task notes');
    await tasks.saveNote(secondTask.id, 'Second task notes');

    expect((await tasks.getTask(firstTask.id))?.note, 'First task notes');
    expect((await tasks.getTask(secondTask.id))?.note, 'Second task notes');
  });

  test('wraps failed task reads and rolls back failed writes', () async {
    final task = await tasks.createTask(title: 'Stored task');
    await database.execute('''
      CREATE TRIGGER reject_task_update
      BEFORE UPDATE ON tasks
      BEGIN
        SELECT RAISE(ABORT, 'private database details');
      END
    ''');

    await expectLater(
      tasks.updateTask(task.id, title: 'Not saved'),
      throwsA(
        isA<PersistenceException>().having(
          (error) => error.operation,
          'operation',
          PersistenceOperation.writing,
        ),
      ),
    );
    expect((await tasks.getTask(task.id))?.title, 'Stored task');

    await database.close();
    await expectLater(
      tasks.getTasks(),
      throwsA(
        isA<PersistenceException>().having(
          (error) => error.operation,
          'operation',
          PersistenceOperation.reading,
        ),
      ),
    );
    database = await localDatabase.open();
  });

  test('task deletion retains its session snapshot for history', () async {
    var now = DateTime.utc(2026, 12, 14, 12);
    final task = await tasks.createTask(title: 'Session task');
    final sessions = SessionRepository(
      localDatabase: localDatabase,
      database: database,
      clock: () => now,
    );
    final session = await sessions.startSession(
      taskId: task.id,
      taskTitle: task.title,
      mode: SessionMode.stopwatch,
    );
    now = now.add(const Duration(seconds: 45));
    await sessions.finishSession(session.id);

    await tasks.deleteTask(task.id);

    final history = await sessions.getSessionsForTask(task.id);
    expect(history, hasLength(1));
    expect(history.single.taskTitle, 'Session task');
    expect(history.single.elapsedSeconds, 45);
  });
}
