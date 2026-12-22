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
  final ValueChanged<String> onStatusChanged;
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

    return SingleChildScrollView(
      key: const Key('task-details-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTaskHeader(context, selectedTask),
              const SizedBox(height: 12),
              _buildPropertiesPanel(context, selectedTask),
              const SizedBox(height: 16),
              _buildNoteBoard(context),
              const SizedBox(height: 20),
              _buildSessionHistory(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskHeader(BuildContext context, TaskRecord selectedTask) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('task-editor-header'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.description_outlined,
                  size: 18,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TASK NOTE',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      'Edit the title and add context',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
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
          const SizedBox(height: 12),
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
                  .map((shortcut) => TaskTitleShortcutBadge(shortcut: shortcut))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPropertiesPanel(BuildContext context, TaskRecord selectedTask) {
    final colorScheme = Theme.of(context).colorScheme;
    final propertySummary = [
      selectedTask.statusName,
      selectedTask.priority.label,
      if (selectedTask.dueDate != null)
        'Due ${_formatDate(selectedTask.dueDate!)}',
      if (projectController.text.trim().isNotEmpty)
        projectController.text.trim(),
      if (tagsController.text.trim().isNotEmpty) tagsController.text.trim(),
    ].join(' · ');
    final statusField = InputDecorator(
      decoration: const InputDecoration(labelText: 'Status'),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const Key('task-status-dropdown'),
          value: selectedTask.statusId,
          isExpanded: true,
          items: [
            for (final status in statuses)
              DropdownMenuItem(value: status.id, child: Text(status.name)),
          ],
          onChanged: (statusId) {
            if (statusId != null) {
              onStatusChanged(statusId);
            }
          },
        ),
      ),
    );
    final priorityField = InputDecorator(
      decoration: const InputDecoration(labelText: 'Priority'),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<TaskPriority>(
          key: const Key('task-priority-dropdown'),
          value: selectedTask.priority,
          isExpanded: true,
          items: [
            for (final priority in TaskPriority.values)
              DropdownMenuItem(value: priority, child: Text(priority.label)),
          ],
          onChanged: (priority) {
            if (priority != null) {
              onPriorityChanged(priority);
            }
          },
        ),
      ),
    );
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

    return Material(
      key: const Key('task-properties-panel'),
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('task-properties-expansion'),
        initiallyExpanded: true,
        maintainState: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: Icon(Icons.tune_rounded, color: colorScheme.primary),
        title: Text(
          'Properties',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          propertySummary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 460) {
                return Row(
                  children: [
                    Expanded(child: statusField),
                    const SizedBox(width: 12),
                    Expanded(child: priorityField),
                  ],
                );
              }
              return Column(
                children: [
                  statusField,
                  const SizedBox(height: 12),
                  priorityField,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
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
              return Column(
                children: [projectField, const SizedBox(height: 12), tagsField],
              );
            },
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
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6),
      decoration: const InputDecoration(
        border: InputBorder.none,
        hintText: 'Write Markdown notes for this task…',
        contentPadding: EdgeInsets.zero,
      ),
    );
    final notesHeading = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Icon(
          Icons.sticky_note_2_outlined,
          color: colorScheme.primary,
          size: 20,
        ),
        Text(
          'Notes',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
    final markdownBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'Markdown',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final saveStatus = Text(
      noteSaveStatus,
      key: const Key('note-save-status'),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: hasNoteSaveError
            ? colorScheme.error
            : colorScheme.onSurfaceVariant,
      ),
    );

    return Container(
      key: const Key('task-note-canvas'),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark
                  ? 0.12
                  : 0.035,
            ),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 520) {
                  return Row(
                    children: [
                      Expanded(child: notesHeading),
                      markdownBadge,
                      const SizedBox(width: 12),
                      saveStatus,
                    ],
                  );
                }
                return Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [notesHeading, markdownBadge, saveStatus],
                );
              },
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              height: constraints.maxWidth >= 760 ? 400 : 280,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: editor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionHistory(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _buildSectionHeading(context, 'Session history', Icons.history_rounded),
      const SizedBox(height: 4),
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
  );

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
