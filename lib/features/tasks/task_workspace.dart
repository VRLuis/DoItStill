import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../presentation/persistence_error_presenter.dart';
import '../persistence/local_database.dart';
import '../sessions/session_coordinator.dart';
import '../sessions/session_panel.dart';
import '../sessions/session_repository.dart';
import '../sessions/session_settings_repository.dart';
import 'markdown_note_editor.dart';
import 'task_details_pane.dart';
import 'task_list_pane.dart';
import 'task_repository.dart';
import 'task_title_shortcut_parser.dart';
import 'task_title_shortcut_badge.dart';
import 'project_workspace_pane.dart';

enum TaskWorkspaceSection { today, inbox, highPriority, projects, pomodoro }

class TaskWorkspace extends StatefulWidget {
  const TaskWorkspace({
    required this.taskRepository,
    required this.sessionCoordinator,
    this.section = TaskWorkspaceSection.inbox,
    this.quickCaptureGeneration = 0,
    super.key,
  });

  final TaskStore taskRepository;
  final SessionCoordinator sessionCoordinator;
  final TaskWorkspaceSection section;
  final int quickCaptureGeneration;

  @override
  State<TaskWorkspace> createState() => _TaskWorkspaceState();
}

class _TaskWorkspaceState extends State<TaskWorkspace> {
  final _titleController = _TaskTitleShortcutController(
    existingProjects: const [],
  );
  final _titleFocusNode = FocusNode();
  final _noteController = MarkdownNoteEditingController();
  final _noteFocusNode = FocusNode();
  final _projectController = TextEditingController();
  final _projectFocusNode = FocusNode();
  final _tagsController = TextEditingController();
  final _tagsFocusNode = FocusNode();
  final _countdownSecondsController = TextEditingController(text: '1500');
  final _workDurationMinutesController = TextEditingController(text: '25');
  final _shortBreakMinutesController = TextEditingController(text: '5');
  final _longBreakMinutesController = TextEditingController(text: '15');
  final _longBreakIntervalController = TextEditingController(text: '4');
  final _taskListScrollController = ScrollController();
  List<TaskRecord> _tasks = [];
  List<ProjectRecord> _projects = [];
  List<ProjectSectionRecord> _projectSections = [];
  List<TaskStatus> _statuses = [];
  List<SessionRecord> _sessionHistory = [];
  List<SessionRecord> _recentSessions = [];
  SessionRecord? _activeSession;
  SessionMode? _recommendedNextMode;
  String? _selectedTaskId;
  String? _selectedProjectId;
  String? _pomodoroTaskId;
  SessionMode _selectedSessionMode = SessionMode.stopwatch;
  bool _includeArchived = false;
  bool _isLoading = true;
  String? _loadError;
  Timer? _displayTicker;
  StreamSubscription<SessionStateUpdate>? _sessionStateSubscription;
  bool _hasReconciledOnLaunch = false;
  bool _isCheckingSessionExpiry = false;
  Future<bool>? _noteSaveInFlight;
  Future<bool>? _taskDetailsSaveInFlight;
  bool _isNoteDirty = false;
  bool _areTaskDetailsDirty = false;
  bool _isSavingNote = false;
  bool _isConfirmingVaultRefresh = false;
  String? _noteSaveError;
  StateSetter? _taskDetailsDialogSetState;

  TaskRecord? get _selectedTask {
    for (final task in _tasks) {
      if (task.id == _selectedTaskId) {
        return task;
      }
    }
    return null;
  }

  ProjectRecord? get _selectedProject {
    for (final project in _projects) {
      if (project.id == _selectedProjectId) {
        return project;
      }
    }
    return null;
  }

  TaskRecord? get _selectedPomodoroTask {
    for (final task in _tasks) {
      if (task.id == _pomodoroTaskId && !task.isArchived) {
        return task;
      }
    }
    return null;
  }

  List<TaskRecord> get _visibleTasks =>
      _tasks.where(_matchesWorkspaceSection).toList(growable: false);

  String get _sectionTitle => switch (widget.section) {
    TaskWorkspaceSection.today => 'Today',
    TaskWorkspaceSection.inbox => 'Inbox',
    TaskWorkspaceSection.highPriority => 'High Priority',
    TaskWorkspaceSection.projects => 'Projects',
    TaskWorkspaceSection.pomodoro => 'Pomodoro',
  };

  List<String> get _projectNames {
    final names = <String>{
      ..._projects.map((project) => project.name),
      ..._tasks.map((task) => task.projectName).whereType<String>(),
    }.toList();
    names.sort(
      (first, second) => first.toLowerCase().compareTo(second.toLowerCase()),
    );
    return names;
  }

  bool _matchesWorkspaceSection(TaskRecord task) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (widget.section) {
      TaskWorkspaceSection.today =>
        task.dueDate != null &&
            _dateOnly(task.dueDate!).isAtSameMomentAs(today),
      TaskWorkspaceSection.inbox => task.projectName == null,
      TaskWorkspaceSection.highPriority => task.priority == TaskPriority.high,
      TaskWorkspaceSection.projects =>
        _selectedProjectId != null && task.projectId == _selectedProjectId,
      TaskWorkspaceSection.pomodoro => false,
    };
  }

  void _clearSelectionIfOutsideSection() {
    final selectedTask = _selectedTask;
    if (selectedTask != null && !_matchesWorkspaceSection(selectedTask)) {
      _selectedTaskId = null;
      _sessionHistory = const [];
      _titleController.clear();
      _noteController.clear();
      _isNoteDirty = false;
      _areTaskDetailsDirty = false;
      _noteSaveError = null;
      _projectController.clear();
      _tagsController.clear();
    }
  }

  void _listenForSessionState() {
    _sessionStateSubscription = widget.sessionCoordinator.stateChanges.listen(
      _handleSessionStateUpdate,
      onError: _handleSessionStateError,
    );
  }

  void _handleSessionStateUpdate(SessionStateUpdate update) {
    if (!mounted) {
      return;
    }
    setState(() {
      _activeSession = update.snapshot.activeSession;
      _recommendedNextMode = update.snapshot.recommendedNextMode;
      final recommendedNextMode = update.completion?.recommendedNextMode;
      if (recommendedNextMode != null) {
        _selectedSessionMode = recommendedNextMode;
      }
    });
    _refreshTaskDetailsDialog();
    _updateDisplayTicker(update.snapshot.activeSession);
    final completion = update.completion;
    if (completion != null) {
      _applyCompletion(completion, recovered: update.recovered);
      if (!_isLoading) {
        unawaited(_load(syncEditor: false));
      }
    }
  }

  void _handleSessionStateError(Object error, StackTrace stackTrace) {
    if (mounted && error is PersistenceException) {
      showPersistenceError(context, error.userMessage);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.section == TaskWorkspaceSection.pomodoro) {
      _selectedSessionMode = SessionMode.pomodoroWork;
    }
    _titleFocusNode.addListener(_handleTitleFocusChanged);
    _projectFocusNode.addListener(_handleProjectFocusChanged);
    _tagsFocusNode.addListener(_handleTagsFocusChanged);
    _noteFocusNode.addListener(_handleNoteFocusChanged);
    _listenForSessionState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_load());
      }
    });
  }

  @override
  void didUpdateWidget(covariant TaskWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionCoordinator != widget.sessionCoordinator) {
      unawaited(_sessionStateSubscription?.cancel());
      _listenForSessionState();
    }
    if (oldWidget.section != widget.section) {
      unawaited(_handleSectionChanged(widget.section));
    }
    if (oldWidget.quickCaptureGeneration != widget.quickCaptureGeneration) {
      unawaited(_load(syncEditor: false));
    }
  }

  Future<void> _handleSectionChanged(TaskWorkspaceSection section) async {
    final changesSaved = await _flushTaskChangesBeforeLeaving();
    if (!mounted || section != widget.section) {
      return;
    }
    setState(() {
      if (changesSaved) {
        _clearSelectionIfOutsideSection();
      }
      if (section != TaskWorkspaceSection.inbox) {
        _recentSessions = const [];
      }
      if (section == TaskWorkspaceSection.pomodoro &&
          _selectedSessionMode != SessionMode.pomodoroWork &&
          _selectedSessionMode != SessionMode.shortBreak &&
          _selectedSessionMode != SessionMode.longBreak) {
        _selectedSessionMode = SessionMode.pomodoroWork;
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
    _taskDetailsDialogSetState = null;
    _displayTicker?.cancel();
    unawaited(_sessionStateSubscription?.cancel());
    _titleFocusNode
      ..removeListener(_handleTitleFocusChanged)
      ..dispose();
    _projectFocusNode
      ..removeListener(_handleProjectFocusChanged)
      ..dispose();
    _tagsFocusNode
      ..removeListener(_handleTagsFocusChanged)
      ..dispose();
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
        await widget.sessionCoordinator.reconcileOnLaunch();
        _hasReconciledOnLaunch = true;
      }
      await widget.taskRepository.refresh();
      final pomodoroSettings = await widget.sessionCoordinator.loadSettings();
      final projects = await widget.taskRepository.getProjects();
      final selectedProjectId =
          projects.any((project) => project.id == _selectedProjectId)
          ? _selectedProjectId
          : null;
      final projectSections = selectedProjectId == null
          ? const <ProjectSectionRecord>[]
          : await widget.taskRepository.getProjectSections(selectedProjectId);
      _selectedProjectId = selectedProjectId;
      final tasks = await widget.taskRepository.getTasks(
        includeArchived: _includeArchived,
      );
      final statuses = await widget.taskRepository.getStatuses();
      final activeSession = await widget.sessionCoordinator.getActiveSession();
      final selectedTaskId =
          tasks.any(
            (task) =>
                task.id == _selectedTaskId && _matchesWorkspaceSection(task),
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
        _projects = projects;
        _titleController.updateExistingProjects(_projectNames);
        _projectSections = projectSections;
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
        if (_pomodoroTaskId != null &&
            !tasks.any(
              (task) => task.id == _pomodoroTaskId && !task.isArchived,
            )) {
          _pomodoroTaskId = null;
        }
      });
      _refreshTaskDetailsDialog();
      _updateDisplayTicker(activeSession);
      if (widget.section == TaskWorkspaceSection.inbox) {
        unawaited(_loadRecentSessions());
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
    } on TaskStoreConflictException catch (error) {
      _setVaultLoadError(error.userMessage);
    } on FileSystemException catch (error) {
      _setVaultLoadError(
        'The Markdown vault could not be accessed: ${error.message}',
      );
    } on FormatException catch (error) {
      _setVaultLoadError(
        'The Markdown vault contains invalid data: ${error.message}',
      );
    }
  }

  void _setVaultLoadError(String message) {
    if (!mounted) {
      return;
    }
    setState(() {
      _isLoading = false;
      _loadError = message;
    });
    showPersistenceError(context, message);
  }

  Future<void> _refreshVault() async {
    if (_isLoading) {
      return;
    }
    if (_isNoteDirty || _areTaskDetailsDirty) {
      _isConfirmingVaultRefresh = true;
      bool? discardChanges;
      try {
        discardChanges = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard unsaved task changes?'),
            content: const Text(
              'Refreshing reloads tasks and notes from Markdown files. '
              'Unsaved changes in DoRightNow will be discarded.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('vault-refresh-discard-button'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Discard and refresh'),
              ),
            ],
          ),
        );
      } finally {
        _isConfirmingVaultRefresh = false;
      }
      if (discardChanges != true || !mounted) {
        return;
      }
      _isNoteDirty = false;
      _areTaskDetailsDirty = false;
      _noteSaveError = null;
    }
    await _load();
  }

  Future<void> _runWrite(
    Future<void> Function() write, {
    bool syncEditor = true,
  }) async {
    if (!await _flushTaskChangesBeforeLeaving()) {
      return;
    }
    try {
      await write();
      await _load(syncEditor: syncEditor);
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on TaskStoreConflictException catch (error) {
      _showVaultWriteError(error);
    } on FileSystemException catch (error) {
      _showVaultWriteError(error);
    } on FormatException catch (error) {
      _showVaultWriteError(error);
    } on TaskNotFoundException {
      _showMessage('That task is no longer available. Refresh and try again.');
      await _load();
    } on StateError catch (error) {
      _showMessage(error.message.toString());
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The value is not valid.');
    }
  }

  void _handleNoteChanged() {
    setState(() {
      _isNoteDirty = true;
      _noteSaveError = null;
    });
  }

  void _handleTaskFieldsChanged() {
    _areTaskDetailsDirty = true;
    _refreshTaskDetailsDialog();
  }

  void _handleTitleFocusChanged() =>
      _saveTaskDetailsOnFocusLoss(_titleFocusNode);

  void _handleProjectFocusChanged() =>
      _saveTaskDetailsOnFocusLoss(_projectFocusNode);

  void _handleTagsFocusChanged() => _saveTaskDetailsOnFocusLoss(_tagsFocusNode);

  void _saveTaskDetailsOnFocusLoss(FocusNode focusNode) {
    if (focusNode.hasFocus || _isConfirmingVaultRefresh) {
      return;
    }
    final taskId = _selectedTaskId;
    if (taskId != null && _areTaskDetailsDirty) {
      unawaited(_saveTaskDetails(taskId));
    }
  }

  Future<bool> _flushTaskChangesBeforeLeaving() async {
    if (!await _flushNoteBeforeLeaving()) {
      return false;
    }
    final taskId = _selectedTaskId;
    if (taskId == null || !_areTaskDetailsDirty) {
      return true;
    }
    return _saveTaskDetails(taskId);
  }

  Future<bool> _saveTaskDetails(String taskId) async {
    if (taskId != _selectedTaskId || !_areTaskDetailsDirty) {
      return true;
    }

    final currentSave = _taskDetailsSaveInFlight;
    if (currentSave != null) {
      final saved = await currentSave;
      if (!mounted) {
        return saved;
      }
      if (!saved) {
        return false;
      }
      if (taskId != _selectedTaskId || !_areTaskDetailsDirty) {
        return true;
      }
      return _saveTaskDetails(taskId);
    }

    final titleInput = _titleController.text;
    final parsedTitle = const TaskTitleShortcutParser().parse(
      titleInput,
      now: DateTime.now(),
      existingProjects: _projectNames,
    );
    if (parsedTitle.title.isEmpty) {
      _showMessage('Task title cannot be blank.');
      return false;
    }
    final projectInput = _projectController.text;
    final tagsInput = _tagsController.text;
    final projectName = parsedTitle.projectName ?? projectInput.trim();
    final saveOperation = _persistTaskDetailsSnapshot(
      taskId,
      titleInput: titleInput,
      parsedTitle: parsedTitle,
      projectInput: projectInput,
      tagsInput: tagsInput,
      projectName: projectName,
    );
    _taskDetailsSaveInFlight = saveOperation;
    late final bool saved;
    try {
      saved = await saveOperation;
    } finally {
      if (identical(_taskDetailsSaveInFlight, saveOperation)) {
        _taskDetailsSaveInFlight = null;
      }
    }
    if (!saved || !mounted) {
      return saved;
    }
    if (taskId != _selectedTaskId) {
      return true;
    }
    if (_areTaskDetailsDirty) {
      return _saveTaskDetails(taskId);
    }
    await _load(syncEditor: false);
    return true;
  }

  Future<bool> _persistTaskDetailsSnapshot(
    String taskId, {
    required String titleInput,
    required ParsedTaskTitle parsedTitle,
    required String projectInput,
    required String tagsInput,
    required String projectName,
  }) async {
    try {
      await widget.taskRepository.updateTask(
        taskId,
        title: parsedTitle.title,
        priority: parsedTitle.priority,
        dueDate: parsedTitle.dueDate,
        projectName: projectName.isEmpty ? null : projectName,
        clearProject: projectName.isEmpty,
        tags: tagsInput.split(','),
      );
      if (!mounted) {
        return true;
      }
      if (_titleController.text == titleInput &&
          _projectController.text == projectInput &&
          _tagsController.text == tagsInput) {
        _titleController.text = parsedTitle.title;
        _areTaskDetailsDirty = false;
      }
      return true;
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
      return false;
    } on TaskNotFoundException {
      _showMessage('That task is no longer available. Refresh and try again.');
      return false;
    } on StateError catch (error) {
      _showMessage(error.message.toString());
      return false;
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? 'The value is not valid.');
      return false;
    } on TaskStoreConflictException catch (error) {
      _showVaultWriteError(error);
      return false;
    } on FileSystemException catch (error) {
      _showVaultWriteError(error);
      return false;
    } on FormatException catch (error) {
      _showVaultWriteError(error);
      return false;
    }
  }

  void _handleNoteFocusChanged() {
    if (_isConfirmingVaultRefresh) {
      return;
    }
    final taskId = _selectedTaskId;
    if (!_noteFocusNode.hasFocus && _isNoteDirty && taskId != null) {
      unawaited(_saveNote(taskId));
    }
  }

  Future<bool> _flushNoteBeforeLeaving() async {
    final taskId = _selectedTaskId;
    if (taskId == null || !_isNoteDirty) {
      return true;
    }
    return _saveNote(taskId);
  }

  Future<bool> _saveNote(String taskId) async {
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
    _refreshTaskDetailsDialog();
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

  Future<bool> _persistNoteSnapshot(String taskId, String markdown) async {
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
      _refreshTaskDetailsDialog();
      return true;
    } on PersistenceException catch (error) {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        _refreshTaskDetailsDialog();
        showPersistenceError(context, error.userMessage);
      }
      return false;
    } on TaskNotFoundException {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        _refreshTaskDetailsDialog();
        _showMessage(
          'That task is no longer available. Refresh and try again.',
        );
      }
      return false;
    } on TaskStoreConflictException catch (error) {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = error.userMessage;
        });
        _refreshTaskDetailsDialog();
        _showVaultWriteError(error);
      }
      return false;
    } on FileSystemException catch (error) {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        _refreshTaskDetailsDialog();
        _showVaultWriteError(error);
      }
      return false;
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _isSavingNote = false;
          _noteSaveError = 'Could not save. Your note is still here.';
        });
        _refreshTaskDetailsDialog();
        _showVaultWriteError(error);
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

  void _showVaultWriteError(Object error) {
    final message = switch (error) {
      TaskStoreConflictException conflict => conflict.userMessage,
      FileSystemException fileError =>
        'The Markdown vault could not be accessed: ${fileError.message}',
      FormatException formatError =>
        'The Markdown vault contains invalid data: ${formatError.message}',
      _ => 'The change could not be saved to the Markdown vault.',
    };
    _showMessage(message);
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
      await widget.sessionCoordinator.checkForCompletion();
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

  Future<void> _createTask({
    String? projectId,
    String? projectSectionId,
  }) async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) => _CreateTaskDialog(existingProjects: _projectNames),
    );
    if (title == null || !mounted) {
      return;
    }
    if (!await _flushTaskChangesBeforeLeaving()) {
      return;
    }
    final now = DateTime.now();
    final parsedTitle = const TaskTitleShortcutParser().parse(
      title,
      now: now,
      existingProjects: _projectNames,
    );
    if (parsedTitle.title.isEmpty) {
      _showMessage('Add a task name before the shortcuts.');
      return;
    }
    try {
      final task = await widget.taskRepository.createTask(
        title: parsedTitle.title,
        priority:
            parsedTitle.priority ??
            (widget.section == TaskWorkspaceSection.highPriority
                ? TaskPriority.high
                : TaskPriority.medium),
        dueDate: parsedTitle.dueDate ?? _defaultDueDateForCurrentSection(now),
        projectName: projectId == null ? parsedTitle.projectName : null,
        projectId: projectId,
        projectSectionId: projectSectionId,
      );
      _selectedTaskId = task.id;
      await _load();
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on StateError catch (error) {
      _showMessage(error.message.toString());
    } on TaskStoreConflictException catch (error) {
      _showVaultWriteError(error);
    } on FileSystemException catch (error) {
      _showVaultWriteError(error);
    } on FormatException catch (error) {
      _showVaultWriteError(error);
    }
  }

  DateTime? _defaultDueDateForCurrentSection(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (widget.section == TaskWorkspaceSection.today) {
      return today;
    }
    return null;
  }

  Future<void> _createProject(String name) async {
    final duplicate = _projects.any(
      (project) => project.name.toLowerCase() == name.trim().toLowerCase(),
    );
    if (duplicate) {
      _showMessage('A project with this name already exists.');
      return;
    }
    try {
      final project = await widget.taskRepository.createProject(name: name);
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedProjectId = project.id;
      });
      await _load();
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on TaskStoreConflictException catch (error) {
      _showVaultWriteError(error);
    } on FileSystemException catch (error) {
      _showVaultWriteError(error);
    } on FormatException catch (error) {
      _showVaultWriteError(error);
    }
  }

  Future<void> _createProjectSection(String name) async {
    final project = _selectedProject;
    if (project == null) {
      return;
    }
    final duplicate = _projectSections.any(
      (section) => section.name.toLowerCase() == name.trim().toLowerCase(),
    );
    if (duplicate) {
      _showMessage('A section with this name already exists.');
      return;
    }
    await _runWrite(() async {
      await widget.taskRepository.createProjectSection(
        projectId: project.id,
        name: name,
      );
    });
  }

  Future<void> _renameProjectSection(
    ProjectSectionRecord section,
    String name,
  ) => _runWrite(
    () => widget.taskRepository.updateProjectSection(section.id, name: name),
  );

  Future<void> _deleteProjectSection(
    ProjectSectionRecord section,
    String? moveTasksToSectionId,
  ) => _runWrite(
    () => widget.taskRepository.deleteProjectSection(
      section.id,
      moveTasksToSectionId: moveTasksToSectionId,
    ),
  );

  Future<void> _deleteProject(ProjectRecord project) =>
      _runWrite(() => widget.taskRepository.deleteProject(project.id));

  Future<void> _selectProject(ProjectRecord project) async {
    if (_selectedProjectId == project.id ||
        !await _flushTaskChangesBeforeLeaving() ||
        !mounted) {
      return;
    }
    setState(() {
      _selectedProjectId = project.id;
      _clearSelectionIfOutsideSection();
    });
    await _load();
  }

  Future<void> _returnToProjectList() async {
    if (!await _flushTaskChangesBeforeLeaving() || !mounted) {
      return;
    }
    setState(() {
      _selectedProjectId = null;
      _projectSections = const [];
      _clearSelectionIfOutsideSection();
    });
  }

  Future<void> _setProjectView(ProjectViewMode viewMode) async {
    final project = _selectedProject;
    if (project == null || viewMode == project.viewMode) {
      return;
    }
    await _runWrite(
      () => widget.taskRepository.updateProjectView(
        project.id,
        viewMode: viewMode,
      ),
    );
  }

  Future<void> _moveTaskToProjectSection(
    TaskRecord task,
    ProjectSectionRecord section,
  ) => _runWrite(
    () =>
        widget.taskRepository.updateTask(task.id, projectSectionId: section.id),
  );

  Widget _buildProjectsWorkspace() {
    final project = _selectedProject;
    final listContent = project == null
        ? const SizedBox.shrink()
        : _buildCenteredContent(
            _buildTaskListPane(projectList: true),
            maxWidth: 760,
          );
    final kanbanContent = project == null
        ? const SizedBox.shrink()
        : _buildCenteredContent(
            ProjectKanbanBoard(
              project: project,
              sections: _projectSections,
              tasks: _visibleTasks,
              selectedTaskId: _selectedTaskId,
              onCreateSection: _createProjectSection,
              onRenameSection: _renameProjectSection,
              onDeleteSection: _deleteProjectSection,
              onCreateTask: (section) => _createTask(
                projectId: project.id,
                projectSectionId: section.id,
              ),
              onTaskSelected: _openTaskDetails,
              onTaskCompletionChanged: _toggleTaskCompletion,
              onTaskMoved: _moveTaskToProjectSection,
              onDeleteTask: _deleteTask,
            ),
            maxWidth: 1440,
          );

    final workspaceWidth = project?.viewMode == ProjectViewMode.kanban
        ? 1440.0
        : 760.0;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: workspaceWidth),
        child: ProjectWorkspacePane(
          projects: _projects,
          tasks: _tasks,
          selectedProject: project,
          view: project?.viewMode ?? ProjectViewMode.list,
          isLoading: _isLoading,
          loadError: _loadError,
          listContent: listContent,
          kanbanContent: kanbanContent,
          onProjectSelected: _selectProject,
          onProjectBack: _returnToProjectList,
          onViewChanged: _setProjectView,
          onCreateProject: _createProject,
          onDeleteProject: _deleteProject,
          onRetryLoad: _load,
          onRefresh: _refreshVault,
        ),
      ),
    );
  }

  Widget _buildCenteredContent(Widget content, {required double maxWidth}) =>
      Center(
        child: ConstrainedBox(
          key: const Key('centered-section-content'),
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: content,
        ),
      );

  Future<void> _selectTask(TaskRecord task) async {
    if (task.id == _selectedTaskId) {
      return;
    }
    if (!await _flushTaskChangesBeforeLeaving()) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _selectedTaskId = task.id;
      _titleController.text = task.title;
      _areTaskDetailsDirty = false;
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

  Future<void> _openTaskDetails(TaskRecord task) async {
    await _selectTask(task);
    if (!mounted) {
      return;
    }
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            void refreshDialog() {
              if (dialogContext.mounted) {
                setDialogState(() {});
              }
            }

            _taskDetailsDialogSetState = (rebuild) {
              if (dialogContext.mounted) {
                setDialogState(rebuild);
              }
            };
            final screenSize = MediaQuery.sizeOf(context);
            final dialogWidth = (screenSize.width - 48)
                .clamp(280.0, 1060.0)
                .toDouble();
            final dialogHeight = (screenSize.height - 48)
                .clamp(280.0, 880.0)
                .toDouble();
            return Dialog(
              key: const Key('task-details-dialog'),
              insetPadding: const EdgeInsets.all(24),
              child: SizedBox(
                width: dialogWidth,
                height: dialogHeight,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.description_outlined,
                              size: 18,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Task details',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          IconButton(
                            key: const Key('task-details-refresh'),
                            tooltip: 'Refresh vault',
                            onPressed: _isLoading ? null : _refreshVault,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                          IconButton(
                            key: const Key('task-details-close'),
                            tooltip: 'Close task details',
                            onPressed: () => _closeTaskDetails(dialogContext),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(
                      child: _buildTaskDetails(
                        dialogContext: dialogContext,
                        onDialogChanged: refreshDialog,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _taskDetailsDialogSetState = null;
    }
  }

  Future<void> _closeTaskDetails(BuildContext dialogContext) async {
    if (!await _flushTaskChangesBeforeLeaving()) {
      return;
    }
    if (dialogContext.mounted) {
      _taskDetailsDialogSetState = null;
      Navigator.of(dialogContext).pop();
    }
  }

  void _refreshTaskDetailsDialog() {
    _taskDetailsDialogSetState?.call(() {});
  }

  Future<void> _deleteSelectedTask() async {
    final task = _selectedTask;
    if (task != null) {
      await _deleteTask(task);
    }
  }

  Future<void> _deleteTask(TaskRecord task) async {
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
            key: const Key('task-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _runWrite(() => widget.taskRepository.deleteTask(task.id));
    }
  }

  Future<void> _startSession(TaskRecord? task, {String? successMessage}) async {
    final activeSession = _activeSession;
    if (activeSession?.status == SessionStatus.running) {
      _showMessage(
        'Pause or finish the running session before starting another.',
      );
      return;
    }
    if (activeSession != null && activeSession.taskId != task?.id) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            task == null
                ? 'Start a session without a task?'
                : 'Start a session for another task?',
          ),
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
        taskId: task?.id,
        taskTitle: task?.title ?? 'No task',
        mode: _selectedSessionMode,
        targetSeconds: targetSeconds,
      );
      _recommendedNextMode = null;
      if (successMessage != null) {
        _showMessage(successMessage);
      }
    });
  }

  Future<void> _quickPlayTask(TaskRecord task) async {
    await _selectTask(task);
    if (!mounted || _selectedTaskId != task.id) {
      return;
    }

    final activeSession = _activeSession;
    if (activeSession != null && activeSession.taskId == task.id) {
      _showMessage(
        activeSession.status == SessionStatus.running
            ? 'Timer already running for ${task.title}.'
            : 'A session for ${task.title} is paused.',
      );
      return;
    }
    await _startSession(task, successMessage: 'Started ${task.title}.');
  }

  Future<void> _toggleTaskCompletion(TaskRecord task, bool isCompleted) async {
    TaskStatus? targetStatus;
    if (isCompleted) {
      for (final status in _statuses) {
        if (status.id.toLowerCase() == 'done' ||
            status.name.trim().toLowerCase() == 'done') {
          targetStatus = status;
          break;
        }
      }
    } else {
      for (final status in _statuses) {
        if (status.id.toLowerCase() == 'todo' ||
            status.name.trim().toLowerCase() == 'to do') {
          targetStatus = status;
          break;
        }
      }
      targetStatus ??= _statuses.where((status) {
        return status.id.toLowerCase() != 'done' &&
            status.name.trim().toLowerCase() != 'done';
      }).firstOrNull;
    }
    if (targetStatus == null) {
      _showMessage(
        isCompleted
            ? 'A “Done” status is required to complete tasks.'
            : 'No active task status is available.',
      );
      return;
    }
    if (!await _flushTaskChangesBeforeLeaving()) {
      return;
    }
    try {
      await widget.taskRepository.updateTask(
        task.id,
        statusId: targetStatus.id,
      );
      if (isCompleted) {
        await _playTaskCompletionSound();
      }
      await _load(syncEditor: false);
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    } on TaskNotFoundException {
      _showMessage('That task is no longer available. Refresh and try again.');
      await _load();
    }
  }

  Future<void> _playTaskCompletionSound() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
    } on MissingPluginException {
      if (mounted) {
        _showMessage('Task completed, but the sound could not be played.');
      }
    } on PlatformException {
      if (mounted) {
        _showMessage('Task completed, but the sound could not be played.');
      }
    }
  }

  Future<void> _pauseSession(int sessionId) async {
    await _runWrite(() async {
      await widget.sessionCoordinator.pauseSession(sessionId);
    });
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
    if (!await _flushTaskChangesBeforeLeaving()) {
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

  @override
  Widget build(BuildContext context) {
    if (widget.section == TaskWorkspaceSection.pomodoro) {
      return _buildStandalonePomodoro();
    }
    if (widget.section == TaskWorkspaceSection.projects) {
      return _buildProjectsWorkspace();
    }
    return _buildCenteredContent(_buildTaskListPane(), maxWidth: 760);
  }

  Widget _buildStandalonePomodoro() {
    final pomodoroTasks = _tasks.where((task) => !task.isArchived);
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_rounded, color: colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pomodoro',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    key: const Key('pomodoro-refresh-button'),
                    tooltip: 'Refresh vault',
                    onPressed: _isLoading ? null : _refreshVault,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Start a focus interval on its own or attach it to a task.',
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String?>(
                key: const Key('pomodoro-task-selector'),
                initialValue: _selectedPomodoroTask?.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Task (optional)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('No task (standalone)'),
                  ),
                  for (final task in pomodoroTasks)
                    DropdownMenuItem<String?>(
                      value: task.id,
                      child: Text(task.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (taskId) => setState(() {
                  _pomodoroTaskId = taskId;
                }),
              ),
              const SizedBox(height: 16),
              _buildSessionControls(_selectedPomodoroTask, pomodoroOnly: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskListPane({bool projectList = false}) => TaskListPane(
    isInbox: widget.section == TaskWorkspaceSection.inbox,
    sectionTitle: projectList ? 'Tasks' : _sectionTitle,
    tasks: _visibleTasks,
    selectedTaskId: _selectedTaskId,
    includeArchived: _includeArchived,
    recentSessions: _recentSessions,
    isLoading: _isLoading,
    loadError: _loadError,
    scrollController: _taskListScrollController,
    groupTasksByProject: !projectList,
    onArchivedVisibilityChanged: _switchArchivedVisibility,
    onTaskSelected: _openTaskDetails,
    onQuickPlay: _quickPlayTask,
    onTaskCompletionChanged: _toggleTaskCompletion,
    onDeleteTask: _deleteTask,
    onCreateTask: () => _createTask(
      projectId: projectList ? _selectedProjectId : null,
      projectSectionId: projectList && _projectSections.isNotEmpty
          ? _projectSections.first.id
          : null,
    ),
    onRetryLoad: _load,
    onRefresh: _refreshVault,
    showRefresh: !projectList,
  );

  Widget _buildTaskDetails({
    required BuildContext dialogContext,
    required VoidCallback onDialogChanged,
  }) {
    final selectedTask = _selectedTask;
    final noteSaveStatus =
        _noteSaveError ??
        (_isSavingNote
            ? 'Saving…'
            : _isNoteDirty
            ? 'Unsaved changes'
            : 'Saved automatically');

    return TaskDetailsPane(
      task: selectedTask,
      taskDocumentLocation: selectedTask == null
          ? null
          : _taskDocumentLocation(selectedTask.id),
      statuses: _statuses,
      titleController: _titleController,
      titleFocusNode: _titleFocusNode,
      titleShortcuts: _titleController.parsedTitle.shortcuts,
      noteController: _noteController,
      noteFocusNode: _noteFocusNode,
      projectController: _projectController,
      projectFocusNode: _projectFocusNode,
      tagsController: _tagsController,
      tagsFocusNode: _tagsFocusNode,
      noteSaveStatus: noteSaveStatus,
      hasNoteSaveError: _noteSaveError != null,
      sessionHistory: _sessionHistory,
      activeSession: _activeSession,
      onTaskAction: (action) async {
        if (selectedTask == null) {
          return;
        }
        if (action == TaskEditorAction.archive) {
          await _runWrite(
            () => widget.taskRepository.setArchived(
              selectedTask.id,
              archived: !selectedTask.isArchived,
            ),
          );
        } else {
          await _deleteSelectedTask();
        }
        onDialogChanged();
        if (_selectedTask == null && dialogContext.mounted) {
          _taskDetailsDialogSetState = null;
          Navigator.of(dialogContext).pop();
        }
      },
      onTaskFieldsChanged: _handleTaskFieldsChanged,
      onSaveTaskFields: (task) => unawaited(_saveTaskDetails(task.id)),
      onStatusChanged: (statusId) {
        if (selectedTask != null) {
          _runAndRefreshDialog(
            () => _runWrite(
              () => widget.taskRepository.updateTask(
                selectedTask.id,
                statusId: statusId,
              ),
            ),
            onDialogChanged,
          );
        }
      },
      onPriorityChanged: (priority) {
        if (selectedTask != null) {
          _runAndRefreshDialog(
            () => _runWrite(
              () => widget.taskRepository.updateTask(
                selectedTask.id,
                priority: priority,
              ),
            ),
            onDialogChanged,
          );
        }
      },
      onNoteChanged: () {
        _handleNoteChanged();
        onDialogChanged();
      },
      onSelectDueDate: (task) =>
          _runAndRefreshDialog(() => _selectDueDate(task), onDialogChanged),
      onClearDueDate: (task) => _runWrite(
        () => widget.taskRepository.updateTask(task.id, clearDueDate: true),
      ).whenComplete(onDialogChanged),
      onSelectReminder: (task) =>
          _runAndRefreshDialog(() => _selectReminder(task), onDialogChanged),
      onClearReminder: (task) => _runWrite(
        () => widget.taskRepository.updateTask(task.id, clearReminderAt: true),
      ).whenComplete(onDialogChanged),
      onResumeSession: (sessionId) => _runAndRefreshDialog(
        () =>
            _runWrite(() => widget.sessionCoordinator.resumeSession(sessionId)),
        onDialogChanged,
      ),
    );
  }

  String? _taskDocumentLocation(String taskId) {
    final taskStore = widget.taskRepository;
    if (taskStore is TaskDocumentLocationProvider) {
      return (taskStore as TaskDocumentLocationProvider).taskDocumentLocation(
        taskId,
      );
    }
    return null;
  }

  Future<void> _runAndRefreshDialog(
    Future<void> Function() action,
    VoidCallback onDialogChanged,
  ) async {
    await action();
    onDialogChanged();
  }

  Widget _buildSessionControls(
    TaskRecord? selectedTask, {
    bool pomodoroOnly = false,
    VoidCallback? onDialogChanged,
  }) => SessionPanel(
    selectedTaskId: selectedTask?.id,
    activeSession: _activeSession,
    recommendedNextMode: _recommendedNextMode,
    selectedSessionMode: _selectedSessionMode,
    countdownSecondsController: _countdownSecondsController,
    workDurationMinutesController: _workDurationMinutesController,
    shortBreakMinutesController: _shortBreakMinutesController,
    longBreakMinutesController: _longBreakMinutesController,
    longBreakIntervalController: _longBreakIntervalController,
    onSessionModeChanged: (mode) {
      setState(() => _selectedSessionMode = mode);
      onDialogChanged?.call();
    },
    onStart: () => _runAndRefreshDialog(
      () => _startSession(selectedTask),
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    onPause: (sessionId) => _runAndRefreshDialog(
      () => _pauseSession(sessionId),
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    onResume: (sessionId) => _runAndRefreshDialog(
      () => _runWrite(() => widget.sessionCoordinator.resumeSession(sessionId)),
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    onFinish: (sessionId) => _runAndRefreshDialog(
      () => _runWrite(() => widget.sessionCoordinator.finishSession(sessionId)),
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    onDiscard: (session) => _runAndRefreshDialog(
      () => _discardSession(session),
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    onSavePomodoroSettings: () => _runAndRefreshDialog(
      _savePomodoroSettings,
      onDialogChanged ?? _refreshTaskDetailsDialog,
    ),
    pomodoroOnly: pomodoroOnly,
  );

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _sessionModeLabel(SessionMode mode) => switch (mode) {
    SessionMode.pomodoroWork => 'Pomodoro work',
    SessionMode.shortBreak => 'Short break',
    SessionMode.longBreak => 'Long break',
    SessionMode.stopwatch => 'Stopwatch',
    SessionMode.countdown => 'Countdown',
  };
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
            key: const Key('create-task-title-field'),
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
                  .map((shortcut) => TaskTitleShortcutBadge(shortcut: shortcut))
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

  List<String> existingProjects;

  void updateExistingProjects(Iterable<String> projects) {
    existingProjects = List.unmodifiable(projects);
  }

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
