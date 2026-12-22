import 'dart:io';

import 'package:do_right_now/features/tasks/markdown_task_store.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory vaultDirectory;
  late MarkdownTaskStore store;
  var nextId = 0;

  setUp(() async {
    vaultDirectory = await Directory.systemTemp.createTemp(
      'do_right_now_markdown_vault_test_',
    );
    nextId = 0;
    store = _store(vaultDirectory, () => 'stable-${nextId++}');
  });

  tearDown(() async {
    if (await vaultDirectory.exists()) {
      await vaultDirectory.delete(recursive: true);
    }
  });

  test('creates, updates, archives, and deletes Markdown task files', () async {
    final statuses = await store.getStatuses();
    final task = await store.createTask(
      title: 'Review the release build',
      note: 'Initial **task note**.',
      statusId: statuses[1].id,
      priority: TaskPriority.high,
      dueDate: DateTime(2026, 12, 25, 16),
    );
    expect(task.title, 'Review the release build');
    expect(
      store.taskDocumentLocation(task.id),
      'Tasks/review-the-release-build.md',
    );
    final createdFile = File(
      p.join(vaultDirectory.path, store.taskDocumentLocation(task.id)!),
    );
    expect(
      await createdFile.readAsString(),
      startsWith('- [ ] Review the release build\nid:: ${task.id}\n'),
    );
    final reminderAt = DateTime(2026, 12, 21, 14, 30);
    await store.updateTask(
      task.id,
      reminderAt: reminderAt,
      tags: const ['release', 'Needs review', 'release'],
    );
    await store.saveNote(task.id, 'First paragraph.\n\n- [ ] Verify packages');

    final updated = (await store.getTask(task.id))!;
    expect(updated.title, 'Review the release build');
    expect(updated.statusId, statuses[1].id);
    expect(updated.statusName, statuses[1].name);
    expect(updated.priority, TaskPriority.high);
    expect(updated.note, 'First paragraph.\n\n- [ ] Verify packages');
    expect(updated.dueDate, DateTime(2026, 12, 25));
    expect(updated.reminderAt, reminderAt);
    expect(updated.tags, ['release', 'Needs review']);
    expect(await store.getTasks(), hasLength(1));

    await store.setArchived(task.id, archived: true);
    expect(await store.getTasks(), isEmpty);
    expect(
      (await store.getTasks(includeArchived: true)).single.isArchived,
      isTrue,
    );
    await store.setArchived(task.id, archived: false);

    await store.updateTask(
      task.id,
      title: 'Review the final release build',
      priority: TaskPriority.medium,
      clearDueDate: true,
      clearReminderAt: true,
    );
    final renamed = (await store.getTask(task.id))!;
    expect(renamed.title, 'Review the final release build');
    expect(
      store.taskDocumentLocation(task.id),
      'Tasks/review-the-final-release-build.md',
    );
    expect(renamed.priority, TaskPriority.medium);
    expect(renamed.dueDate, isNull);
    expect(renamed.reminderAt, isNull);
    expect(
      Directory(p.join(vaultDirectory.path, 'Tasks'))
          .listSync()
          .whereType<File>()
          .map((file) => p.basename(file.path)),
      contains('review-the-final-release-build.md'),
    );

    await store.deleteTask(task.id);
    expect(await store.getTasks(includeArchived: true), isEmpty);
    expect(store.taskDocumentLocation(task.id), isNull);
    await expectLater(
      store.deleteTask(task.id),
      throwsA(isA<TaskNotFoundException>()),
    );
  });

  test(
    'disambiguates tasks with identical titles using numeric suffixes',
    () async {
      final first = await store.createTask(title: 'Same title');
      final second = await store.createTask(title: 'Same title');

      expect(first.title, 'Same title');
      expect(second.title, 'Same title');
      expect(store.taskDocumentLocation(first.id), 'Tasks/same-title.md');
      expect(store.taskDocumentLocation(second.id), 'Tasks/same-title-2.md');
    },
  );

  test(
    'uses a numeric suffix when renaming to an existing task title',
    () async {
      final first = await store.createTask(title: 'First task');
      final second = await store.createTask(title: 'Second task');

      await store.updateTask(second.id, title: first.title);

      expect(store.taskDocumentLocation(first.id), 'Tasks/first-task.md');
      expect(store.taskDocumentLocation(second.id), 'Tasks/first-task-2.md');
      expect((await store.getTask(second.id))!.title, first.title);
    },
  );

  test('tracks task paths after an external file move and refresh', () async {
    final task = await store.createTask(title: 'Task location');
    final currentLocation = store.taskDocumentLocation(task.id)!;
    final source = File(p.join(vaultDirectory.path, currentLocation));
    final destination = File(
      p.join(vaultDirectory.path, 'Tasks', 'moved-task-file.md'),
    );

    await source.rename(destination.path);
    await store.refresh();

    expect(store.taskDocumentLocation(task.id), 'Tasks/moved-task-file.md');
  });

  test(
    'stores standalone projects, board sections, and project views',
    () async {
      final project = await store.createProject(name: 'Standalone project');
      final initialSections = await store.getProjectSections(project.id);
      expect(initialSections.map((section) => section.name), [
        'To do',
        'In progress',
        'Done',
      ]);
      expect((await store.getProjects()).single.id, project.id);

      await store.updateProjectView(
        project.id,
        viewMode: ProjectViewMode.kanban,
      );
      final section = await store.createProjectSection(
        projectId: project.id,
        name: 'Blocked',
      );
      await store.updateProjectSection(section.id, name: 'Waiting');
      final updatedProject = (await store.getProjects()).single;
      expect(updatedProject.viewMode, ProjectViewMode.kanban);
      expect(
        (await store.getProjectSections(project.id)).map((item) => item.name),
        ['To do', 'In progress', 'Done', 'Waiting'],
      );

      final projectFile = Directory(p.join(vaultDirectory.path, 'Projects'))
          .listSync()
          .whereType<File>()
          .singleWhere(
            (file) =>
                file.path.endsWith('.md') && !file.path.endsWith('Statuses.md'),
          );
      await projectFile.rename(
        p.join(vaultDirectory.path, 'Projects', 'external-project-name.md'),
      );
      expect((await store.getProjects()).single.id, project.id);
      expect(await store.getProjectSections(project.id), hasLength(4));

      await store.deleteProject(project.id);
      expect(await store.getProjects(), isEmpty);
      expect(await store.getProjectSections(project.id), isEmpty);
    },
  );

  test(
    'clears task project links and moves tasks before section deletion',
    () async {
      final project = await store.createProject(name: 'Moving tasks');
      final sections = await store.getProjectSections(project.id);
      final task = await store.createTask(
        title: 'Assigned task',
        projectId: project.id,
        projectSectionId: sections.first.id,
      );

      await expectLater(
        store.deleteProjectSection(sections.first.id),
        throwsA(isA<StateError>()),
      );
      await store.deleteProjectSection(
        sections.first.id,
        moveTasksToSectionId: sections[1].id,
      );
      expect((await store.getTask(task.id))?.projectSectionId, sections[1].id);
      expect(await store.getProjectSections(project.id), hasLength(2));

      await store.deleteProject(project.id);
      final unassignedTask = (await store.getTask(task.id))!;
      expect(unassignedTask.projectId, isNull);
      expect(unassignedTask.projectSectionId, isNull);
      expect(unassignedTask.projectName, isNull);
    },
  );

  test('reads moved and externally edited files after a new scan', () async {
    final task = await store.createTask(title: 'Move me');
    final originalPath = p.join(vaultDirectory.path, 'Tasks', 'move-me.md');
    final movedPath = p.join(
      vaultDirectory.path,
      'Tasks',
      'renamed-by-user.md',
    );
    await File(originalPath).rename(movedPath);
    var markdown = await File(movedPath).readAsString();
    markdown = markdown
        .replaceFirst('- [ ] Move me', '- [ ] Edited in Obsidian')
        .replaceFirst('---\n', '---\nChanged outside the app.\n');
    await File(movedPath).writeAsString(markdown);

    final reopenedStore = _store(vaultDirectory, () => 'unused');
    final refreshed = (await reopenedStore.getTasks()).single;
    expect(refreshed.id, task.id);
    expect(refreshed.title, 'Edited in Obsidian');
    expect(refreshed.note, 'Changed outside the app.\n');

    await reopenedStore.saveNote(task.id, 'App edit without title change.');
    expect(await File(movedPath).exists(), isTrue);
    expect(await File(originalPath).exists(), isFalse);

    await reopenedStore.updateTask(task.id, title: 'Renamed in app');
    final appRenamedPath = p.join(
      vaultDirectory.path,
      'Tasks',
      'renamed-in-app.md',
    );
    expect(await File(appRenamedPath).exists(), isTrue);
    expect((await reopenedStore.getTask(task.id))?.id, task.id);
  });

  test(
    'reports stale task content until refresh and never overwrites it',
    () async {
      final task = await store.createTask(title: 'Conflict candidate');
      final taskFile = File(
        p.join(vaultDirectory.path, 'Tasks', 'conflict-candidate.md'),
      );
      expect((await store.getTask(task.id))?.title, task.title);
      final externalContent = (await taskFile.readAsString()).replaceFirst(
        '---\n',
        '---\nExternal note edit.\n',
      );
      await taskFile.writeAsString(externalContent);

      expect((await store.getTask(task.id))?.note, '');
      await expectLater(
        store.saveNote(task.id, 'App note edit.'),
        throwsA(isA<TaskStoreConflictException>()),
      );
      expect(await taskFile.readAsString(), externalContent);

      await store.refresh();
      expect((await store.getTask(task.id))?.note, 'External note edit.\n');
      await store.saveNote(task.id, 'Refreshed app note edit.');
      expect((await store.getTask(task.id))?.note, 'Refreshed app note edit.');
    },
  );

  test('reports stale project configuration until refresh', () async {
    final project = await store.createProject(name: 'Project conflict');
    final projectFile = Directory(p.join(vaultDirectory.path, 'Projects'))
        .listSync()
        .whereType<File>()
        .singleWhere((file) => !file.path.endsWith('Statuses.md'));
    expect((await store.getProjects()).single.id, project.id);
    final externalContent = (await projectFile.readAsString()).replaceFirst(
      'view:: list',
      'view:: kanban',
    );
    await projectFile.writeAsString(externalContent);

    await expectLater(
      store.updateProjectView(project.id, viewMode: ProjectViewMode.kanban),
      throwsA(isA<TaskStoreConflictException>()),
    );
    expect(await projectFile.readAsString(), externalContent);
    await store.refresh();
    expect((await store.getProjects()).single.viewMode, ProjectViewMode.kanban);
    await store.updateProjectView(project.id, viewMode: ProjectViewMode.list);
    expect((await store.getProjects()).single.viewMode, ProjectViewMode.list);
  });

  test('reads status definitions edited outside the app', () async {
    final statuses = await store.getStatuses();
    final task = await store.createTask(
      title: 'Status config task',
      statusId: statuses[1].id,
    );
    final statusesFile = File(
      p.join(vaultDirectory.path, 'Projects', 'Statuses.md'),
    );
    final markdown = await statusesFile.readAsString();
    await statusesFile.writeAsString(
      markdown.replaceFirst('- In progress', '- Active'),
    );

    final refreshedTask = (await store.getTask(task.id))!;
    expect(refreshedTask.statusId, statuses[1].id);
    expect(refreshedTask.statusName, 'Active');
  });

  test(
    'preserves unrelated vault notes and reports malformed or duplicate files',
    () async {
      await File(p.join(vaultDirectory.path, 'ordinary-note.md'))
          .writeAsString('# Not a task');
      final projectsDirectory = Directory(
        p.join(vaultDirectory.path, 'Projects'),
      );
      await projectsDirectory.create();
      await File(p.join(projectsDirectory.path, 'meeting-notes.md'))
          .writeAsString('# Meeting notes');
      expect(await store.getTasks(), isEmpty);
      expect(await store.getProjects(), isEmpty);

      final tasksDirectory = Directory(p.join(vaultDirectory.path, 'Tasks'));
      await File(p.join(tasksDirectory.path, 'broken.md'))
          .writeAsString('This is not a managed task.');
      await expectLater(store.refresh(), throwsFormatException);
      await File(p.join(tasksDirectory.path, 'broken.md')).delete();
      await store.refresh();

      final task = await store.createTask(title: 'Duplicate identity');
      final taskFile = File(p.join(tasksDirectory.path, 'duplicate-copy.md'));
      final original = File(
        p.join(tasksDirectory.path, 'duplicate-identity.md'),
      );
      await taskFile.writeAsString(await original.readAsString());
      await expectLater(store.refresh(), throwsFormatException);
    },
  );

  test('avoids task path collisions without overwriting content', () async {
    final first = await store.createTask(title: 'First task');
    final otherTask = await store.createTask(title: 'Existing destination');
    final existingPath = File(
      p.join(vaultDirectory.path, 'Tasks', 'existing-destination.md'),
    );
    final collisionPath = File(
      p.join(vaultDirectory.path, 'Tasks', 'blocked.md'),
    );
    await existingPath.rename(collisionPath.path);
    final collisionContent = await collisionPath.readAsString();
    final originalPath = File(
      p.join(vaultDirectory.path, 'Tasks', 'first-task.md'),
    );

    await store.updateTask(first.id, title: 'Blocked');
    expect(await collisionPath.readAsString(), collisionContent);
    expect(await originalPath.exists(), isFalse);
    expect(store.taskDocumentLocation(first.id), 'Tasks/blocked-2.md');
    expect(
      await File(p.join(vaultDirectory.path, 'Tasks', 'blocked-2.md'))
          .readAsString(),
      contains('id:: ${first.id}'),
    );

    final project = await store.createProject(name: 'Unique project');
    await expectLater(
      store.createProject(name: 'unique project'),
      throwsA(isA<StateError>()),
    );
    expect((await store.getProjects()).single.id, project.id);
  });

  test(
    'reports duplicate project identities instead of merging files',
    () async {
      await store.createProject(name: 'First definition');
      final projectsDirectory = Directory(
        p.join(vaultDirectory.path, 'Projects'),
      );
      final projectFile = projectsDirectory
          .listSync()
          .whereType<File>()
          .singleWhere((file) => !file.path.endsWith('Statuses.md'));
      await File(p.join(projectsDirectory.path, 'duplicate-project.md'))
          .writeAsString(await projectFile.readAsString());

      await expectLater(store.getProjects(), throwsFormatException);
    },
  );

  test(
    'reports a missing vault and creates managed folders in an empty one',
    () async {
      final missingDirectory = Directory(
        p.join(vaultDirectory.path, 'missing-vault'),
      );
      final missingStore = _store(missingDirectory, () => 'unused');
      await expectLater(
        missingStore.getTasks(),
        throwsA(isA<FileSystemException>()),
      );

      expect(await store.getTasks(), isEmpty);
      expect(
        await Directory(p.join(vaultDirectory.path, 'Tasks')).exists(),
        isTrue,
      );
      expect(
        await Directory(p.join(vaultDirectory.path, 'Projects')).exists(),
        isTrue,
      );
      expect(
        await File(p.join(vaultDirectory.path, 'Projects', 'Statuses.md'))
            .exists(),
        isTrue,
      );
    },
  );

  test(
    'validates an empty vault without creating managed files or folders',
    () async {
      await store.validateVault();

      expect(
        await Directory(p.join(vaultDirectory.path, 'Tasks')).exists(),
        isFalse,
      );
      expect(
        await Directory(p.join(vaultDirectory.path, 'Projects')).exists(),
        isFalse,
      );
      expect(await vaultDirectory.list().toList(), isEmpty);
    },
  );
}

MarkdownTaskStore _store(Directory directory, String Function() idGenerator) =>
    MarkdownTaskStore(vaultDirectory: directory, idGenerator: idGenerator);
