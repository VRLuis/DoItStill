import 'package:flutter/material.dart';

import '../sessions/session_repository.dart';
import 'task_repository.dart';
import 'task_title_shortcut_badge.dart';
import 'task_title_shortcut_parser.dart';

enum TaskEditorAction { archive, delete }

class TaskDetailsPane extends StatelessWidget {
  const TaskDetailsPane({
    required this.task,
    required this.statuses,
    required this.titleController,
    required this.titleFocusNode,
    required this.titleShortcuts,
    required this.noteController,
    required this.noteFocusNode,
    required this.projectController,
    required this.projectFocusNode,
    required this.tagsController,
    required this.tagsFocusNode,
    required this.noteSaveStatus,
    required this.hasNoteSaveError,
    required this.sessionHistory,
    required this.activeSession,
    required this.onTaskAction,
    required this.onTaskFieldsChanged,
    required this.onSaveTaskFields,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onNoteChanged,
    required this.onSelectDueDate,
    required this.onClearDueDate,
    required this.onSelectReminder,
    required this.onClearReminder,
    required this.onResumeSession,
    super.key,
  });

  final TaskRecord? task;
  final List<TaskStatus> statuses;
  final TextEditingController titleController;
  final FocusNode titleFocusNode;
  final List<TaskTitleShortcut> titleShortcuts;
  final TextEditingController noteController;
  final FocusNode noteFocusNode;
  final TextEditingController projectController;
  final FocusNode projectFocusNode;
  final TextEditingController tagsController;
  final FocusNode tagsFocusNode;
  final String noteSaveStatus;
  final bool hasNoteSaveError;
  final List<SessionRecord> sessionHistory;
  final SessionRecord? activeSession;
  final ValueChanged<TaskEditorAction> onTaskAction;
  final VoidCallback onTaskFieldsChanged;
  final ValueChanged<TaskRecord> onSaveTaskFields;
  final ValueChanged<int> onStatusChanged;
  final ValueChanged<TaskPriority> onPriorityChanged;
  final VoidCallback onNoteChanged;
  final ValueChanged<TaskRecord> onSelectDueDate;
  final ValueChanged<TaskRecord> onClearDueDate;
  final ValueChanged<TaskRecord> onSelectReminder;
  final ValueChanged<TaskRecord> onClearReminder;
  final ValueChanged<int> onResumeSession;

  @override
  Widget build(BuildContext context) {
    final selectedTask = task;
    if (selectedTask == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 42,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'Select a task to view its details.',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: const Key('task-details-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const Key('task-editor-header'),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'TASK DETAILS',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                      ),
                    ),
                    PopupMenuButton<TaskEditorAction>(
                      key: const Key('task-actions-menu'),
                      tooltip: 'Task actions',
                      onSelected: onTaskAction,
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: TaskEditorAction.archive,
                          child: Row(
                            children: [
                              Icon(
                                selectedTask.isArchived
                                    ? Icons.unarchive_outlined
                                    : Icons.archive_outlined,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  selectedTask.isArchived
                                      ? 'Restore task'
                                      : 'Archive task',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: TaskEditorAction.delete,
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Delete permanently',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('task-title-field'),
                  controller: titleController,
                  focusNode: titleFocusNode,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    labelText: 'Task title',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => onTaskFieldsChanged(),
                  onSubmitted: (_) => onSaveTaskFields(selectedTask),
                  onTapOutside: (_) => titleFocusNode.unfocus(),
                ),
                if (titleShortcuts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    key: const Key('task-title-shortcut-badges'),
                    spacing: 8,
                    runSpacing: 8,
                    children: titleShortcuts
                        .map(
                          (shortcut) =>
                              TaskTitleShortcutBadge(shortcut: shortcut),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: 'Status'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            key: const Key('task-status-dropdown'),
                            value: selectedTask.statusId,
                            isExpanded: true,
                            items: [
                              for (final status in statuses)
                                DropdownMenuItem(
                                  value: status.id,
                                  child: Text(status.name),
                                ),
                            ],
                            onChanged: (statusId) {
                              if (statusId != null) {
                                onStatusChanged(statusId);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Priority',
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<TaskPriority>(
                            key: const Key('task-priority-dropdown'),
                            value: selectedTask.priority,
                            isExpanded: true,
                            items: [
                              for (final priority in TaskPriority.values)
                                DropdownMenuItem(
                                  value: priority,
                                  child: Text(priority.label),
                                ),
                            ],
                            onChanged: (priority) {
                              if (priority != null) {
                                onPriorityChanged(priority);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildNoteBoard(context),
          const SizedBox(height: 24),
          _buildSectionHeading(
            context,
            'Schedule and organization',
            Icons.event_note_outlined,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('task-due-date-button'),
                onPressed: () => onSelectDueDate(selectedTask),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  selectedTask.dueDate == null
                      ? 'Set due date'
                      : 'Due ${_formatDate(selectedTask.dueDate!)}',
                ),
              ),
              if (selectedTask.dueDate != null)
                IconButton(
                  tooltip: 'Clear due date',
                  onPressed: () => onClearDueDate(selectedTask),
                  icon: const Icon(Icons.event_busy_outlined),
                ),
              OutlinedButton.icon(
                key: const Key('task-reminder-button'),
                onPressed: () => onSelectReminder(selectedTask),
                icon: const Icon(Icons.notifications_outlined),
                label: Text(
                  selectedTask.reminderAt == null
                      ? 'Set reminder'
                      : 'Reminder ${_formatReminder(selectedTask.reminderAt!)}',
                ),
              ),
              if (selectedTask.reminderAt != null)
                IconButton(
                  tooltip: 'Clear reminder',
                  onPressed: () => onClearReminder(selectedTask),
                  icon: const Icon(Icons.notifications_off_outlined),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final projectField = TextField(
                key: const Key('task-project-field'),
                controller: projectController,
                focusNode: projectFocusNode,
                decoration: const InputDecoration(labelText: 'Project'),
                onChanged: (_) => onTaskFieldsChanged(),
                onTapOutside: (_) => projectFocusNode.unfocus(),
              );
              final tagsField = TextField(
                key: const Key('task-tags-field'),
                controller: tagsController,
                focusNode: tagsFocusNode,
                decoration: const InputDecoration(
                  labelText: 'Tags',
                  hintText: 'Separate tags with commas',
                ),
                onChanged: (_) => onTaskFieldsChanged(),
                onTapOutside: (_) => tagsFocusNode.unfocus(),
              );
              if (constraints.maxWidth >= 520) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: projectField),
                    const SizedBox(width: 12),
                    Expanded(child: tagsField),
                  ],
                );
              }
              return Column(children: [projectField, tagsField]);
            },
          ),
          const Divider(height: 32),
          _buildSectionHeading(
            context,
            'Session history',
            Icons.history_rounded,
          ),
          if (sessionHistory.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No sessions recorded for this task.'),
            )
          else
            for (final session in sessionHistory)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  session.status == SessionStatus.completed
                      ? Icons.check_circle_outline
                      : Icons.pause_circle_outline,
                ),
                title: Text(_formatDuration(session.elapsedSeconds)),
                subtitle: Text('${session.mode.name} · ${session.status.name}'),
                trailing:
                    session.status == SessionStatus.paused &&
                        session.id != activeSession?.id
                    ? TextButton(
                        onPressed: () => onResumeSession(session.id),
                        child: const Text('Resume'),
                      )
                    : null,
              ),
        ],
      ),
    );
  }

  Widget _buildNoteBoard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final editor = TextField(
      key: const Key('task-note-field'),
      controller: noteController,
      focusNode: noteFocusNode,
      onChanged: (_) => onNoteChanged(),
      onTapOutside: (_) => noteFocusNode.unfocus(),
      expands: true,
      minLines: null,
      maxLines: null,
      textAlignVertical: TextAlignVertical.top,
      keyboardType: TextInputType.multiline,
      decoration: const InputDecoration(
        border: InputBorder.none,
        hintText: 'Write Markdown notes for this task…',
        contentPadding: EdgeInsets.zero,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildSectionHeading(
                context,
                'Notes',
                Icons.sticky_note_2_outlined,
              ),
            ),
            Text(
              noteSaveStatus,
              key: const Key('note-save-status'),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: hasNoteSaveError
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            return Container(
              height: constraints.maxWidth >= 760 ? 320 : 240,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: editor,
            );
          },
        ),
      ],
    );
  }

  Widget _buildSectionHeading(
    BuildContext context,
    String title,
    IconData icon,
  ) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _formatReminder(DateTime value) =>
      '${_formatDate(value)} ${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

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
