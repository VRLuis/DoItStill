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
  });

  final int id;
  final String title;
  final int statusId;
  final String statusName;
  final TaskPriority priority;
  final String note;
  final bool isArchived;
  final String? dueDate;

  factory TaskRecord.fromRow(Map<String, Object?> row) => TaskRecord(
    id: row['id']! as int,
    title: row['title']! as String,
    statusId: row['status_id']! as int,
    statusName: row['status_name']! as String,
    priority: TaskPriority.fromDatabaseValue(row['priority']! as String),
    note: row['markdown'] as String? ?? '',
    isArchived: row['archived_at'] != null,
    dueDate: row['due_date'] as String?,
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
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
  });

  Future<void> updateTask(
    int taskId, {
    String? title,
    int? statusId,
    TaskPriority? priority,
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
      tasks.archived_at, notes.markdown
    FROM tasks
    JOIN task_statuses ON task_statuses.id = tasks.status_id
    LEFT JOIN notes ON notes.task_id = tasks.id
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
        return rows.map(TaskRecord.fromRow).toList(growable: false);
      });

  @override
  Future<TaskRecord?> getTask(int taskId) =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.rawQuery(
          '$_taskSelect WHERE tasks.id = ?',
          [taskId],
        );
        return rows.isEmpty ? null : TaskRecord.fromRow(rows.single);
      });

  @override
  Future<TaskRecord> createTask({
    required String title,
    int? statusId,
    TaskPriority priority = TaskPriority.medium,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title cannot be blank.');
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
      final id = await transaction.insert('tasks', {
        'title': trimmedTitle,
        'status_id': selectedStatusId,
        'priority': priority.databaseValue,
      });
      await transaction.insert('notes', {'task_id': id, 'markdown': ''});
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
  }) async {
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
    if (values.isEmpty) {
      return;
    }
    values['updated_at'] = _clock().toUtc().toIso8601String();

    final updated = await _localDatabase.write<bool>(_database, (
      transaction,
    ) async {
      return await transaction.update(
            'tasks',
            values,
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
