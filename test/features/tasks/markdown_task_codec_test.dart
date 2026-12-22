import 'package:do_right_now/features/tasks/markdown_task_codec.dart';
import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const codec = MarkdownTaskCodec();
  const statuses = [
    TaskStatus(id: 'todo', name: 'To do', sortOrder: 0),
    TaskStatus(id: 'in-progress', name: 'In progress', sortOrder: 1),
    TaskStatus(id: 'done', name: 'Done', sortOrder: 2),
  ];
  const project = ProjectRecord(
    id: 'project-1',
    name: 'Release plan',
    viewMode: ProjectViewMode.kanban,
  );
  const section = ProjectSectionRecord(
    id: 'section-1',
    projectId: 'project-1',
    name: 'In progress',
    sortOrder: 1,
  );

  test('round-trips task fields, note body, and unrecognized fields', () {
    final reminderAt = DateTime(2026, 12, 21, 14, 30);
    final task = TaskRecord(
      id: 'task-1',
      title: 'Review the release build',
      statusId: 'in-progress',
      statusName: 'In progress',
      priority: TaskPriority.high,
      note: 'First paragraph.\n\n- [ ] Verify packages\n\n```dart\nprint(1);\n```',
      isArchived: true,
      dueDate: DateTime(2026, 12, 25),
      reminderAt: reminderAt,
      projectId: project.id,
      projectName: project.name,
      projectSectionId: section.id,
      projectSectionName: section.name,
      tags: const ['release', 'Needs review, urgent'],
    );

    final markdown = codec.serializeTask(
      task,
      extraFields: const {'owner': 'Alex'},
    );
    final parsed = codec.parseTask(
      markdown,
      statuses: statuses,
      projectsById: {project.id: project},
      sectionsById: {section.id: section},
    );

    expect(markdown, startsWith('- [ ] Review the release build\nid:: task-1'));
    expect(parsed.task.id, task.id);
    expect(parsed.task.title, task.title);
    expect(parsed.task.statusId, 'in-progress');
    expect(parsed.task.statusName, 'In progress');
    expect(parsed.task.priority, TaskPriority.high);
    expect(parsed.task.note, task.note);
    expect(parsed.task.isArchived, isTrue);
    expect(parsed.task.dueDate, DateTime(2026, 12, 25));
    expect(parsed.task.reminderAt, reminderAt);
    expect(parsed.task.projectId, project.id);
    expect(parsed.task.projectName, project.name);
    expect(parsed.task.projectSectionId, section.id);
    expect(parsed.task.projectSectionName, section.name);
    expect(parsed.task.tags, task.tags);
    expect(parsed.extraFields, {'owner': 'Alex'});
  });

  test('checkbox state takes precedence over an inconsistent status field', () {
    const markdown = '''
- [x] Finished from Obsidian
id:: task-2
status:: todo
priority:: medium
due::
reminder::
project::
section::
tags:: []
archived:: false
---
''';

    final parsed = codec.parseTask(
      markdown.trimLeft(),
      statuses: statuses,
      projectsById: const {},
      sectionsById: const {},
    );

    expect(parsed.task.isCompleted, isTrue);
    expect(parsed.task.statusId, 'done');
  });

  test('rejects malformed task fields, dates, and duplicate IDs', () {
    final baseTask = codec.serializeTask(
      const TaskRecord(
        id: 'task-3',
        title: 'Malformed candidate',
        statusId: 'todo',
        statusName: 'To do',
        priority: TaskPriority.medium,
        note: '',
        isArchived: false,
      ),
      extraFields: const {},
    );

    expect(
      () => codec.parseTask(
        baseTask.replaceFirst('due:: \n', 'due:: 2026-02-31\n'),
        statuses: statuses,
        projectsById: const {},
        sectionsById: const {},
      ),
      throwsFormatException,
    );
    expect(
      () => codec.parseTask(
        baseTask.replaceFirst('id:: task-3\n', 'id:: task-3\nid:: task-4\n'),
        statuses: statuses,
        projectsById: const {},
        sectionsById: const {},
      ),
      throwsFormatException,
    );
    expect(
      () => codec.parseTask(
        '- [ ] Missing metadata divider',
        statuses: statuses,
        projectsById: const {},
        sectionsById: const {},
      ),
      throwsFormatException,
    );
  });

  test('round-trips standalone project settings and section definitions', () {
    final markdown = codec.serializeProject(
      project,
      const [
        ProjectSectionRecord(
          id: 'section-2',
          projectId: 'project-1',
          name: 'To do',
          sortOrder: 0,
        ),
        section,
      ],
      extraFields: const {'color': 'blue'},
      sectionExtraFields: const {
        'section-1': {'icon': 'clock'},
      },
    );

    final parsed = codec.parseProject(markdown);

    expect(parsed.project.id, project.id);
    expect(parsed.project.name, project.name);
    expect(parsed.project.viewMode, ProjectViewMode.kanban);
    expect(parsed.sections.map((value) => value.name), [
      'To do',
      'In progress',
    ]);
    expect(parsed.sections.map((value) => value.sortOrder), [0, 1]);
    expect(parsed.extraFields, {'color': 'blue'});
    expect(parsed.sectionExtraFields, {
      'section-1': {'icon': 'clock'},
      'section-2': <String, String>{},
    });
  });

  test('round-trips editable statuses and rejects duplicate stable IDs', () {
    final markdown = codec.serializeStatuses(statuses);
    final parsed = codec.parseStatuses(markdown);

    expect(parsed.map((status) => status.id), ['todo', 'in-progress', 'done']);
    expect(parsed.map((status) => status.name), [
      'To do',
      'In progress',
      'Done',
    ]);
    expect(
      () => codec.parseStatuses('''
# Task statuses

## Statuses

- First
  id:: duplicate
  sort-order:: 0

- Second
  id:: duplicate
  sort-order:: 1
'''),
      throwsFormatException,
    );
  });
}
