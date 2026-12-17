import 'package:flutter/material.dart';

import '../sessions/session_repository.dart';
import 'task_repository.dart';

enum TaskListFilter { all, today, upcoming, highPriority }

enum _TaskCardAction { delete }

class TaskListPane extends StatelessWidget {
  const TaskListPane({
    required this.isInbox,
    required this.sectionTitle,
    required this.tasks,
    required this.hasAnyTasks,
    required this.selectedTaskId,
    required this.includeArchived,
    required this.taskListFilter,
    required this.projectFilter,
    required this.tagFilter,
    required this.projectNames,
    required this.tagNames,
    required this.recentSessions,
    required this.isLoading,
    required this.loadError,
    required this.scrollController,
    required this.onArchivedVisibilityChanged,
    required this.onDateFilterChanged,
    required this.onProjectFilterChanged,
    required this.onTagFilterChanged,
    required this.onTaskSelected,
    required this.onQuickPlay,
    required this.onTaskCompletionChanged,
    required this.onDeleteTask,
    required this.onCreateTask,
    required this.onRetryLoad,
    this.groupTasksByProject = true,
    this.showProjectFilter = true,
    super.key,
  });

  final bool isInbox;
  final String sectionTitle;
  final List<TaskRecord> tasks;
  final bool hasAnyTasks;
  final int? selectedTaskId;
  final bool includeArchived;
  final TaskListFilter taskListFilter;
  final String? projectFilter;
  final String? tagFilter;
  final List<String> projectNames;
  final List<String> tagNames;
  final List<SessionRecord> recentSessions;
  final bool isLoading;
  final String? loadError;
  final ScrollController scrollController;
  final bool groupTasksByProject;
  final bool showProjectFilter;
  final ValueChanged<bool> onArchivedVisibilityChanged;
  final ValueChanged<TaskListFilter?> onDateFilterChanged;
  final ValueChanged<String?> onProjectFilterChanged;
  final ValueChanged<String?> onTagFilterChanged;
  final ValueChanged<TaskRecord> onTaskSelected;
  final ValueChanged<TaskRecord> onQuickPlay;
  final void Function(TaskRecord, bool) onTaskCompletionChanged;
  final ValueChanged<TaskRecord> onDeleteTask;
  final VoidCallback onCreateTask;
  final VoidCallback onRetryLoad;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final taskEntries = _buildTaskEntries();
    final emptyTaskItemCount = tasks.isEmpty ? 1 : 0;
    final recentSessionItemCount = isInbox
        ? recentSessions.isEmpty
              ? 2
              : recentSessions.length + 1
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sectionTitle,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${tasks.length} in view',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SwitchListTile(
          dense: true,
          title: const Text('Include archived'),
          value: includeArchived,
          onChanged: onArchivedVisibilityChanged,
        ),
        if (hasAnyTasks)
          ExpansionTile(
            title: const Text('Filters'),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    DropdownButton<TaskListFilter>(
                      key: const Key('task-date-filter'),
                      isExpanded: true,
                      value: taskListFilter,
                      items: const [
                        DropdownMenuItem(
                          value: TaskListFilter.all,
                          child: Text('All tasks'),
                        ),
                        DropdownMenuItem(
                          value: TaskListFilter.today,
                          child: Text('Due today'),
                        ),
                        DropdownMenuItem(
                          value: TaskListFilter.upcoming,
                          child: Text('Upcoming'),
                        ),
                        DropdownMenuItem(
                          value: TaskListFilter.highPriority,
                          child: Text('High priority'),
                        ),
                      ],
                      onChanged: onDateFilterChanged,
                    ),
                    if (showProjectFilter)
                      DropdownButton<String?>(
                        key: const Key('task-project-filter'),
                        isExpanded: true,
                        value: projectFilter,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All projects'),
                          ),
                          for (final projectName in projectNames)
                            DropdownMenuItem<String?>(
                              value: projectName,
                              child: Text(projectName),
                            ),
                        ],
                        onChanged: onProjectFilterChanged,
                      ),
                    DropdownButton<String?>(
                      key: const Key('task-tag-filter'),
                      isExpanded: true,
                      value: tagFilter,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All tags'),
                        ),
                        for (final tagName in tagNames)
                          DropdownMenuItem<String?>(
                            value: tagName,
                            child: Text(tagName),
                          ),
                      ],
                      onChanged: onTagFilterChanged,
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (isLoading && !hasAnyTasks)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (loadError != null)
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: onRetryLoad,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              findChildIndexCallback: (key) {
                if (key is! ValueKey<int>) {
                  return null;
                }
                final taskIndex = taskEntries.indexWhere(
                  (entry) => entry.task?.id == key.value,
                );
                return taskIndex < 0 ? null : taskIndex + emptyTaskItemCount;
              },
              itemCount:
                  emptyTaskItemCount +
                  taskEntries.length +
                  1 +
                  recentSessionItemCount,
              itemBuilder: (context, index) {
                if (emptyTaskItemCount > 0 && index == 0) {
                  return _buildEmptyState(context);
                }

                final taskIndex = index - emptyTaskItemCount;
                if (taskIndex == taskEntries.length) {
                  return _buildCreateTaskAction(context);
                }
                if (taskIndex > taskEntries.length) {
                  final recentSessionIndex = taskIndex - taskEntries.length - 1;
                  if (recentSessionIndex == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
                      child: Text(
                        'Recent sessions',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    );
                  }
                  if (recentSessions.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.fromLTRB(20, 4, 12, 12),
                      child: Text('No recent sessions yet.'),
                    );
                  }
                  return _buildRecentSessionTile(
                    context,
                    recentSessions[recentSessionIndex - 1],
                  );
                }

                final entry = taskEntries[taskIndex];
                if (entry.task == null) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                    child: Text(
                      entry.heading!,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }
                return _buildTaskTile(context, entry.task!);
              },
            ),
          ),
      ],
    );
  }

  List<_TaskListEntry> _buildTaskEntries() {
    final entries = <_TaskListEntry>[];
    final activeTasks = tasks.where((task) => !task.isCompleted).toList();
    final completedTasks = tasks.where((task) => task.isCompleted).toList();
    if (groupTasksByProject) {
      _appendProjectGroups(entries, activeTasks);
    } else {
      entries.addAll(activeTasks.map(_TaskListEntry.task));
    }
    if (completedTasks.isNotEmpty) {
      entries.add(const _TaskListEntry.heading('Completed'));
      if (groupTasksByProject) {
        _appendProjectGroups(entries, completedTasks);
      } else {
        entries.addAll(completedTasks.map(_TaskListEntry.task));
      }
    }
    return entries;
  }

  void _appendProjectGroups(
    List<_TaskListEntry> entries,
    List<TaskRecord> groupedTasks,
  ) {
    final tasksByProject = <String?, List<TaskRecord>>{};
    for (final task in groupedTasks) {
      tasksByProject.putIfAbsent(task.projectName, () => []).add(task);
    }
    final projectNames = tasksByProject.keys.toList()
      ..sort((first, second) {
        if (first == null) {
          return second == null ? 0 : 1;
        }
        if (second == null) {
          return -1;
        }
        return first.toLowerCase().compareTo(second.toLowerCase());
      });
    for (final projectName in projectNames) {
      entries.add(
        _TaskListEntry.heading(
          projectName == null ? 'No project' : 'Project · $projectName',
        ),
      );
      for (final task in tasksByProject[projectName]!) {
        entries.add(_TaskListEntry.task(task));
      }
    }
  }

  Widget _buildEmptyState(BuildContext context) {
    final isEmptyInbox = isInbox;
    final message = isEmptyInbox
        ? 'No inbox tasks yet. Add one below or use the + button.'
        : hasAnyTasks
        ? 'No tasks match these filters.'
        : 'No tasks yet. Add one below or use the + button.';

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    );
  }

  Widget _buildCreateTaskAction(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
    child: Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('task-list-create-task'),
        onPressed: onCreateTask,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add task'),
      ),
    ),
  );

  Widget _buildTaskTile(BuildContext context, TaskRecord task) {
    final colorScheme = Theme.of(context).colorScheme;
    final completionAnimationDuration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final isSelected = task.id == selectedTaskId;
    final subtitle = [task.statusName, task.priority.label];
    if (task.dueDate != null) {
      subtitle.add('Due ${_formatDate(task.dueDate!)}');
    }
    if (task.projectName != null) {
      subtitle.add(task.projectName!);
    }
    if (task.tags.isNotEmpty) {
      subtitle.add(task.tags.join(', '));
    }
    final priorityColor = switch (task.priority) {
      TaskPriority.high => const Color(0xFFD32F2F),
      TaskPriority.medium => const Color(0xFFF9A825),
      TaskPriority.low => const Color(0xFF2E7D32),
      TaskPriority.none => const Color(0xFF9E9E9E),
    };
    final priorityDescription = switch (task.priority) {
      TaskPriority.high => 'High priority',
      TaskPriority.medium => 'Medium priority',
      TaskPriority.low => 'Low priority',
      TaskPriority.none => 'No priority',
    };

    return Padding(
      key: ValueKey<int>(task.id),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: AnimatedContainer(
        key: Key('task-completion-animation-${task.id}'),
        duration: completionAnimationDuration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primaryContainer
              : task.isCompleted
              ? colorScheme.surfaceContainerHighest
              : colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.4)
                : task.isCompleted
                ? colorScheme.primary.withValues(alpha: 0.3)
                : colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () => onTaskSelected(task),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Tooltip(
                    message: priorityDescription,
                    child: Semantics(
                      label: priorityDescription,
                      child: Container(
                        key: Key('task-priority-${task.id}'),
                        width: 4,
                        height: 40,
                        decoration: BoxDecoration(
                          color: priorityColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Tooltip(
                    message: task.isCompleted
                        ? 'Mark ${task.title} as not complete'
                        : 'Mark ${task.title} as complete',
                    child: Checkbox(
                      key: Key('task-completion-${task.id}'),
                      value: task.isCompleted,
                      semanticLabel: task.isCompleted
                          ? 'Mark ${task.title} as not complete'
                          : 'Mark ${task.title} as complete',
                      onChanged: (value) =>
                          onTaskCompletionChanged(task, value ?? false),
                    ),
                  ),
                  if (task.isArchived)
                    Icon(
                      Icons.archive_outlined,
                      color: colorScheme.onSurfaceVariant,
                      size: 18,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: completionAnimationDuration,
                          curve: Curves.easeOutCubic,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: task.isCompleted
                                    ? colorScheme.onSurfaceVariant
                                    : null,
                                decoration: task.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ) ??
                              const TextStyle(),
                          child: Text(
                            task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('task-quick-play-${task.id}'),
                    tooltip: 'Quick play: ${task.title}',
                    onPressed: () => onQuickPlay(task),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      semanticLabel: 'Quick play: ${task.title}',
                    ),
                  ),
                  PopupMenuButton<_TaskCardAction>(
                    key: Key('task-actions-menu-${task.id}'),
                    tooltip: 'Task actions for ${task.title}',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (action) {
                      switch (action) {
                        case _TaskCardAction.delete:
                          onDeleteTask(task);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        key: Key('task-delete-action-${task.id}'),
                        value: _TaskCardAction.delete,
                        child: const Text('Delete task'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentSessionTile(BuildContext context, SessionRecord session) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.timer_outlined),
          title: Text(
            session.taskTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${_sessionModeLabel(session.mode)} · ${session.status.name} · '
            '${_formatDuration(session.elapsedAt(DateTime.now()))}',
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
        ),
      );

  String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _sessionModeLabel(SessionMode mode) => switch (mode) {
    SessionMode.pomodoroWork => 'Pomodoro work',
    SessionMode.shortBreak => 'Short break',
    SessionMode.longBreak => 'Long break',
    SessionMode.stopwatch => 'Stopwatch',
    SessionMode.countdown => 'Countdown',
  };

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m ${remainingSeconds}s';
    }
    return '${minutes}m ${remainingSeconds}s';
  }
}

class _TaskListEntry {
  const _TaskListEntry.heading(this.heading) : task = null;

  const _TaskListEntry.task(this.task) : heading = null;

  final String? heading;
  final TaskRecord? task;
}
