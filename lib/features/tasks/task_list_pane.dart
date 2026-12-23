import 'package:flutter/material.dart';

import '../sessions/session_repository.dart';
import 'task_repository.dart';

enum _TaskCardAction { delete }

class TaskListPane extends StatelessWidget {
  const TaskListPane({
    required this.isInbox,
    required this.sectionTitle,
    required this.tasks,
    required this.selectedTaskId,
    required this.includeArchived,
    required this.recentSessions,
    required this.isLoading,
    required this.loadError,
    required this.scrollController,
    required this.onArchivedVisibilityChanged,
    required this.onTaskSelected,
    required this.onQuickPlay,
    required this.onTaskCompletionChanged,
    required this.onDeleteTask,
    required this.onCreateTask,
    required this.onRetryLoad,
    required this.onRefresh,
    this.groupTasksByProject = true,
    this.showRefresh = true,
    super.key,
  });

  final bool isInbox;
  final String sectionTitle;
  final List<TaskRecord> tasks;
  final String? selectedTaskId;
  final bool includeArchived;
  final List<SessionRecord> recentSessions;
  final bool isLoading;
  final String? loadError;
  final ScrollController scrollController;
  final bool groupTasksByProject;
  final bool showRefresh;
  final ValueChanged<bool> onArchivedVisibilityChanged;
  final ValueChanged<TaskRecord> onTaskSelected;
  final ValueChanged<TaskRecord> onQuickPlay;
  final void Function(TaskRecord, bool) onTaskCompletionChanged;
  final ValueChanged<TaskRecord> onDeleteTask;
  final VoidCallback onCreateTask;
  final VoidCallback onRetryLoad;
  final VoidCallback onRefresh;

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
          padding: const EdgeInsets.fromLTRB(24, 24, 20, 18),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _sectionIcon,
                  color: colorScheme.onPrimaryContainer,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  sectionTitle,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (showRefresh)
                IconButton(
                  key: const Key('task-refresh-button'),
                  tooltip: 'Refresh vault',
                  onPressed: isLoading ? null : onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              if (!isLoading)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(
                  Icons.archive_outlined,
                  color: colorScheme.onSurfaceVariant,
                  size: 17,
                ),
                const SizedBox(width: 8),
                Text(
                  'Show archived',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 6),
                Switch(
                  key: const Key('task-archived-toggle'),
                  value: includeArchived,
                  onChanged: onArchivedVisibilityChanged,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
        ),
        if (isLoading && tasks.isEmpty)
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
                if (key is! ValueKey<String>) {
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

  IconData get _sectionIcon => switch (sectionTitle.toLowerCase()) {
    'today' => Icons.wb_sunny_outlined,
    'high priority' => Icons.flag_outlined,
    'upcoming' => Icons.event_outlined,
    _ => Icons.inbox_outlined,
  };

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
    final colorScheme = Theme.of(context).colorScheme;
    final isEmptyInbox = isInbox;
    final message = isEmptyInbox
        ? 'No inbox tasks yet. Add one below or use the + button.'
        : 'No tasks yet. Add one below or use the + button.';

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  isEmptyInbox ? Icons.inbox_outlined : Icons.checklist_rounded,
                  color: colorScheme.onPrimaryContainer,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final completionAnimationDuration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final isSelected = task.id == selectedTaskId;
    final priorityColor = switch (task.priority) {
      TaskPriority.high =>
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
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
    final priorityLabelColor = task.priority == TaskPriority.high
        ? colorScheme.onTertiaryContainer
        : colorScheme.onSurfaceVariant;
    final priorityLabelBackground = task.priority == TaskPriority.high
        ? colorScheme.tertiaryContainer
        : colorScheme.surfaceContainer;

    return Padding(
      key: ValueKey<String>(task.id),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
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
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.42)
                : task.isCompleted
                ? colorScheme.outlineVariant
                : colorScheme.outlineVariant,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () => onTaskSelected(task),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Tooltip(
                    message: task.isCompleted
                        ? 'Mark ${task.title} as not complete'
                        : 'Mark ${task.title} as complete',
                    child: Checkbox(
                      key: Key('task-completion-${task.id}'),
                      value: task.isCompleted,
                      visualDensity: VisualDensity.compact,
                      semanticLabel: task.isCompleted
                          ? 'Mark ${task.title} as not complete'
                          : 'Mark ${task.title} as complete',
                      onChanged: (value) =>
                          onTaskCompletionChanged(task, value ?? false),
                    ),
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
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              task.statusName,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            Tooltip(
                              message: priorityDescription,
                              child: Semantics(
                                label: priorityDescription,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: priorityLabelBackground,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        key: Key('task-priority-${task.id}'),
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: priorityColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        task.priority.label,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: priorityLabelColor,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (task.projectName != null)
                              _buildMetadataPill(context, task.projectName!),
                            if (task.dueDate != null)
                              Text(
                                'Due ${_formatDate(task.dueDate!)}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            for (final tag in task.tags)
                              _buildMetadataPill(context, '#$tag'),
                            if (task.isArchived)
                              _buildMetadataPill(context, 'Archived'),
                            if (task.note.trim().isNotEmpty)
                              Tooltip(
                                message: 'Has notes',
                                child: Icon(
                                  Icons.sticky_note_2_outlined,
                                  size: 15,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('task-quick-play-${task.id}'),
                    tooltip: 'Quick play: ${task.title}',
                    onPressed: () => onQuickPlay(task),
                    style: IconButton.styleFrom(
                      backgroundColor: colorScheme.secondaryContainer,
                      foregroundColor: colorScheme.onSecondaryContainer,
                      minimumSize: const Size(36, 36),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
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

  Widget _buildMetadataPill(BuildContext context, String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: colorScheme.onSurfaceVariant),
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
