import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/persistence_error_presenter.dart';
import '../persistence/local_database.dart';
import '../sessions/session_repository.dart';
import 'task_repository.dart';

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
  final _countdownSecondsController = TextEditingController(text: '1500');
  final _taskListScrollController = ScrollController();
  List<TaskRecord> _tasks = [];
  List<TaskStatus> _statuses = [];
  List<SessionRecord> _sessionHistory = [];
  SessionRecord? _activeSession;
  int? _selectedTaskId;
  SessionMode _selectedSessionMode = SessionMode.stopwatch;
  bool _includeArchived = false;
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
      final selectedTaskId = tasks.any((task) => task.id == _selectedTaskId)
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
        else
          Expanded(
            child: ListView.builder(
              controller: _taskListScrollController,
              itemCount: _tasks.length,
              itemBuilder: (context, index) {
                final task = _tasks[index];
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
                  subtitle: Text('${task.statusName} · ${task.priority.label}'),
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
        Text('Notes', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        TextField(
          key: const Key('task-note-field'),
          controller: _noteController,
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
