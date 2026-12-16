import 'package:flutter/material.dart';

import '../sessions/session_repository.dart';
import 'task_repository.dart';

enum TaskListFilter { all, today, upcoming, highPriority }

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
    required this.onCreateTask,
    required this.onArchivedVisibilityChanged,
    required this.onDateFilterChanged,
    required this.onProjectFilterChanged,
    required this.onTagFilterChanged,
    required this.onTaskSelected,
    required this.onQuickPlay,
    required this.onRetryLoad,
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
  final VoidCallback onCreateTask;
  final ValueChanged<bool> onArchivedVisibilityChanged;
  final ValueChanged<TaskListFilter?> onDateFilterChanged;
  final ValueChanged<String?> onProjectFilterChanged;
  final ValueChanged<String?> onTagFilterChanged;
  final ValueChanged<TaskRecord> onTaskSelected;
  final ValueChanged<TaskRecord> onQuickPlay;
  final VoidCallback onRetryLoad;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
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
              IconButton.filledTonal(
                tooltip: 'Create task',
                onPressed: onCreateTask,
                icon: const Icon(Icons.add),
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
              itemCount:
                  emptyTaskItemCount + tasks.length + recentSessionItemCount,
              itemBuilder: (context, index) {
                if (emptyTaskItemCount > 0 && index == 0) {
                  return _buildEmptyState(context);
                }

                final taskIndex = index - emptyTaskItemCount;
                if (taskIndex >= tasks.length) {
                  final recentSessionIndex = taskIndex - tasks.length;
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

                return _buildTaskTile(context, tasks[taskIndex]);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final isEmptyInbox = isInbox;
    final message = isEmptyInbox
        ? hasAnyTasks
              ? 'No inbox tasks yet.'
              : 'No tasks yet. Create one to begin.'
        : hasAnyTasks
        ? 'No tasks match these filters.'
        : 'No tasks yet. Create one to begin.';

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            if (isEmptyInbox) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('inbox-empty-create-task'),
                onPressed: onCreateTask,
                icon: const Icon(Icons.add),
                label: const Text('Create task'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTaskTile(BuildContext context, TaskRecord task) {
    final colorScheme = Theme.of(context).colorScheme;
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
      TaskPriority.high => colorScheme.error,
      TaskPriority.medium => colorScheme.tertiary,
      TaskPriority.low => colorScheme.primary,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: isSelected ? colorScheme.primaryContainer : colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.4)
                : colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onTaskSelected(task),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 40,
                  decoration: BoxDecoration(
                    color: priorityColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  task.isArchived
                      ? Icons.archive_outlined
                      : Icons.check_circle_outline,
                  color: isSelected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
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
              ],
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
