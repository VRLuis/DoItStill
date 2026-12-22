import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../persistence/local_database.dart';

enum TaskPriority {
  high('high'),
  medium('medium'),
  low('low'),
  none('none');

  const TaskPriority(this.databaseValue);

  final String databaseValue;

  String get label => switch (this) {
    TaskPriority.high => 'High',
    TaskPriority.medium => 'Medium',
    TaskPriority.low => 'Low',
    TaskPriority.none => 'None',
  };

  static TaskPriority fromDatabaseValue(String value) => TaskPriority.values
      .firstWhere((priority) => priority.databaseValue == value);
}

enum ProjectViewMode {
  list('list'),
  kanban('kanban');

  const ProjectViewMode(this.databaseValue);

  final String databaseValue;

  static ProjectViewMode fromDatabaseValue(String value) =>
      ProjectViewMode.values.firstWhere(
        (viewMode) => viewMode.databaseValue == value,
        orElse: () => ProjectViewMode.list,
      );
}

class TaskStatus {
  const TaskStatus({
    required this.id,
    required this.name,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final int sortOrder;

  factory TaskStatus.fromRow(Map<String, Object?> row) => TaskStatus(
    id: (row['id']! as int).toString(),
    name: row['name']! as String,
    sortOrder: row['sort_order']! as int,
  );
}

class ProjectRecord {
  const ProjectRecord({
    required this.id,
    required this.name,
    this.viewMode = ProjectViewMode.list,
  });

  final String id;
  final String name;
  final ProjectViewMode viewMode;

  factory ProjectRecord.fromRow(Map<String, Object?> row) => ProjectRecord(
    id: (row['id']! as int).toString(),
    name: row['name']! as String,
    viewMode: ProjectViewMode.fromDatabaseValue(
      row['view_mode'] as String? ?? ProjectViewMode.list.databaseValue,
    ),
  );
}

class ProjectSectionRecord {
  const ProjectSectionRecord({
    required this.id,
    required this.projectId,
    required this.name,
    required this.sortOrder,
  });

  final String id;
  final String projectId;
  final String name;
  final int sortOrder;

  factory ProjectSectionRecord.fromRow(Map<String, Object?> row) =>
      ProjectSectionRecord(
        id: (row['id']! as int).toString(),
        projectId: (row['project_id']! as int).toString(),
        name: row['name']! as String,
        sortOrder: row['sort_order']! as int,
      );
}

class TaskRecord {
  const TaskRecord({
    required this.id,
    required this.title,
    required this.statusId,
    required this.statusName,
    required this.priority,
    required this.note,
    required this.isArchived,
    this.dueDate,
    this.reminderAt,
    this.projectId,
    this.projectName,
    this.projectSectionId,
    this.projectSectionName,
    this.tags = const [],
  });

  final String id;
  final String title;
  final String statusId;
  final String statusName;
  final TaskPriority priority;
  final String note;
  final bool isArchived;
  final DateTime? dueDate;
  final DateTime? reminderAt;
  final String? projectId;
  final String? projectName;
  final String? projectSectionId;
  final String? projectSectionName;
  final List<String> tags;

  bool get isCompleted =>
      statusId.toLowerCase() == 'done' ||
      statusName.trim().toLowerCase() == 'done';

  factory TaskRecord.fromRow(
    Map<String, Object?> row, {
    List<String> tags = const [],
  }) => TaskRecord(
    id: (row['id']! as int).toString(),
    title: row['title']! as String,
    statusId: (row['status_id']! as int).toString(),
    statusName: row['status_name']! as String,
    priority: TaskPriority.fromDatabaseValue(row['priority']! as String),
    note: row['markdown'] as String? ?? '',
    isArchived: row['archived_at'] != null,
    dueDate: row['due_date'] == null
        ? null
        : DateTime.parse(row['due_date']! as String),
    reminderAt: row['reminder_at'] == null
        ? null
        : DateTime.parse(row['reminder_at']! as String).toLocal(),
    projectId: (row['project_id'] as int?)?.toString(),
    projectName: row['project_name'] as String?,
    projectSectionId: (row['project_section_id'] as int?)?.toString(),
    projectSectionName: row['project_section_name'] as String?,
    tags: List.unmodifiable(tags),
  );
}

class TaskNotFoundException implements Exception {
  const TaskNotFoundException(this.taskId);

  final String taskId;

  @override
  String toString() => 'Task $taskId does not exist.';
}

class TaskStoreConflictException implements Exception {
  const TaskStoreConflictException(this.path);

  final String path;

  String get userMessage =>
      'This Markdown file changed outside DoRightNow: $path. Refresh the vault before saving.';

  @override
  String toString() => userMessage;
}

abstract interface class TaskStore {
  Future<void> refresh();
  Future<List<ProjectRecord>> getProjects();

  Future<ProjectRecord> createProject({required String name});

  Future<void> updateProjectView(
    String projectId, {
    required ProjectViewMode viewMode,
  });

  Future<void> deleteProject(String projectId);

  Future<List<ProjectSectionRecord>> getProjectSections(String projectId);

  Future<ProjectSectionRecord> createProjectSection({
    required String projectId,
    required String name,
  });

  Future<void> updateProjectSection(String sectionId, {required String name});

  Future<void> deleteProjectSection(
    String sectionId, {
    String? moveTasksToSectionId,
  });

  Future<List<TaskStatus>> getStatuses();

  Future<List<TaskRecord>> getTasks({bool includeArchived = false});

  Future<TaskRecord?> getTask(String taskId);

  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    String? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
    String? projectId,
    String? projectSectionId,
  });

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
  });

  Future<void> saveNote(String taskId, String markdown);

  Future<void> setArchived(String taskId, {required bool archived});

  Future<void> deleteTask(String taskId);
}

abstract interface class TaskDocumentLocationProvider {
  String? taskDocumentLocation(String taskId);
}

class TaskRepository implements TaskStore {
  TaskRepository({
    required LocalDatabase localDatabase,
    required Database database,
    DateTime Function()? clock,
  }) : _localDatabase = localDatabase,
       _database = database,
       _clock = clock ?? DateTime.now;

  static const _taskSelect = '''
    SELECT tasks.id, tasks.title, tasks.status_id,
      task_statuses.name AS status_name, tasks.priority, tasks.due_date,
      tasks.reminder_at, tasks.project_id, projects.name AS project_name,
      tasks.project_section_id,
      project_sections.name AS project_section_name,
      tasks.archived_at, notes.markdown
    FROM tasks
    JOIN task_statuses ON task_statuses.id = tasks.status_id
    LEFT JOIN notes ON notes.task_id = tasks.id
    LEFT JOIN projects ON projects.id = tasks.project_id
    LEFT JOIN project_sections ON project_sections.id = tasks.project_section_id
  ''';

  static const _defaultProjectSectionNames = ['To do', 'In progress', 'Done'];

  final LocalDatabase _localDatabase;
  final Database _database;
  final DateTime Function() _clock;

  @override
  Future<void> refresh() async {}

  @override
  Future<List<ProjectRecord>> getProjects() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'projects',
          orderBy: 'name COLLATE NOCASE, id',
        );
        return rows.map(ProjectRecord.fromRow).toList(growable: false);
      });

  @override
  Future<ProjectRecord> createProject({required String name}) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Project name cannot be blank.');
    }
    return _localDatabase.write<ProjectRecord>(_database, (transaction) async {
      final existingProjects = await transaction.query(
        'projects',
        columns: ['id'],
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [trimmedName],
        limit: 1,
      );
      if (existingProjects.isNotEmpty) {
        throw StateError('A project with this name already exists.');
      }
      final projectId = await transaction.insert('projects', {
        'name': trimmedName,
      });
      await _createDefaultProjectSections(transaction, projectId);
      return ProjectRecord(id: projectId.toString(), name: trimmedName);
    });
  }

  @override
  Future<void> updateProjectView(
    String projectId, {
    required ProjectViewMode viewMode,
  }) async {
    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.update(
            'projects',
            {'view_mode': viewMode.databaseValue},
            where: 'id = ?',
            whereArgs: [_legacySqliteId(projectId, 'projectId')],
          ) >
          0;
    });
    if (!updated) {
      throw StateError('The selected project no longer exists.');
    }
  }

  @override
  Future<void> deleteProject(String projectId) async {
    final sqliteProjectId = _legacySqliteId(projectId, 'projectId');
    final deleted = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final projects = await transaction.query(
        'projects',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [sqliteProjectId],
        limit: 1,
      );
      if (projects.isEmpty) {
        return false;
      }

      await transaction.update(
        'tasks',
        {
          'project_id': null,
          'project_section_id': null,
          'updated_at': _clock().toUtc().toIso8601String(),
        },
        where: 'project_id = ?',
        whereArgs: [sqliteProjectId],
      );
      return await transaction.delete(
            'projects',
            where: 'id = ?',
            whereArgs: [sqliteProjectId],
          ) >
          0;
    });
    if (!deleted) {
      throw StateError('The selected project no longer exists.');
    }
  }

  @override
  Future<List<ProjectSectionRecord>> getProjectSections(String projectId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'project_sections',
          where: 'project_id = ?',
          whereArgs: [_legacySqliteId(projectId, 'projectId')],
          orderBy: 'sort_order, id',
        );
        return rows.map(ProjectSectionRecord.fromRow).toList(growable: false);
      });

  @override
  Future<ProjectSectionRecord> createProjectSection({
    required String projectId,
    required String name,
  }) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Section name cannot be blank.');
    }
    final sqliteProjectId = _legacySqliteId(projectId, 'projectId');
    return _localDatabase.write<ProjectSectionRecord>(_database, (
      transaction,
    ) async {
      final projects = await transaction.query(
        'projects',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [sqliteProjectId],
        limit: 1,
      );
      if (projects.isEmpty) {
        throw StateError('The selected project no longer exists.');
      }
      final existingSections = await transaction.query(
        'project_sections',
        columns: ['id'],
        where: 'project_id = ? AND name = ? COLLATE NOCASE',
        whereArgs: [sqliteProjectId, trimmedName],
        limit: 1,
      );
      if (existingSections.isNotEmpty) {
        throw StateError('A section with this name already exists.');
      }
      final lastSections = await transaction.query(
        'project_sections',
        columns: ['sort_order'],
        where: 'project_id = ?',
        whereArgs: [sqliteProjectId],
        orderBy: 'sort_order DESC, id DESC',
        limit: 1,
      );
      final sortOrder = lastSections.isEmpty
          ? 0
          : (lastSections.single['sort_order']! as int) + 1;
      final sectionId = await transaction.insert('project_sections', {
        'project_id': sqliteProjectId,
        'name': trimmedName,
        'sort_order': sortOrder,
      });
      return ProjectSectionRecord(
        id: sectionId.toString(),
        projectId: projectId,
        name: trimmedName,
        sortOrder: sortOrder,
      );
    });
  }

  @override
  Future<void> updateProjectSection(String sectionId, {required String name}) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Section name cannot be blank.');
    }
    final sqliteSectionId = _legacySqliteId(sectionId, 'sectionId');
    return _localDatabase.write<void>(_database, (transaction) async {
      final sections = await transaction.query(
        'project_sections',
        columns: ['project_id'],
        where: 'id = ?',
        whereArgs: [sqliteSectionId],
        limit: 1,
      );
      if (sections.isEmpty) {
        throw StateError('The selected project section no longer exists.');
      }
      final projectId = sections.single['project_id']! as int;
      final duplicates = await transaction.query(
        'project_sections',
        columns: ['id'],
        where: 'project_id = ? AND name = ? COLLATE NOCASE AND id != ?',
        whereArgs: [projectId, trimmedName, sqliteSectionId],
        limit: 1,
      );
      if (duplicates.isNotEmpty) {
        throw StateError('A section with this name already exists.');
      }
      await transaction.update(
        'project_sections',
        {'name': trimmedName},
        where: 'id = ?',
        whereArgs: [sqliteSectionId],
      );
    });
  }

  @override
  Future<void> deleteProjectSection(
    String sectionId, {
    String? moveTasksToSectionId,
  }) async {
    final sqliteSectionId = _legacySqliteId(sectionId, 'sectionId');
    final sqliteDestinationSectionId = moveTasksToSectionId == null
        ? null
        : _legacySqliteId(moveTasksToSectionId, 'moveTasksToSectionId');
    await _localDatabase.write<void>(_database, (transaction) async {
      final sections = await transaction.query(
        'project_sections',
        columns: ['project_id'],
        where: 'id = ?',
        whereArgs: [sqliteSectionId],
        limit: 1,
      );
      if (sections.isEmpty) {
        throw StateError('The selected project section no longer exists.');
      }
      final projectId = sections.single['project_id']! as int;
      if (sqliteDestinationSectionId == sqliteSectionId) {
        throw ArgumentError('Choose a different section for these tasks.');
      }
      if (sqliteDestinationSectionId != null) {
        final destinationSections = await transaction.query(
          'project_sections',
          columns: ['id'],
          where: 'id = ? AND project_id = ?',
          whereArgs: [sqliteDestinationSectionId, projectId],
          limit: 1,
        );
        if (destinationSections.isEmpty) {
          throw ArgumentError(
            'Tasks can only be moved to another section in this project.',
          );
        }
      }

      final assignedTasks = await transaction.query(
        'tasks',
        columns: ['id'],
        where: 'project_section_id = ?',
        whereArgs: [sqliteSectionId],
        limit: 1,
      );
      if (assignedTasks.isNotEmpty && sqliteDestinationSectionId == null) {
        throw StateError('Move this section’s tasks before deleting it.');
      }
      if (sqliteDestinationSectionId != null) {
        await transaction.update(
          'tasks',
          {
            'project_section_id': sqliteDestinationSectionId,
            'updated_at': _clock().toUtc().toIso8601String(),
          },
          where: 'project_section_id = ?',
          whereArgs: [sqliteSectionId],
        );
      }
      await transaction.delete(
        'project_sections',
        where: 'id = ?',
        whereArgs: [sqliteSectionId],
      );
    });
  }

  @override
  Future<List<TaskStatus>> getStatuses() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'task_statuses',
          orderBy: 'sort_order, id',
        );
        return rows.map(TaskStatus.fromRow).toList(growable: false);
      });

  @override
  Future<List<TaskRecord>> getTasks({bool includeArchived = false}) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.rawQuery('''
          $_taskSelect
          ${includeArchived ? '' : 'WHERE tasks.archived_at IS NULL'}
          ORDER BY
            CASE WHEN LOWER(task_statuses.name) = 'done' THEN 1 ELSE 0 END,
            CASE tasks.priority
              WHEN 'high' THEN 0
              WHEN 'medium' THEN 1
              WHEN 'low' THEN 2
              ELSE 3
            END,
            tasks.due_date IS NULL,
            tasks.due_date,
            tasks.created_at DESC,
            tasks.id DESC
        ''');
        return _recordsWithTags(executor, rows);
      });

  @override
  Future<TaskRecord?> getTask(String taskId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.rawQuery(
          '$_taskSelect WHERE tasks.id = ?',
          [_legacySqliteId(taskId, 'taskId')],
        );
        if (rows.isEmpty) {
          return null;
        }
        return (await _recordsWithTags(executor, rows)).single;
      });

  Future<List<TaskRecord>> _recordsWithTags(
    DatabaseExecutor executor,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) {
      return const [];
    }
    final taskIds = rows.map((row) => row['id']! as int).toList();
    final placeholders = List.filled(taskIds.length, '?').join(', ');
    final tagRows = await executor.rawQuery('''
      SELECT task_tags.task_id, tags.name
      FROM task_tags
      JOIN tags ON tags.id = task_tags.tag_id
      WHERE task_tags.task_id IN ($placeholders)
      ORDER BY tags.name COLLATE NOCASE
    ''', taskIds);
    final tagsByTask = <int, List<String>>{};
    for (final tagRow in tagRows) {
      final taskId = tagRow['task_id']! as int;
      (tagsByTask[taskId] ??= []).add(tagRow['name']! as String);
    }
    return rows
        .map(
          (row) => TaskRecord.fromRow(
            row,
            tags: tagsByTask[row['id']! as int] ?? const [],
          ),
        )
        .toList(growable: false);
  }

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
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title cannot be blank.');
    }
    final trimmedProjectName = projectName?.trim();
    if (trimmedProjectName != null && trimmedProjectName.isEmpty) {
      throw ArgumentError.value(
        projectName,
        'projectName',
        'Project name cannot be blank.',
      );
    }
    if (trimmedProjectName != null && projectId != null) {
      throw ArgumentError('A project name and project ID cannot both be set.');
    }
    if (projectSectionId != null && projectId == null) {
      throw ArgumentError('A project section requires a project.');
    }

    final taskId = await _localDatabase.write<int?>(_database, (
      transaction,
    ) async {
      final statuses = await transaction.query(
        'task_statuses',
        columns: ['id'],
        where: statusId == null ? null : 'id = ?',
        whereArgs: statusId == null
            ? null
            : [_legacySqliteId(statusId, 'statusId')],
        orderBy: 'sort_order, id',
        limit: 1,
      );
      if (statuses.isEmpty) {
        return null;
      }

      final selectedStatusId = statuses.single['id']! as int;
      final values = <String, Object?>{
        'title': trimmedTitle,
        'status_id': selectedStatusId,
        'priority': priority.databaseValue,
      };
      if (dueDate != null) {
        values['due_date'] = _dateOnly(dueDate);
      }
      int? selectedProjectId = projectId == null
          ? null
          : _legacySqliteId(projectId, 'projectId');
      if (trimmedProjectName != null) {
        selectedProjectId = await _projectIdForName(
          transaction,
          trimmedProjectName,
        );
      }
      if (selectedProjectId != null) {
        final projects = await transaction.query(
          'projects',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [selectedProjectId],
          limit: 1,
        );
        if (projects.isEmpty) {
          throw StateError('The selected project no longer exists.');
        }
        final sectionId = projectSectionId == null
            ? await _firstProjectSectionId(transaction, selectedProjectId)
            : _legacySqliteId(projectSectionId, 'projectSectionId');
        if (sectionId == null) {
          throw StateError('The selected project has no board sections.');
        }
        final sections = await transaction.query(
          'project_sections',
          columns: ['id'],
          where: 'id = ? AND project_id = ?',
          whereArgs: [sectionId, selectedProjectId],
          limit: 1,
        );
        if (sections.isEmpty) {
          throw ArgumentError(
            'The selected section belongs to another project.',
          );
        }
        values['project_id'] = selectedProjectId;
        values['project_section_id'] = sectionId;
      }
      final id = await transaction.insert('tasks', {...values});
      await transaction.insert('notes', {'task_id': id, 'markdown': note});
      return id;
    });

    if (taskId == null) {
      throw StateError('No valid task status is available.');
    }
    return (await getTask(taskId.toString()))!;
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
    if (dueDate != null && clearDueDate) {
      throw ArgumentError('A due date cannot be set and cleared together.');
    }
    if (reminderAt != null && clearReminderAt) {
      throw ArgumentError('A reminder cannot be set and cleared together.');
    }
    if (projectName != null && clearProject) {
      throw ArgumentError('A project cannot be set and cleared together.');
    }

    final values = <String, Object?>{};
    final sqliteTaskId = _legacySqliteId(taskId, 'taskId');
    if (title != null) {
      final trimmedTitle = title.trim();
      if (trimmedTitle.isEmpty) {
        throw ArgumentError.value(
          title,
          'title',
          'Task title cannot be blank.',
        );
      }
      values['title'] = trimmedTitle;
    }
    if (statusId != null) {
      values['status_id'] = _legacySqliteId(statusId, 'statusId');
    }
    if (priority != null) {
      values['priority'] = priority.databaseValue;
    }
    if (dueDate != null) {
      values['due_date'] = _dateOnly(dueDate);
    } else if (clearDueDate) {
      values['due_date'] = null;
    }
    if (reminderAt != null) {
      values['reminder_at'] = reminderAt.toIso8601String();
    } else if (clearReminderAt) {
      values['reminder_at'] = null;
    }
    final trimmedProjectName = projectName?.trim();
    if (trimmedProjectName != null && trimmedProjectName.isEmpty) {
      throw ArgumentError.value(
        projectName,
        'projectName',
        'Project name cannot be blank.',
      );
    }
    if (values.isEmpty &&
        projectName == null &&
        !clearProject &&
        projectSectionId == null &&
        tags == null) {
      return;
    }

    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final existingTasks = await transaction.query(
        'tasks',
        columns: ['id', 'project_id'],
        where: 'id = ?',
        whereArgs: [sqliteTaskId],
        limit: 1,
      );
      if (existingTasks.isEmpty) {
        return false;
      }

      final existingProjectId = existingTasks.single['project_id'] as int?;
      var selectedProjectId = existingProjectId;
      if (trimmedProjectName != null) {
        selectedProjectId = await _projectIdForName(
          transaction,
          trimmedProjectName,
        );
        values['project_id'] = selectedProjectId;
      } else if (clearProject) {
        selectedProjectId = null;
        values['project_id'] = null;
      }
      if (projectSectionId != null) {
        if (selectedProjectId == null) {
          throw ArgumentError('A project section requires a project.');
        }
        final sqliteSectionId = _legacySqliteId(
          projectSectionId,
          'projectSectionId',
        );
        final sections = await transaction.query(
          'project_sections',
          columns: ['id'],
          where: 'id = ? AND project_id = ?',
          whereArgs: [sqliteSectionId, selectedProjectId],
          limit: 1,
        );
        if (sections.isEmpty) {
          throw ArgumentError(
            'The selected section belongs to another project.',
          );
        }
        values['project_section_id'] = sqliteSectionId;
      } else if (clearProject || selectedProjectId != existingProjectId) {
        values['project_section_id'] = selectedProjectId == null
            ? null
            : await _firstProjectSectionId(transaction, selectedProjectId);
      }
      values['updated_at'] = _clock().toUtc().toIso8601String();
      if (values.isNotEmpty) {
        await transaction.update(
          'tasks',
          values,
          where: 'id = ?',
          whereArgs: [sqliteTaskId],
        );
      }

      if (tags != null) {
        await transaction.delete(
          'task_tags',
          where: 'task_id = ?',
          whereArgs: [sqliteTaskId],
        );
        for (final tagName in _normalizedTagNames(tags)) {
          final tagId = await _tagIdForName(transaction, tagName);
          await transaction.insert('task_tags', {
            'task_id': sqliteTaskId,
            'tag_id': tagId,
          });
        }
      }
      return true;
    });
    if (!updated) {
      throw TaskNotFoundException(taskId);
    }
  }

  Future<int> _projectIdForName(
    DatabaseExecutor executor,
    String projectName,
  ) async {
    final existingProjects = await executor.query(
      'projects',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [projectName],
      limit: 1,
    );
    if (existingProjects.isNotEmpty) {
      final projectId = existingProjects.single['id']! as int;
      await _createDefaultProjectSections(executor, projectId);
      return projectId;
    }
    final projectId = await executor.insert('projects', {'name': projectName});
    await _createDefaultProjectSections(executor, projectId);
    return projectId;
  }

  Future<void> _createDefaultProjectSections(
    DatabaseExecutor executor,
    int projectId,
  ) async {
    final existingSections = await executor.query(
      'project_sections',
      columns: ['id'],
      where: 'project_id = ?',
      whereArgs: [projectId],
      limit: 1,
    );
    if (existingSections.isNotEmpty) {
      return;
    }
    for (var index = 0; index < _defaultProjectSectionNames.length; index++) {
      await executor.insert('project_sections', {
        'project_id': projectId,
        'name': _defaultProjectSectionNames[index],
        'sort_order': index,
      });
    }
  }

  Future<int?> _firstProjectSectionId(
    DatabaseExecutor executor,
    int projectId,
  ) async {
    await _createDefaultProjectSections(executor, projectId);
    final sections = await executor.query(
      'project_sections',
      columns: ['id'],
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'sort_order, id',
      limit: 1,
    );
    return sections.isEmpty ? null : sections.single['id']! as int;
  }

  Future<int> _tagIdForName(DatabaseExecutor executor, String tagName) async {
    final existingTags = await executor.query(
      'tags',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [tagName],
      limit: 1,
    );
    if (existingTags.isNotEmpty) {
      return existingTags.single['id']! as int;
    }
    return executor.insert('tags', {'name': tagName});
  }

  static List<String> _normalizedTagNames(List<String> tags) {
    final namesByLowerCase = <String, String>{};
    for (final tag in tags) {
      final name = tag.trim();
      if (name.isNotEmpty) {
        namesByLowerCase.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    return namesByLowerCase.values.toList(growable: false);
  }

  static String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  Future<void> saveNote(String taskId, String markdown) async {
    final sqliteTaskId = _legacySqliteId(taskId, 'taskId');
    final saved = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final tasks = await transaction.query(
        'tasks',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [sqliteTaskId],
        limit: 1,
      );
      if (tasks.isEmpty) {
        return false;
      }

      await transaction.rawInsert(
        '''
        INSERT INTO notes (task_id, markdown)
        VALUES (?, ?)
        ON CONFLICT(task_id) DO UPDATE SET
          markdown = excluded.markdown,
          updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
        ''',
        [sqliteTaskId, markdown],
      );
      return true;
    });
    if (!saved) {
      throw TaskNotFoundException(taskId);
    }
  }

  @override
  Future<void> setArchived(String taskId, {required bool archived}) async {
    final sqliteTaskId = _legacySqliteId(taskId, 'taskId');
    final archivedAt = archived ? _clock().toUtc().toIso8601String() : null;
    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.update(
            'tasks',
            {
              'archived_at': archivedAt,
              'updated_at': _clock().toUtc().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [sqliteTaskId],
          ) >
          0;
    });
    if (!updated) {
      throw TaskNotFoundException(taskId);
    }
  }

  @override
  Future<void> deleteTask(String taskId) async {
    final sqliteTaskId = _legacySqliteId(taskId, 'taskId');
    final deleted = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.delete(
            'tasks',
            where: 'id = ?',
            whereArgs: [sqliteTaskId],
          ) >
          0;
    });
    if (!deleted) {
      throw TaskNotFoundException(taskId);
    }
  }
}

int _legacySqliteId(String id, String field) {
  final parsed = int.tryParse(id);
  if (parsed == null) {
    throw ArgumentError.value(
      id,
      field,
      'The SQLite task adapter only supports numeric IDs.',
    );
  }
  return parsed;
}
