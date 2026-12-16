import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/persistence_error_presenter.dart';
import '../persistence/local_database.dart';
import '../sessions/session_coordinator.dart';
import '../sessions/session_repository.dart';
import '../sessions/session_settings_repository.dart';
import 'markdown_note_editor.dart';
import 'task_repository.dart';
import 'task_title_shortcut_parser.dart';

enum _TaskListFilter { all, today, upcoming, highPriority }

enum TaskWorkspaceSection { today, inbox, highPriority, projects }

enum _CompactWorkspacePane { tasks, details }

enum _TaskEditorAction { archive, delete }

class TaskWorkspace extends StatefulWidget {
  const TaskWorkspace({
    required this.taskRepository,
    required this.sessionCoordinator,
    this.section = TaskWorkspaceSection.inbox,
    super.key,
  });

  final TaskStore taskRepository;
  final SessionCoordinator sessionCoordinator;
  final TaskWorkspaceSection section;

  @override
  State<TaskWorkspace> createState() => _TaskWorkspaceState();
}

class _TaskWorkspaceState extends State<TaskWorkspace> {
  final _titleController = TextEditingController();
  final _noteController = MarkdownNoteEditingController();
  final _noteFocusNode = FocusNode();
  final _projectController = TextEditingController();
  final _tagsController = TextEditingController();
  final _countdownSecondsController = TextEditingController(text: '1500');
  final _workDurationMinutesController = TextEditingController(text: '25');
  final _shortBreakMinutesController = TextEditingController(text: '5');
  final _longBreakMinutesController = TextEditingController(text: '15');
  final _longBreakIntervalController = TextEditingController(text: '4');
  final _taskListScrollController = ScrollController();
  List<TaskRecord> _tasks = [];
  List<TaskStatus> _statuses = [];
  List<SessionRecord> _sessionHistory = [];
  List<SessionRecord> _recentSessions = [];
  SessionRecord? _activeSession;
  SessionMode? _recommendedNextMode;
  SessionCompletion? _pendingStartupCompletion;
  int? _selectedTaskId;
  _CompactWorkspacePane _compactWorkspacePane = _CompactWorkspacePane.tasks;
  SessionMode _selectedSessionMode = SessionMode.stopwatch;
  bool _includeArchived = false;
  _TaskListFilter _taskListFilter = _TaskListFilter.all;
  String? _projectFilter;
  String? _tagFilter;
  bool _isLoading = true;
  String? _loadError;
  Timer? _displayTicker;
  Timer? _noteSaveTimer;
  bool _hasReconciledOnLaunch = false;
  bool _isCheckingSessionExpiry = false;
  Future<bool>? _noteSaveInFlight;
  bool _isNoteDirty = false;
  bool _isSavingNote = false;
  String? _noteSaveError;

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

  String get _sectionTitle => switch (widget.section) {
    TaskWorkspaceSection.today => 'Today',
    TaskWorkspaceSection.inbox => 'Inbox',
    TaskWorkspaceSection.highPriority => 'High Priority',
    TaskWorkspaceSection.projects => 'Projects',
  };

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
    final matchesSection = switch (widget.section) {
      TaskWorkspaceSection.today =>
        task.dueDate != null &&
            _dateOnly(task.dueDate!).isAtSameMomentAs(today),
      TaskWorkspaceSection.inbox => true,
      TaskWorkspaceSection.highPriority => task.priority == TaskPriority.high,
      TaskWorkspaceSection.projects => task.projectName != null,
    };
    final matchesDateFilter = switch (_taskListFilter) {
      _TaskListFilter.all => true,
      _TaskListFilter.today =>
        task.dueDate != null &&
            _dateOnly(task.dueDate!).isAtSameMomentAs(today),
      _TaskListFilter.upcoming =>
        task.dueDate != null && _dateOnly(task.dueDate!).isAfter(today),
      _TaskListFilter.highPriority => task.priority == TaskPriority.high,
    };
    return matchesSection &&
        matchesDateFilter &&
        (_projectFilter == null || task.projectName == _projectFilter) &&
        (_tagFilter == null || task.tags.contains(_tagFilter));
  }

  void _clearSelectionIfFilteredOut() {
    final selectedTask = _selectedTask;
    if (selectedTask != null && !_matchesTaskFilters(selectedTask)) {
      _noteSaveTimer?.cancel();
      _selectedTaskId = null;
      _sessionHistory = const [];
      _titleController.clear();
      _noteController.clear();
      _isNoteDirty = false;
      _noteSaveError = null;
      _projectController.clear();
      _tagsController.clear();
    }
  }

  @override
  void initState() {
    super.initState();
    _noteFocusNode.addListener(_handleNoteFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_load());
      }
    });
  }

  @override
  void didUpdateWidget(covariant TaskWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) {
      unawaited(_handleSectionChanged(widget.section));
    }
  }

  Future<void> _handleSectionChanged(TaskWorkspaceSection section) async {
    final noteSaved = await _flushNoteBeforeLeaving();
    if (!mounted || section != widget.section) {
      return;
    }
    setState(() {
      _taskListFilter = _TaskListFilter.all;
      _projectFilter = null;
      _tagFilter = null;
      if (noteSaved) {
        _clearSelectionIfFilteredOut();
      }
      if (section != TaskWorkspaceSection.inbox) {
        _recentSessions = const [];
      }
    });
    if (section == TaskWorkspaceSection.inbox) {
      await _loadRecentSessions();
    }
  }

  Future<void> _loadRecentSessions() async {
    if (widget.section != TaskWorkspaceSection.inbox) {
      return;
    }
    try {
      final sessions = await widget.sessionCoordinator.getRecentSessions();
      if (mounted && widget.section == TaskWorkspaceSection.inbox) {
        setState(() => _recentSessions = sessions);
      }
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    }
  }

  @override
  void dispose() {
    _displayTicker?.cancel();
    _noteSaveTimer?.cancel();
    _noteFocusNode
      ..removeListener(_handleNoteFocusChanged)
      ..dispose();
    _titleController.dispose();
    _noteController.dispose();
    _projectController.dispose();
    _tagsController.dispose();
    _countdownSecondsController.dispose();
    _workDurationMinutesController.dispose();
    _shortBreakMinutesController.dispose();
    _longBreakMinutesController.dispose();
    _longBreakIntervalController.dispose();
    _taskListScrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool syncEditor = true}) async {
    final previousSelectedTaskId = _selectedTaskId;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      if (!_hasReconciledOnLaunch) {
        _pendingStartupCompletion = await widget.sessionCoordinator
            .reconcileOnLaunch();
        _hasReconciledOnLaunch = true;
      }
      final pomodoroSettings = await widget.sessionCoordinator.loadSettings();
      final tasks = await widget.taskRepository.getTasks(
        includeArchived: _includeArchived,
      );
      final statuses = await widget.taskRepository.getStatuses();
      final activeSession = await widget.sessionCoordinator.getActiveSession();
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
          : await widget.sessionCoordinator.getSessionsForTask(selectedTask.id);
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
        _syncPomodoroSettingControllers(pomodoroSettings);
        if (syncEditor) {
          _titleController.text = selectedTask?.title ?? '';
          if (!_isNoteDirty || selectedTask?.id != previousSelectedTaskId) {
            _noteController.text = selectedTask?.note ?? '';
            _isNoteDirty = false;
            _noteSaveError = null;
          }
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
      if (widget.section == TaskWorkspaceSection.inbox) {
        unawaited(_loadRecentSessions());
      }
      final startupCompletion = _pendingStartupCompletion;
      if (startupCompletion != null) {
        _pendingStartupCompletion = null;
        _applyCompletion(startupCompletion, recovered: true);
      }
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
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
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

  void _handleNoteChanged(int taskId) {
    setState(() {
      _isNoteDirty = true;
      _noteSaveError = null;
    });
    _noteSaveTimer?.cancel();
    _noteSaveTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(_saveNote(taskId)),
    );
  }

  void _handleNoteFocusChanged() {
    final taskId = _selectedTaskId;
    if (!_noteFocusNode.hasFocus && _isNoteDirty && taskId != null) {
      unawaited(_saveNote(taskId));
    }
  }

  Future<bool> _flushNoteBeforeLeaving() async {
    _noteSaveTimer?.cancel();
    final taskId = _selectedTaskId;
    if (taskId == null || !_isNoteDirty) {
      return true;
    }
    return _saveNote(taskId);
  }

  Future<bool> _saveNote(int taskId) async {
    _noteSaveTimer?.cancel();
    if (taskId != _selectedTaskId || !_isNoteDirty) {
      return true;
    }

    final currentSave = _noteSaveInFlight;
    if (currentSave != null) {
      final saved = await currentSave;
      if (!mounted) {
        return saved;
      }
      if (!saved) {
        return false;
      }
      if (taskId != _selectedTaskId || !_isNoteDirty) {
        return true;
      }
      return _saveNote(taskId);
    }

    final markdown = _noteController.text;
    setState(() {
      _isSavingNote = true;
      _noteSaveError = null;
    });
    final saveOperation = _persistNoteSnapshot(taskId, markdown);
    _noteSaveInFlight = saveOperation;
    final saved = await saveOperation;
    if (identical(_noteSaveInFlight, saveOperation)) {
      _noteSaveInFlight = null;
    }
    if (!mounted) {
      return saved;
    }
    if (saved && taskId == _selectedTaskId && _isNoteDirty) {
      return _saveNote(taskId);
    }
    return saved;
  }

  Future<bool> _persistNoteSnapshot(int taskId, String markdown) async {
    try {
      await widget.taskRepository.saveNote(taskId, markdown);
      if (!mounted) {
        return true;
      }
      setState(() {
        _isSavingNote = false;
        _noteSaveError = null;
        if (_noteController.text == markdown) {
          _isNoteDirty = false;
        }
        final taskIndex = _tasks.indexWhere((task) => task.id == taskId);
        if (taskIndex >= 0) {
          final task = _tasks[taskIndex];
          _tasks[taskIndex] = TaskRecord(
            id: task.id,
            title: task.title,
            statusId: task.statusId,
            statusName: task.statusName,
            priority: task.priority,
            note: markdown,
            isArchived: task.isArchived,
            dueDate: task.dueDate,
            reminderAt: task.reminderAt,
            projectName: task.projectName,
            tags: task.tags,
          );
        }
      });
      return true;
    } on PersistenceException catch (error) {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        showPersistenceError(context, error.userMessage);
      }
      return false;
    } on TaskNotFoundException {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        _showMessage(
          'That task is no longer available. Refresh and try again.',
        );
      }
      return false;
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
      _displayTicker ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_refreshSessionTimer()),
      );
      return;
    }
    _displayTicker?.cancel();
    _displayTicker = null;
  }

  Future<void> _refreshSessionTimer() async {
    if (_isCheckingSessionExpiry) {
      return;
    }
    _isCheckingSessionExpiry = true;
    try {
      final completion = await widget.sessionCoordinator.checkForCompletion();
      if (completion != null) {
        await _load();
        _applyCompletion(completion);
      } else if (mounted) {
        setState(() {});
      }
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } finally {
      _isCheckingSessionExpiry = false;
    }
  }

  void _applyCompletion(
    SessionCompletion completion, {
    bool recovered = false,
  }) {
    if (!mounted) {
      return;
    }
    setState(() {
      _activeSession = null;
      _recommendedNextMode = completion.recommendedNextMode;
      if (completion.recommendedNextMode != null) {
        _selectedSessionMode = completion.recommendedNextMode!;
      }
    });
    final message = recovered
        ? 'A session completed while you were away.'
        : '${_sessionModeLabel(completion.session.mode)} completed.';
    final nextMode = completion.recommendedNextMode;
    _showMessage(
      nextMode == null
          ? message
          : '$message Next: ${_sessionModeLabel(nextMode)}. Start it when ready.',
    );
  }

  void _syncPomodoroSettingControllers(PomodoroSettings settings) {
    _workDurationMinutesController.text = (settings.workDurationSeconds ~/ 60)
        .toString();
    _shortBreakMinutesController.text =
        (settings.shortBreakDurationSeconds ~/ 60).toString();
    _longBreakMinutesController.text = (settings.longBreakDurationSeconds ~/ 60)
        .toString();
    _longBreakIntervalController.text = settings.longBreakInterval.toString();
  }

  Future<void> _createTask() async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) => _CreateTaskDialog(existingProjects: _projectNames),
    );
    if (title == null || !mounted) {
      return;
    }
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
    final parsedTitle = const TaskTitleShortcutParser().parse(
      title,
      now: DateTime.now(),
      existingProjects: _projectNames,
    );
    if (parsedTitle.title.isEmpty) {
      _showMessage('Add a task name before the shortcuts.');
      return;
    }
    try {
      final task = await widget.taskRepository.createTask(
        title: parsedTitle.title,
        priority: parsedTitle.priority ?? TaskPriority.medium,
        dueDate: parsedTitle.dueDate,
        projectName: parsedTitle.projectName,
      );
      _selectedTaskId = task.id;
      _compactWorkspacePane = _CompactWorkspacePane.details;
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
    if (task.id == _selectedTaskId) {
      return;
    }
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _selectedTaskId = task.id;
      _compactWorkspacePane = _CompactWorkspacePane.details;
      _titleController.text = task.title;
      _noteController.text = task.note;
      _isNoteDirty = false;
      _noteSaveError = null;
      _projectController.text = task.projectName ?? '';
      _tagsController.text = task.tags.join(', ');
    });
    try {
      final history = await widget.sessionCoordinator.getSessionsForTask(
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
      if (!await _flushNoteBeforeLeaving()) {
        return;
      }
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

    final targetSeconds = _selectedSessionMode == SessionMode.countdown
        ? int.tryParse(_countdownSecondsController.text.trim())
        : null;
    if (_selectedSessionMode == SessionMode.countdown &&
        (targetSeconds == null || targetSeconds <= 0)) {
      _showMessage('Enter a positive duration in seconds.');
      return;
    }

    await _runWrite(() async {
      await widget.sessionCoordinator.startSession(
        taskId: task.id,
        taskTitle: task.title,
        mode: _selectedSessionMode,
        targetSeconds: targetSeconds,
      );
      _recommendedNextMode = null;
    });
  }

  Future<void> _pauseSession(int sessionId) async {
    SessionCompletion? completion;
    await _runWrite(() async {
      completion = await widget.sessionCoordinator.pauseSession(sessionId);
    });
    if (completion != null) {
      _applyCompletion(completion!);
    }
  }

  Future<void> _savePomodoroSettings() async {
    final workMinutes = int.tryParse(
      _workDurationMinutesController.text.trim(),
    );
    final shortBreakMinutes = int.tryParse(
      _shortBreakMinutesController.text.trim(),
    );
    final longBreakMinutes = int.tryParse(
      _longBreakMinutesController.text.trim(),
    );
    final longBreakInterval = int.tryParse(
      _longBreakIntervalController.text.trim(),
    );
    if (workMinutes == null ||
        shortBreakMinutes == null ||
        longBreakMinutes == null ||
        longBreakInterval == null ||
        workMinutes <= 0 ||
        shortBreakMinutes <= 0 ||
        longBreakMinutes <= 0 ||
        longBreakInterval <= 0) {
      _showMessage('Enter positive whole minutes and a positive cycle length.');
      return;
    }

    final settings = PomodoroSettings(
      workDurationSeconds: workMinutes * 60,
      shortBreakDurationSeconds: shortBreakMinutes * 60,
      longBreakDurationSeconds: longBreakMinutes * 60,
      longBreakInterval: longBreakInterval,
    );
    try {
      await widget.sessionCoordinator.saveSettings(settings);
      if (mounted) {
        _showMessage('Pomodoro settings saved.');
      }
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    }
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
        () => widget.sessionCoordinator.discardSession(session.id),
      );
    }
  }

  Future<void> _switchArchivedVisibility(bool includeArchived) async {
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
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

  Future<void> _setDateFilter(_TaskListFilter? filter) async {
    if (filter == null) {
      return;
    }
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
    setState(() {
      _taskListFilter = filter;
      _clearSelectionIfFilteredOut();
    });
  }

  Future<void> _setProjectFilter(String? projectName) async {
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
    setState(() {
      _projectFilter = projectName;
      _clearSelectionIfFilteredOut();
    });
  }

  Future<void> _setTagFilter(String? tagName) async {
    if (!await _flushNoteBeforeLeaving()) {
      return;
    }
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
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: SegmentedButton<_CompactWorkspacePane>(
                  key: const Key('compact-workspace-switcher'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _CompactWorkspacePane.tasks,
                      label: Text('Tasks'),
                      icon: Icon(Icons.checklist_rounded),
                    ),
                    ButtonSegment(
                      value: _CompactWorkspacePane.details,
                      label: Text('Details'),
                      icon: Icon(Icons.subject_rounded),
                    ),
                  ],
                  selected: {_compactWorkspacePane},
                  onSelectionChanged: (selection) async {
                    final pane = selection.first;
                    if (pane == _CompactWorkspacePane.tasks &&
                        !await _flushNoteBeforeLeaving()) {
                      return;
                    }
                    if (mounted) {
                      setState(() => _compactWorkspacePane = pane);
                    }
                  },
                ),
              ),
              Expanded(
                child: _compactWorkspacePane == _CompactWorkspacePane.tasks
                    ? taskList
                    : details,
              ),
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
    final colorScheme = Theme.of(context).colorScheme;
    final emptyTaskItemCount = visibleTasks.isEmpty ? 1 : 0;
    final recentSessionItemCount = widget.section == TaskWorkspaceSection.inbox
        ? _recentSessions.isEmpty
              ? 2
              : _recentSessions.length + 1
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
                      _sectionTitle,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${visibleTasks.length} in view',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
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
        else
          Expanded(
            child: ListView.builder(
              controller: _taskListScrollController,
              itemCount:
                  emptyTaskItemCount +
                  visibleTasks.length +
                  recentSessionItemCount,
              itemBuilder: (context, index) {
                if (emptyTaskItemCount > 0 && index == 0) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        _tasks.isEmpty
                            ? 'No tasks yet. Create one to begin.'
                            : 'No tasks match these filters.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                final taskIndex = index - emptyTaskItemCount;
                if (taskIndex >= visibleTasks.length) {
                  final recentSessionIndex = taskIndex - visibleTasks.length;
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
                  if (_recentSessions.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.fromLTRB(20, 4, 12, 12),
                      child: Text('No recent sessions yet.'),
                    );
                  }
                  return _buildRecentSessionTile(
                    _recentSessions[recentSessionIndex - 1],
                  );
                }

                final task = visibleTasks[taskIndex];
                final isSelected = task.id == _selectedTaskId;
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Material(
                    color: isSelected
                        ? colorScheme.primaryContainer
                        : colorScheme.surface,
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
                      onTap: () => _selectTask(task),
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitle.join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildNoteBoard(int taskId) {
    final colorScheme = Theme.of(context).colorScheme;
    final saveStatus =
        _noteSaveError ??
        (_isSavingNote
            ? 'Saving…'
            : _isNoteDirty
            ? 'Unsaved changes'
            : 'Saved automatically');

    final editor = TextField(
      key: const Key('task-note-field'),
      controller: _noteController,
      focusNode: _noteFocusNode,
      onChanged: (_) => _handleNoteChanged(taskId),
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
                'Notes',
                Icons.sticky_note_2_outlined,
              ),
            ),
            Text(
              saveStatus,
              key: const Key('note-save-status'),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: _noteSaveError == null
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.error,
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

  Widget _buildRecentSessionTile(SessionRecord session) => Padding(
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
    ),
  );

  Widget _buildTaskDetails() {
    final task = _selectedTask;
    if (task == null) {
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
    return ListView(
      key: const Key('task-details-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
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
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  PopupMenuButton<_TaskEditorAction>(
                    key: const Key('task-actions-menu'),
                    tooltip: 'Task actions',
                    onSelected: (action) {
                      if (action == _TaskEditorAction.archive) {
                        _runWrite(
                          () => widget.taskRepository.setArchived(
                            task.id,
                            archived: !task.isArchived,
                          ),
                        );
                      } else {
                        _deleteSelectedTask();
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _TaskEditorAction.archive,
                        child: Row(
                          children: [
                            Icon(
                              task.isArchived
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                task.isArchived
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
                        value: _TaskEditorAction.delete,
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
                controller: _titleController,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  labelText: 'Task title',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _saveTaskTitle(task),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Status'),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const Key('task-status-dropdown'),
                          value: task.statusId,
                          isExpanded: true,
                          items: [
                            for (final status in _statuses)
                              DropdownMenuItem(
                                value: status.id,
                                child: Text(status.name),
                              ),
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
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Priority'),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<TaskPriority>(
                          key: const Key('task-priority-dropdown'),
                          value: task.priority,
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
                              _runWrite(
                                () => widget.taskRepository.updateTask(
                                  task.id,
                                  priority: priority,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  key: const Key('save-task-title-button'),
                  onPressed: () => _saveTaskTitle(task),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save title'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildNoteBoard(task.id),
        const SizedBox(height: 24),
        _buildSectionHeading(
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
        LayoutBuilder(
          builder: (context, constraints) {
            final projectField = TextField(
              key: const Key('task-project-field'),
              controller: _projectController,
              decoration: const InputDecoration(labelText: 'Project'),
            );
            final tagsField = TextField(
              key: const Key('task-tags-field'),
              controller: _tagsController,
              decoration: const InputDecoration(
                labelText: 'Tags',
                hintText: 'Separate tags with commas',
              ),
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
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonal(
            key: const Key('save-task-metadata-button'),
            onPressed: () => _saveTaskMetadata(task),
            child: const Text('Save metadata'),
          ),
        ),
        const Divider(height: 32),
        _buildSessionControls(task),
        const SizedBox(height: 16),
        _buildSectionHeading('Session history', Icons.history_rounded),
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
                            widget.sessionCoordinator.resumeSession(session.id),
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
    final colorScheme = Theme.of(context).colorScheme;
    final timerColor = activeSession == null
        ? colorScheme.surfaceContainerLow
        : colorScheme.primaryContainer;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: timerColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Focus session',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (activeSession != null)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(activeSession.status.name),
                ),
            ],
          ),
          if (activeSession != null) ...[
            const SizedBox(height: 12),
            Text(
              'Session for ${activeSession.taskTitle} · '
              '${_sessionModeLabel(activeSession.mode)}',
            ),
            const SizedBox(height: 4),
            Text(
              remainingSeconds == null
                  ? _formatClock(elapsedSeconds)
                  : _formatClock(remainingSeconds),
              key: const Key('session-clock'),
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (activeSession.status == SessionStatus.running)
                  OutlinedButton.icon(
                    onPressed: () => _pauseSession(activeSession.id),
                    icon: const Icon(Icons.pause_rounded),
                    label: const Text('Pause'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => _runWrite(
                      () => widget.sessionCoordinator.resumeSession(
                        activeSession.id,
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Resume'),
                  ),
                if (activeSession.status == SessionStatus.paused &&
                    activeSession.taskId != selectedTask.id)
                  FilledButton.tonal(
                    onPressed: () => _startSession(selectedTask),
                    child: const Text('Start for this task'),
                  ),
                FilledButton.tonal(
                  onPressed: () => _runWrite(
                    () => widget.sessionCoordinator.finishSession(
                      activeSession.id,
                    ),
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
            const SizedBox(height: 6),
            Text(
              _recommendedNextMode == null
                  ? 'Choose a mode and give this task your full attention.'
                  : 'Recommended next: '
                        '${_sessionModeLabel(_recommendedNextMode!)}. '
                        'Start when you are ready.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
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
                      value: SessionMode.pomodoroWork,
                      child: Text('Pomodoro work'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.shortBreak,
                      child: Text('Short break'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.longBreak,
                      child: Text('Long break'),
                    ),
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
                    width: 160,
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
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start session'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Material(
              color: colorScheme.surfaceContainerLow,
              child: _buildPomodoroSettings(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPomodoroSettings() => ExpansionTile(
    key: const Key('pomodoro-settings-expansion'),
    title: const Text('Pomodoro settings'),
    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          _pomodoroSettingField(
            key: const Key('pomodoro-work-minutes'),
            label: 'Work (minutes)',
            controller: _workDurationMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-short-break-minutes'),
            label: 'Short break (minutes)',
            controller: _shortBreakMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-long-break-minutes'),
            label: 'Long break (minutes)',
            controller: _longBreakMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-long-break-interval'),
            label: 'Long break after',
            controller: _longBreakIntervalController,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.tonal(
          key: const Key('save-pomodoro-settings'),
          onPressed: _savePomodoroSettings,
          child: const Text('Save Pomodoro settings'),
        ),
      ),
    ],
  );

  Widget _pomodoroSettingField({
    required Key key,
    required String label,
    required TextEditingController controller,
  }) => SizedBox(
    width: 150,
    child: TextField(
      key: key,
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _buildSectionHeading(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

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

class _CreateTaskDialog extends StatefulWidget {
  const _CreateTaskDialog({required this.existingProjects});

  final Iterable<String> existingProjects;

  @override
  State<_CreateTaskDialog> createState() => _CreateTaskDialogState();
}

class _CreateTaskDialogState extends State<_CreateTaskDialog> {
  late final _TaskTitleShortcutController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _TaskTitleShortcutController(
      existingProjects: widget.existingProjects,
    )..addListener(_handleTitleChanged);
  }

  void _handleTitleChanged() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_handleTitleChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsedTitle = _controller.parsedTitle;
    return AlertDialog(
      title: const Text('Create task'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            autofocus: true,
            controller: _controller,
            decoration: const InputDecoration(labelText: 'Task title'),
            onSubmitted: (_) => _create(),
          ),
          if (parsedTitle.shortcuts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: parsedTitle.shortcuts
                  .map((shortcut) => _buildShortcutBadge(context, shortcut))
                  .toList(),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _create, child: const Text('Create')),
      ],
    );
  }

  Widget _buildShortcutBadge(BuildContext context, TaskTitleShortcut shortcut) {
    final colorScheme = Theme.of(context).colorScheme;
    final icon = switch (shortcut.type) {
      TaskTitleShortcutType.dueDate => Icons.calendar_today_outlined,
      TaskTitleShortcutType.priority => Icons.flag_outlined,
      TaskTitleShortcutType.project => Icons.folder_outlined,
    };

    return Tooltip(
      message: shortcut.token,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: colorScheme.onSecondaryContainer),
              const SizedBox(width: 6),
              Text(
                shortcut.badgeLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _create() {
    final title = _controller.text.trim();
    if (title.isNotEmpty) {
      Navigator.pop(context, title);
    }
  }
}

class _TaskTitleShortcutController extends TextEditingController {
  _TaskTitleShortcutController({required Iterable<String> existingProjects})
    : existingProjects = List.unmodifiable(existingProjects);

  static const _parser = TaskTitleShortcutParser();

  final List<String> existingProjects;

  ParsedTaskTitle get parsedTitle => _parser.parse(
    text,
    now: DateTime.now(),
    existingProjects: existingProjects,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final shortcuts = parsedTitle.shortcuts;
    if (shortcuts.isEmpty ||
        (withComposing &&
            value.composing.isValid &&
            !value.composing.isCollapsed)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final highlightedStyle = style?.copyWith(
      backgroundColor: colorScheme.tertiaryContainer,
      color: colorScheme.onTertiaryContainer,
      fontWeight: FontWeight.w600,
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final shortcut in shortcuts) {
      if (cursor < shortcut.start) {
        spans.add(TextSpan(text: text.substring(cursor, shortcut.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(shortcut.start, shortcut.end),
          style: highlightedStyle,
        ),
      );
      cursor = shortcut.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: style, children: spans);
  }
}
