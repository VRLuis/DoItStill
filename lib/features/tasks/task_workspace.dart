import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/persistence_error_presenter.dart';
import '../persistence/local_database.dart';
import '../sessions/session_repository.dart';
import 'markdown_note_preview.dart';
import 'task_repository.dart';

enum _TaskListFilter { all, today, upcoming, highPriority }

class TaskWorkspace extends StatefulWidget {
  const TaskWorkspace({
    required this.taskRepository,
    required this.sessionRepository,
    super.key,
  });

  final TaskStore taskRepository;
  final SessionStore sessionRepository;

  @override
  State<TaskWorkspace> createState() => _TaskWorkspaceState();
}

class _TaskWorkspaceState extends State<TaskWorkspace> {
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _projectController = TextEditingController();
  final _tagsController = TextEditingController();
  final _countdownSecondsController = TextEditingController(text: '1500');
  final _taskListScrollController = ScrollController();
  List<TaskRecord> _tasks = [];
  List<TaskStatus> _statuses = [];
  List<SessionRecord> _sessionHistory = [];
  SessionRecord? _activeSession;
  int? _selectedTaskId;
  SessionMode _selectedSessionMode = SessionMode.stopwatch;
  bool _includeArchived = false;
  _TaskListFilter _taskListFilter = _TaskListFilter.all;
  String? _projectFilter;
  String? _tagFilter;
  bool _isLoading = true;
  String? _loadError;
  Timer? _displayTicker;

  TaskRecord? get _selectedTask {
    for (final task in _tasks) {
      if (task.id == _selectedTaskId) {
        return task;
      }
    }
    return null;
  }

  List<TaskRecord> get _visibleTasks =>
      _tasks.where(_matchesTaskFilters).toList(growable: false);

  List<String> get _projectNames {
    final names = _tasks
        .map((task) => task.projectName)
        .whereType<String>()
        .toSet()
        .toList();
    names.sort(
      (first, second) => first.toLowerCase().compareTo(second.toLowerCase()),
    );
    return names;
  }

  List<String> get _tagNames {
    final names = _tasks.expand((task) => task.tags).toSet().toList();
    names.sort(
      (first, second) => first.toLowerCase().compareTo(second.toLowerCase()),
    );
    return names;
  }

  bool _matchesTaskFilters(TaskRecord task) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final matchesDateFilter = switch (_taskListFilter) {
      _TaskListFilter.all => true,
      _TaskListFilter.today =>
        task.dueDate != null &&
            _dateOnly(task.dueDate!).isAtSameMomentAs(today),
      _TaskListFilter.upcoming =>
        task.dueDate != null && _dateOnly(task.dueDate!).isAfter(today),
      _TaskListFilter.highPriority => task.priority == TaskPriority.high,
    };
    return matchesDateFilter &&
        (_projectFilter == null || task.projectName == _projectFilter) &&
        (_tagFilter == null || task.tags.contains(_tagFilter));
  }

  void _clearSelectionIfFilteredOut() {
    final selectedTask = _selectedTask;
    if (selectedTask != null && !_matchesTaskFilters(selectedTask)) {
      _selectedTaskId = null;
      _sessionHistory = const [];
      _titleController.clear();
      _noteController.clear();
      _projectController.clear();
      _tagsController.clear();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_load());
      }
    });
  }

  @override
  void dispose() {
    _displayTicker?.cancel();
    _titleController.dispose();
    _noteController.dispose();
    _projectController.dispose();
    _tagsController.dispose();
    _countdownSecondsController.dispose();
    _taskListScrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool syncEditor = true}) async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final tasks = await widget.taskRepository.getTasks(
        includeArchived: _includeArchived,
      );
      final statuses = await widget.taskRepository.getStatuses();
      final activeSession = await widget.sessionRepository.getActiveSession();
      final selectedTaskId =
          tasks.any(
            (task) => task.id == _selectedTaskId && _matchesTaskFilters(task),
          )
          ? _selectedTaskId
          : null;
      final selectedTask = selectedTaskId == null
          ? null
          : tasks.firstWhere((task) => task.id == selectedTaskId);
      final sessionHistory = selectedTask == null
          ? const <SessionRecord>[]
          : await widget.sessionRepository.getSessionsForTask(selectedTask.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _tasks = tasks;
        _statuses = statuses;
        _selectedTaskId = selectedTaskId;
        _activeSession = activeSession;
        _sessionHistory = sessionHistory;
        _isLoading = false;
        _loadError = null;
        if (syncEditor) {
          _titleController.text = selectedTask?.title ?? '';
          _noteController.text = selectedTask?.note ?? '';
          _projectController.text = selectedTask?.projectName ?? '';
          _tagsController.text = selectedTask?.tags.join(', ') ?? '';
        }
        if (_projectFilter != null &&
            !tasks.any((task) => task.projectName == _projectFilter)) {
          _projectFilter = null;
        }
        if (_tagFilter != null &&
            !tasks.any((task) => task.tags.contains(_tagFilter))) {
          _tagFilter = null;
        }
      });
      _updateDisplayTicker(activeSession);
    } on PersistenceException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = error.userMessage;
      });
      showPersistenceError(context, error.userMessage);
    }
  }

  Future<void> _runWrite(
    Future<void> Function() write, {
    bool syncEditor = true,
  }) async {
    try {
      await write();
      await _load(syncEditor: syncEditor);
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on TaskNotFoundException {
      _showMessage('That task is no longer available. Refresh and try again.');
      await _load();
    } on StateError catch (error) {
      _showMessage(error.message.toString());
      await _load();
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The value is not valid.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _updateDisplayTicker(SessionRecord? session) {
    if (session?.status == SessionStatus.running) {
      _displayTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
        }
      });
      return;
    }
    _displayTicker?.cancel();
    _displayTicker = null;
  }

  Future<void> _createTask() async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) => const _CreateTaskDialog(),
    );
    if (title == null || !mounted) {
      return;
    }
    try {
      final task = await widget.taskRepository.createTask(title: title);
      _selectedTaskId = task.id;
      await _load();
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on StateError catch (error) {
      _showMessage(error.message.toString());
    }
  }

  Future<void> _selectTask(TaskRecord task) async {
    setState(() {
      _selectedTaskId = task.id;
      _titleController.text = task.title;
      _noteController.text = task.note;
      _projectController.text = task.projectName ?? '';
      _tagsController.text = task.tags.join(', ');
    });
    try {
      final history = await widget.sessionRepository.getSessionsForTask(
        task.id,
      );
      if (mounted && _selectedTaskId == task.id) {
        setState(() => _sessionHistory = history);
      }
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    }
  }

  Future<void> _deleteSelectedTask() async {
    final task = _selectedTask;
    if (task == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task permanently?'),
        content: Text(
          '“${task.title}” and its note will be deleted. Focus-session history '
          'will be retained under deleted tasks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _runWrite(() => widget.taskRepository.deleteTask(task.id));
    }
  }

  Future<void> _startSession(TaskRecord task) async {
    final activeSession = _activeSession;
    if (activeSession?.status == SessionStatus.running) {
      _showMessage(
        'Pause or finish the running session before starting another.',
      );
      return;
    }
    if (activeSession != null && activeSession.taskId != task.id) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Start a session for another task?'),
          content: Text(
            '“${activeSession.taskTitle}” will remain paused while this session runs.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start session'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }

    final targetSeconds = _selectedSessionMode == SessionMode.stopwatch
        ? null
        : int.tryParse(_countdownSecondsController.text.trim());
    if (_selectedSessionMode != SessionMode.stopwatch &&
        (targetSeconds == null || targetSeconds <= 0)) {
      _showMessage('Enter a positive duration in seconds.');
      return;
    }

    await _runWrite(() async {
      await widget.sessionRepository.startSession(
        taskId: task.id,
        taskTitle: task.title,
        mode: _selectedSessionMode,
        targetSeconds: targetSeconds,
      );
    });
  }

  Future<void> _discardSession(SessionRecord session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this session?'),
        content: const Text(
          'The elapsed time will be permanently removed from session history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep session'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _runWrite(
        () => widget.sessionRepository.discardSession(session.id),
      );
    }
  }

  Future<void> _switchArchivedVisibility(bool includeArchived) async {
    setState(() {
      _includeArchived = includeArchived;
      _selectedTaskId = null;
    });
    await _load();
  }

  Future<void> _selectDueDate(TaskRecord task) async {
    final now = DateTime.now();
    final dueDate = await showDatePicker(
      context: context,
      initialDate: task.dueDate ?? now,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (dueDate != null) {
      await _runWrite(
        () => widget.taskRepository.updateTask(task.id, dueDate: dueDate),
      );
    }
  }

  Future<void> _selectReminder(TaskRecord task) async {
    final now = DateTime.now();
    final existingReminder = task.reminderAt;
    final reminderDate = await showDatePicker(
      context: context,
      initialDate: existingReminder ?? task.dueDate ?? now,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (reminderDate == null || !mounted) {
      return;
    }
    final reminderTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(existingReminder ?? now),
    );
    if (reminderTime == null || !mounted) {
      return;
    }
    await _runWrite(
      () => widget.taskRepository.updateTask(
        task.id,
        reminderAt: DateTime(
          reminderDate.year,
          reminderDate.month,
          reminderDate.day,
          reminderTime.hour,
          reminderTime.minute,
        ),
      ),
    );
  }

  Future<void> _saveTaskMetadata(TaskRecord task) => _runWrite(
    () => widget.taskRepository.updateTask(
      task.id,
      projectName: _projectController.text.trim().isEmpty
          ? null
          : _projectController.text,
      clearProject: _projectController.text.trim().isEmpty,
      tags: _tagsController.text.split(','),
    ),
  );

  void _setDateFilter(_TaskListFilter? filter) {
    if (filter == null) {
      return;
    }
    setState(() {
      _taskListFilter = filter;
      _clearSelectionIfFilteredOut();
    });
  }

  void _setProjectFilter(String? projectName) {
    setState(() {
      _projectFilter = projectName;
      _clearSelectionIfFilteredOut();
    });
  }

  void _setTagFilter(String? tagName) {
    setState(() {
      _tagFilter = tagName;
      _clearSelectionIfFilteredOut();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final taskList = SizedBox(
          width: constraints.maxWidth < 850 ? null : 300,
          height: constraints.maxWidth < 850 ? 260 : null,
          child: _buildTaskList(),
        );
        final details = _buildTaskDetails();
        if (constraints.maxWidth < 850) {
          return Column(
            children: [
              taskList,
              const Divider(height: 1),
              Expanded(child: details),
            ],
          );
        }
        return Row(
          children: [
            taskList,
            const VerticalDivider(width: 1),
            Expanded(child: details),
          ],
        );
      },
    );
  }

  Widget _buildTaskList() {
    final visibleTasks = _visibleTasks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tasks',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Create task',
                onPressed: _createTask,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        SwitchListTile(
          dense: true,
          title: const Text('Include archived'),
          value: _includeArchived,
          onChanged: _switchArchivedVisibility,
        ),
        if (_tasks.isNotEmpty)
          ExpansionTile(
            title: const Text('Filters'),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    DropdownButton<_TaskListFilter>(
                      key: const Key('task-date-filter'),
                      isExpanded: true,
                      value: _taskListFilter,
                      items: const [
                        DropdownMenuItem(
                          value: _TaskListFilter.all,
                          child: Text('All tasks'),
                        ),
                        DropdownMenuItem(
                          value: _TaskListFilter.today,
                          child: Text('Due today'),
                        ),
                        DropdownMenuItem(
                          value: _TaskListFilter.upcoming,
                          child: Text('Upcoming'),
                        ),
                        DropdownMenuItem(
                          value: _TaskListFilter.highPriority,
                          child: Text('High priority'),
                        ),
                      ],
                      onChanged: _setDateFilter,
                    ),
                    DropdownButton<String?>(
                      key: const Key('task-project-filter'),
                      isExpanded: true,
                      value: _projectFilter,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All projects'),
                        ),
                        for (final projectName in _projectNames)
                          DropdownMenuItem<String?>(
                            value: projectName,
                            child: Text(projectName),
                          ),
                      ],
                      onChanged: _setProjectFilter,
                    ),
                    DropdownButton<String?>(
                      key: const Key('task-tag-filter'),
                      isExpanded: true,
                      value: _tagFilter,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All tags'),
                        ),
                        for (final tagName in _tagNames)
                          DropdownMenuItem<String?>(
                            value: tagName,
                            child: Text(tagName),
                          ),
                      ],
                      onChanged: _setTagFilter,
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (_isLoading && _tasks.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_loadError != null)
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (_tasks.isEmpty)
          const Expanded(
            child: Center(child: Text('No tasks yet. Create one to begin.')),
          )
        else if (visibleTasks.isEmpty)
          const Expanded(
            child: Center(child: Text('No tasks match these filters.')),
          )
        else
          Expanded(
            child: ListView.builder(
              controller: _taskListScrollController,
              itemCount: visibleTasks.length,
              itemBuilder: (context, index) {
                final task = visibleTasks[index];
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
                return ListTile(
                  selected: task.id == _selectedTaskId,
                  leading: Icon(
                    task.isArchived
                        ? Icons.archive_outlined
                        : Icons.check_circle_outline,
                  ),
                  title: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(subtitle.join(' · ')),
                  onTap: () => _selectTask(task),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildTaskDetails() {
    final task = _selectedTask;
    if (task == null) {
      return const Center(child: Text('Select a task to view its details.'));
    }

    return ListView(
      key: const Key('task-details-scroll'),
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          key: const Key('task-title-field'),
          controller: _titleController,
          decoration: const InputDecoration(labelText: 'Task title'),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _saveTaskTitle(task),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              key: const Key('task-status-dropdown'),
              value: task.statusId,
              items: [
                for (final status in _statuses)
                  DropdownMenuItem(value: status.id, child: Text(status.name)),
              ],
              onChanged: (statusId) {
                if (statusId != null) {
                  _runWrite(
                    () => widget.taskRepository.updateTask(
                      task.id,
                      statusId: statusId,
                    ),
                  );
                }
              },
            ),
            DropdownButton<TaskPriority>(
              key: const Key('task-priority-dropdown'),
              value: task.priority,
              items: [
                for (final priority in TaskPriority.values)
                  DropdownMenuItem(
                    value: priority,
                    child: Text(priority.label),
                  ),
              ],
              onChanged: (priority) {
                if (priority != null) {
                  _runWrite(
                    () => widget.taskRepository.updateTask(
                      task.id,
                      priority: priority,
                    ),
                  );
                }
              },
            ),
            FilledButton.tonal(
              onPressed: () => _saveTaskTitle(task),
              child: const Text('Save title'),
            ),
            TextButton.icon(
              onPressed: () => _runWrite(
                () => widget.taskRepository.setArchived(
                  task.id,
                  archived: !task.isArchived,
                ),
              ),
              icon: Icon(
                task.isArchived ? Icons.unarchive : Icons.archive_outlined,
              ),
              label: Text(task.isArchived ? 'Restore' : 'Archive'),
            ),
            IconButton(
              tooltip: 'Delete task permanently',
              onPressed: _deleteSelectedTask,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Schedule and organization',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('task-due-date-button'),
              onPressed: () => _selectDueDate(task),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                task.dueDate == null
                    ? 'Set due date'
                    : 'Due ${_formatDate(task.dueDate!)}',
              ),
            ),
            if (task.dueDate != null)
              IconButton(
                tooltip: 'Clear due date',
                onPressed: () => _runWrite(
                  () => widget.taskRepository.updateTask(
                    task.id,
                    clearDueDate: true,
                  ),
                ),
                icon: const Icon(Icons.event_busy_outlined),
              ),
            OutlinedButton.icon(
              key: const Key('task-reminder-button'),
              onPressed: () => _selectReminder(task),
              icon: const Icon(Icons.notifications_outlined),
              label: Text(
                task.reminderAt == null
                    ? 'Set reminder'
                    : 'Reminder ${_formatReminder(task.reminderAt!)}',
              ),
            ),
            if (task.reminderAt != null)
              IconButton(
                tooltip: 'Clear reminder',
                onPressed: () => _runWrite(
                  () => widget.taskRepository.updateTask(
                    task.id,
                    clearReminderAt: true,
                  ),
                ),
                icon: const Icon(Icons.notifications_off_outlined),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('task-project-field'),
          controller: _projectController,
          decoration: const InputDecoration(labelText: 'Project'),
        ),
        TextField(
          key: const Key('task-tags-field'),
          controller: _tagsController,
          decoration: const InputDecoration(
            labelText: 'Tags',
            hintText: 'Separate tags with commas',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonal(
            key: const Key('save-task-metadata-button'),
            onPressed: () => _saveTaskMetadata(task),
            child: const Text('Save metadata'),
          ),
        ),
        const SizedBox(height: 16),
        Text('Notes', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        TextField(
          key: const Key('task-note-field'),
          controller: _noteController,
          onChanged: (_) => setState(() {}),
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Write Markdown notes for this task…',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonal(
            onPressed: () => _runWrite(
              () =>
                  widget.taskRepository.saveNote(task.id, _noteController.text),
              syncEditor: false,
            ),
            child: const Text('Save note'),
          ),
        ),
        const SizedBox(height: 12),
        Text('Preview', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        MarkdownNotePreview(markdown: _noteController.text),
        const Divider(height: 32),
        _buildSessionControls(task),
        const SizedBox(height: 16),
        Text('Session history', style: Theme.of(context).textTheme.titleMedium),
        if (_sessionHistory.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No sessions recorded for this task.'),
          )
        else
          for (final session in _sessionHistory)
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
                      session.id != _activeSession?.id
                  ? TextButton(
                      onPressed: () => _runWrite(
                        () =>
                            widget.sessionRepository.resumeSession(session.id),
                      ),
                      child: const Text('Resume'),
                    )
                  : null,
            ),
      ],
    );
  }

  Widget _buildSessionControls(TaskRecord selectedTask) {
    final activeSession = _activeSession;
    final elapsedSeconds = activeSession?.elapsedAt(DateTime.now()) ?? 0;
    final remainingSeconds = activeSession?.targetSeconds == null
        ? null
        : (activeSession!.targetSeconds! - elapsedSeconds).clamp(0, 1 << 31);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Focus session', style: Theme.of(context).textTheme.titleLarge),
        if (activeSession != null) ...[
          const SizedBox(height: 8),
          Text(
            'Session for ${activeSession.taskTitle} · ${activeSession.status.name}',
          ),
          const SizedBox(height: 4),
          Text(
            remainingSeconds == null
                ? _formatClock(elapsedSeconds)
                : _formatClock(remainingSeconds),
            key: const Key('session-clock'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          Wrap(
            spacing: 8,
            children: [
              if (activeSession.status == SessionStatus.running)
                OutlinedButton(
                  onPressed: () => _runWrite(
                    () =>
                        widget.sessionRepository.pauseSession(activeSession.id),
                  ),
                  child: const Text('Pause'),
                )
              else
                OutlinedButton(
                  onPressed: () => _runWrite(
                    () => widget.sessionRepository.resumeSession(
                      activeSession.id,
                    ),
                  ),
                  child: const Text('Resume'),
                ),
              FilledButton.tonal(
                onPressed: () => _runWrite(
                  () =>
                      widget.sessionRepository.finishSession(activeSession.id),
                ),
                child: const Text('Finish and record'),
              ),
              TextButton(
                onPressed: () => _discardSession(activeSession),
                child: const Text('Discard'),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<SessionMode>(
                key: const Key('session-mode-dropdown'),
                value: _selectedSessionMode,
                items: const [
                  DropdownMenuItem(
                    value: SessionMode.stopwatch,
                    child: Text('Stopwatch'),
                  ),
                  DropdownMenuItem(
                    value: SessionMode.countdown,
                    child: Text('Countdown'),
                  ),
                ],
                onChanged: (mode) {
                  if (mode != null) {
                    setState(() => _selectedSessionMode = mode);
                  }
                },
              ),
              if (_selectedSessionMode == SessionMode.countdown)
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _countdownSecondsController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (seconds)',
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => _startSession(selectedTask),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start session'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _saveTaskTitle(TaskRecord task) => _runWrite(
    () =>
        widget.taskRepository.updateTask(task.id, title: _titleController.text),
  );

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _formatReminder(DateTime value) =>
      '${_formatDate(value)} ${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  String _formatClock(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${remainingSeconds.toString().padLeft(2, '0')}';
  }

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

class _CreateTaskDialog extends StatefulWidget {
  const _CreateTaskDialog();

  @override
  State<_CreateTaskDialog> createState() => _CreateTaskDialogState();
}

class _CreateTaskDialogState extends State<_CreateTaskDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Create task'),
    content: TextField(
      autofocus: true,
      controller: _controller,
      decoration: const InputDecoration(labelText: 'Task title'),
      onSubmitted: (_) => _create(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _create, child: const Text('Create')),
    ],
  );

  void _create() {
    final title = _controller.text.trim();
    if (title.isNotEmpty) {
      Navigator.pop(context, title);
    }
  }
}
