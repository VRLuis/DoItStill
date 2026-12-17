import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../persistence/local_database.dart';

enum TaskPriority {
  high('high'),
  medium('medium'),
  low('low');

  const TaskPriority(this.databaseValue);

  final String databaseValue;

  String get label => switch (this) {
    TaskPriority.high => 'High',
    TaskPriority.medium => 'Medium',
    TaskPriority.low => 'Low',
  };

  static TaskPriority fromDatabaseValue(String value) => TaskPriority.values
      .firstWhere((priority) => priority.databaseValue == value);
}

class TaskStatus {
  const TaskStatus({
    required this.id,
    required this.name,
    required this.sortOrder,
  });

  final int id;
  final String name;
  final int sortOrder;

  factory TaskStatus.fromRow(Map<String, Object?> row) => TaskStatus(
    id: row['id']! as int,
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
    this.projectName,
    this.tags = const [],
  });

  final int id;
  final String title;
  final int statusId;
  final String statusName;
  final TaskPriority priority;
  final String note;
  final bool isArchived;
  final DateTime? dueDate;
  final DateTime? reminderAt;
  final String? projectName;
  final List<String> tags;

  factory TaskRecord.fromRow(
    Map<String, Object?> row, {
    List<String> tags = const [],
  }) => TaskRecord(
    id: row['id']! as int,
    title: row['title']! as String,
    statusId: row['status_id']! as int,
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
    projectName: row['project_name'] as String?,
    tags: List.unmodifiable(tags),
  );
}

class TaskNotFoundException implements Exception {
  const TaskNotFoundException(this.taskId);

  final int taskId;

  @override
  String toString() => 'Task $taskId does not exist.';
}

abstract interface class TaskStore {
  Future<List<TaskStatus>> getStatuses();

  Future<List<TaskRecord>> getTasks({bool includeArchived = false});

  Future<TaskRecord?> getTask(int taskId);

  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
  });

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
  });

  Future<void> saveNote(int taskId, String markdown);

  Future<void> setArchived(int taskId, {required bool archived});

  Future<void> deleteTask(int taskId);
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
      tasks.reminder_at, projects.name AS project_name,
      tasks.archived_at, notes.markdown
    FROM tasks
    JOIN task_statuses ON task_statuses.id = tasks.status_id
    LEFT JOIN notes ON notes.task_id = tasks.id
    LEFT JOIN projects ON projects.id = tasks.project_id
  ''';

  final LocalDatabase _localDatabase;
  final Database _database;
  final DateTime Function() _clock;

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
            CASE tasks.priority
              WHEN 'high' THEN 0
              WHEN 'medium' THEN 1
              ELSE 2
            END,
            tasks.due_date IS NULL,
            tasks.due_date,
            tasks.created_at DESC,
            tasks.id DESC
        ''');
        return _recordsWithTags(executor, rows);
      });

  @override
  Future<TaskRecord?> getTask(int taskId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.rawQuery(
          '$_taskSelect WHERE tasks.id = ?',
          [taskId],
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
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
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

    final taskId = await _localDatabase.write<int?>(_database, (
      transaction,
    ) async {
      final statuses = await transaction.query(
        'task_statuses',
        columns: ['id'],
        where: statusId == null ? null : 'id = ?',
        whereArgs: statusId == null ? null : [statusId],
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
      if (trimmedProjectName != null) {
        values['project_id'] = await _projectIdForName(
          transaction,
          trimmedProjectName,
        );
      }
      final id = await transaction.insert('tasks', {...values});
      await transaction.insert('notes', {'task_id': id, 'markdown': note});
      return id;
    });

    if (taskId == null) {
      throw StateError('No valid task status is available.');
    }
    return (await getTask(taskId))!;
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
      values['status_id'] = statusId;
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
        tags == null) {
      return;
    }

    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final existingTasks = await transaction.query(
        'tasks',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [taskId],
        limit: 1,
      );
      if (existingTasks.isEmpty) {
        return false;
      }

      if (trimmedProjectName != null) {
        values['project_id'] = await _projectIdForName(
          transaction,
          trimmedProjectName,
        );
      } else if (clearProject) {
        values['project_id'] = null;
      }
      values['updated_at'] = _clock().toUtc().toIso8601String();
      if (values.isNotEmpty) {
        await transaction.update(
          'tasks',
          values,
          where: 'id = ?',
          whereArgs: [taskId],
        );
      }

      if (tags != null) {
        await transaction.delete(
          'task_tags',
          where: 'task_id = ?',
          whereArgs: [taskId],
        );
        for (final tagName in _normalizedTagNames(tags)) {
          final tagId = await _tagIdForName(transaction, tagName);
          await transaction.insert('task_tags', {
            'task_id': taskId,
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
      return existingProjects.single['id']! as int;
    }
    return executor.insert('projects', {'name': projectName});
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
  Future<void> saveNote(int taskId, String markdown) async {
    final saved = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      final tasks = await transaction.query(
        'tasks',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [taskId],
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
        [taskId, markdown],
      );
      return true;
    });
    if (!saved) {
      throw TaskNotFoundException(taskId);
    }
  }

  @override
  Future<void> setArchived(int taskId, {required bool archived}) async {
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
            whereArgs: [taskId],
          ) >
          0;
    });
    if (!updated) {
      throw TaskNotFoundException(taskId);
    }
  }

  @override
  Future<void> deleteTask(int taskId) async {
    final deleted = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.delete(
            'tasks',
            where: 'id = ?',
            whereArgs: [taskId],
          ) >
          0;
    });
    if (!deleted) {
      throw TaskNotFoundException(taskId);
    }
  }
}
