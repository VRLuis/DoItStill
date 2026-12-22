import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import 'markdown_task_codec.dart';
import 'task_repository.dart';

class MarkdownTaskStore implements TaskStore, TaskDocumentLocationProvider {
  factory MarkdownTaskStore({
    required Directory vaultDirectory,
    MarkdownTaskCodec codec = const MarkdownTaskCodec(),
    String Function()? idGenerator,
  }) => MarkdownTaskStore._(vaultDirectory, codec, idGenerator);

  MarkdownTaskStore._(this._vaultDirectory, this._codec, this._idGenerator);

  static const _defaultStatuses = [
    TaskStatus(id: 'todo', name: 'To do', sortOrder: 0),
    TaskStatus(id: 'in-progress', name: 'In progress', sortOrder: 1),
    TaskStatus(id: 'done', name: 'Done', sortOrder: 2),
  ];

  static const _defaultSectionNames = ['To do', 'In progress', 'Done'];

  final Directory _vaultDirectory;
  final MarkdownTaskCodec _codec;
  final String Function()? _idGenerator;
  final Random _random = Random.secure();
  final Map<String, String> _observedTaskContents = {};
  final Map<String, String> _observedProjectContents = {};
  final Map<String, String> _knownTaskPaths = {};
  _MarkdownVaultSnapshot? _cachedSnapshot;

  Directory get _tasksDirectory =>
      Directory(p.join(_vaultDirectory.path, 'Tasks'));

  Directory get _projectsDirectory =>
      Directory(p.join(_vaultDirectory.path, 'Projects'));

  File get _statusesFile =>
      File(p.join(_projectsDirectory.path, MarkdownTaskCodec.statusesFileName));

  @override
  Future<void> refresh() async {
    final snapshot = await _readVault();
    _cachedSnapshot = snapshot;
    _rememberSnapshot(snapshot);
  }

  Future<void> validateVault() async {
    final snapshot = await _readVault(
      initializeMissingFolders: false,
      initializeStatusesFile: false,
    );
    await _probeDirectoryWriteAccess(_vaultDirectory);
    for (final directory in [_tasksDirectory, _projectsDirectory]) {
      if (await directory.exists()) {
        await _probeDirectoryWriteAccess(directory);
      }
    }
    if (await _statusesFile.exists()) {
      await _probeFileWriteAccess(_statusesFile);
    }
    for (final path in snapshot.projectPaths.values) {
      await _probeFileWriteAccess(File(path));
    }
    for (final path in snapshot.taskPaths.values) {
      await _probeFileWriteAccess(File(path));
    }
  }

  Future<void> _probeDirectoryWriteAccess(Directory directory) async {
    final probeFile = File(
      p.join(
        directory.path,
        '.do-right-now-write-check-${_generateStableId()}.tmp',
      ),
    );
    try {
      await probeFile.create(exclusive: true);
      await probeFile.writeAsString('', flush: true);
    } finally {
      if (await probeFile.exists()) {
        await probeFile.delete();
      }
    }
  }

  Future<void> _probeFileWriteAccess(File file) async {
    final handle = await file.open(mode: FileMode.append);
    await handle.close();
  }

  Future<_MarkdownVaultSnapshot> _snapshotForRead() async {
    final cachedSnapshot = _cachedSnapshot;
    if (cachedSnapshot != null) {
      return cachedSnapshot;
    }
    final snapshot = await _readVault();
    _cachedSnapshot = snapshot;
    _rememberSnapshot(snapshot);
    return snapshot;
  }

  void _rememberSnapshot(_MarkdownVaultSnapshot snapshot) {
    _observedTaskContents
      ..clear()
      ..addEntries(
        snapshot.taskDocuments.entries.map(
          (entry) => MapEntry(entry.key, entry.value.sourceContent),
        ),
      );
    _knownTaskPaths
      ..clear()
      ..addAll(snapshot.taskPaths);
    _observedProjectContents
      ..clear()
      ..addEntries(
        snapshot.projectDocuments.entries.map(
          (entry) => MapEntry(entry.key, entry.value.sourceContent),
        ),
      );
  }

  @override
  String? taskDocumentLocation(String taskId) {
    final path = _knownTaskPaths[taskId];
    return path == null
        ? null
        : p.relative(path, from: _vaultDirectory.path).replaceAll('\\', '/');
  }

  @override
  Future<List<ProjectRecord>> getProjects() async {
    final snapshot = await _snapshotForRead();
    final projects = snapshot.projectsById.values.toList()
      ..sort((first, second) {
        final byName = first.name.toLowerCase().compareTo(
          second.name.toLowerCase(),
        );
        return byName != 0 ? byName : first.id.compareTo(second.id);
      });
    return List.unmodifiable(projects);
  }

  @override
  Future<ProjectRecord> createProject({required String name}) async {
    final normalizedName = _normalizeName(name, 'Project');
    final snapshot = await _readVault();
    _ensureUniqueProjectName(snapshot, normalizedName);
    final usedIds = snapshot.allIds;
    final projectId = _newStableId(usedIds);
    final project = ProjectRecord(id: projectId, name: normalizedName);
    final sections = [
      for (var index = 0; index < _defaultSectionNames.length; index++)
        ProjectSectionRecord(
          id: _newStableId(usedIds),
          projectId: projectId,
          name: _defaultSectionNames[index],
          sortOrder: index,
        ),
    ];
    final document = MarkdownProjectDocument(
      project: project,
      sections: sections,
      extraFields: const {},
      sectionExtraFields: const {},
      sourceContent: '',
    );
    final path = _projectPath(project.name, project.id);
    if (await File(path).exists()) {
      throw StateError('A Markdown file already exists for this project.');
    }
    await _writeProject(document, path);
    return project;
  }

  @override
  Future<void> updateProjectView(
    String projectId, {
    required ProjectViewMode viewMode,
  }) async {
    final snapshot = await _readVault();
    final document = _requireProject(snapshot, projectId);
    _ensureProjectUnchanged(snapshot, projectId);
    final updated = _copyProjectDocument(
      document,
      project: ProjectRecord(
        id: document.project.id,
        name: document.project.name,
        viewMode: viewMode,
      ),
    );
    await _writeProject(
      updated,
      snapshot.projectPaths[projectId]!,
      expectedContent: document.sourceContent,
    );
  }

  @override
  Future<void> deleteProject(String projectId) async {
    final snapshot = await _readVault();
    final document = _requireProject(snapshot, projectId);
    _ensureProjectUnchanged(snapshot, projectId);
    final assignedTasks = snapshot.tasksById.values
        .where((task) => task.projectId == projectId)
        .toList(growable: false);
    for (final task in assignedTasks) {
      _ensureTaskUnchanged(snapshot, task.id);
    }
    for (final task in assignedTasks) {
      await _saveTask(
        _copyTask(task, clearProject: true),
        snapshot.taskPaths[task.id]!,
        snapshot.taskDocuments[task.id]!.extraFields,
        expectedContent: snapshot.taskDocuments[task.id]!.sourceContent,
      );
    }
    await _deleteTrackedFile(
      snapshot.projectPaths[projectId]!,
      document.sourceContent,
      projectId,
    );
  }

  @override
  Future<List<ProjectSectionRecord>> getProjectSections(
    String projectId,
  ) async {
    final snapshot = await _snapshotForRead();
    return snapshot.sectionsByProject[projectId] ?? const [];
  }

  @override
  Future<ProjectSectionRecord> createProjectSection({
    required String projectId,
    required String name,
  }) async {
    final normalizedName = _normalizeName(name, 'Section');
    final snapshot = await _readVault();
    final document = _requireProject(snapshot, projectId);
    _ensureProjectUnchanged(snapshot, projectId);
    _ensureUniqueSectionName(document.sections, normalizedName);
    final usedIds = snapshot.allIds;
    final section = ProjectSectionRecord(
      id: _newStableId(usedIds),
      projectId: projectId,
      name: normalizedName,
      sortOrder:
          document.sections.fold<int>(
            -1,
            (maximum, item) => max(maximum, item.sortOrder),
          ) +
          1,
    );
    final updated = _copyProjectDocument(
      document,
      sections: [...document.sections, section],
    );
    await _writeProject(
      updated,
      snapshot.projectPaths[projectId]!,
      expectedContent: document.sourceContent,
    );
    return section;
  }

  @override
  Future<void> updateProjectSection(
    String sectionId, {
    required String name,
  }) async {
    final normalizedName = _normalizeName(name, 'Section');
    final snapshot = await _readVault();
    final existing = snapshot.sectionsById[sectionId];
    if (existing == null) {
      throw StateError('The selected project section no longer exists.');
    }
    final document = _requireProject(snapshot, existing.projectId);
    _ensureProjectUnchanged(snapshot, existing.projectId);
    _ensureUniqueSectionName(
      document.sections,
      normalizedName,
      exceptSectionId: sectionId,
    );
    final updatedSections = document.sections
        .map(
          (section) => section.id == sectionId
              ? ProjectSectionRecord(
                  id: section.id,
                  projectId: section.projectId,
                  name: normalizedName,
                  sortOrder: section.sortOrder,
                )
              : section,
        )
        .toList(growable: false);
    await _writeProject(
      _copyProjectDocument(document, sections: updatedSections),
      snapshot.projectPaths[existing.projectId]!,
      expectedContent: document.sourceContent,
    );
  }

  @override
  Future<void> deleteProjectSection(
    String sectionId, {
    String? moveTasksToSectionId,
  }) async {
    final snapshot = await _readVault();
    final section = snapshot.sectionsById[sectionId];
    if (section == null) {
      throw StateError('The selected project section no longer exists.');
    }
    if (moveTasksToSectionId == sectionId) {
      throw ArgumentError('Choose a different section for the tasks.');
    }
    final destination = moveTasksToSectionId == null
        ? null
        : snapshot.sectionsById[moveTasksToSectionId];
    if (destination != null && destination.projectId != section.projectId) {
      throw ArgumentError(
        'Tasks can only be moved to another section in this project.',
      );
    }
    final assignedTasks = snapshot.tasksById.values
        .where((task) => task.projectSectionId == sectionId)
        .toList(growable: false);
    if (assignedTasks.isNotEmpty && destination == null) {
      throw StateError('Move this section’s tasks before deleting it.');
    }
    final document = _requireProject(snapshot, section.projectId);
    _ensureProjectUnchanged(snapshot, section.projectId);
    for (final task in assignedTasks) {
      _ensureTaskUnchanged(snapshot, task.id);
    }
    if (destination != null) {
      for (final task in assignedTasks) {
        await _saveTask(
          _copyTask(
            task,
            projectSectionId: destination.id,
            projectSectionName: destination.name,
          ),
          snapshot.taskPaths[task.id]!,
          snapshot.taskDocuments[task.id]!.extraFields,
          expectedContent: snapshot.taskDocuments[task.id]!.sourceContent,
        );
      }
    }
    final updated = _copyProjectDocument(
      document,
      sections: document.sections
          .where((candidate) => candidate.id != sectionId)
          .toList(growable: false),
      sectionExtraFields: Map.from(document.sectionExtraFields)
        ..remove(sectionId),
    );
    await _writeProject(
      updated,
      snapshot.projectPaths[section.projectId]!,
      expectedContent: document.sourceContent,
    );
  }

  @override
  Future<List<TaskStatus>> getStatuses() async =>
      (await _snapshotForRead()).statuses;

  @override
  Future<List<TaskRecord>> getTasks({bool includeArchived = false}) async {
    final snapshot = await _snapshotForRead();
    return List.unmodifiable(
      snapshot.sortedTasks.where((task) => includeArchived || !task.isArchived),
    );
  }

  @override
  Future<TaskRecord?> getTask(String taskId) async =>
      (await _snapshotForRead()).tasksById[taskId];

  @override
  Future<TaskRecord> createTask({
    required String title,
    String note = '',
    String? statusId,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    String? projectName,
    String? projectId,
    String? projectSectionId,
  }) async {
    final normalizedTitle = _normalizeName(title, 'Task');
    final normalizedProjectName = projectName == null
        ? null
        : _normalizeName(projectName, 'Project');
    if (normalizedProjectName != null && projectId != null) {
      throw ArgumentError('A project name and project ID cannot both be set.');
    }
    if (projectSectionId != null && projectId == null) {
      throw ArgumentError('A project section requires a project.');
    }

    var snapshot = await _readVault();
    if (normalizedProjectName != null &&
        !_projectNameExists(snapshot, normalizedProjectName)) {
      await createProject(name: normalizedProjectName);
      snapshot = await _readVault();
    }
    final project = projectId != null
        ? snapshot.projectsById[projectId]
        : normalizedProjectName == null
        ? null
        : _projectByName(snapshot, normalizedProjectName);
    if (projectId != null && project == null) {
      throw ArgumentError('The selected project does not exist.');
    }
    final section = project == null
        ? null
        : projectSectionId == null
        ? snapshot.sectionsByProject[project.id]!.first
        : snapshot.sectionsById[projectSectionId];
    if (projectSectionId != null &&
        (section == null || section.projectId != project!.id)) {
      throw ArgumentError('The selected project section does not exist.');
    }
    final status = statusId == null
        ? snapshot.statuses.first
        : _statusById(snapshot, statusId);
    final taskId = _newStableId(snapshot.allIds);
    final task = TaskRecord(
      id: taskId,
      title: normalizedTitle,
      statusId: status.id,
      statusName: status.name,
      priority: priority,
      note: note,
      isArchived: false,
      dueDate: _dateOnly(dueDate),
      projectId: project?.id,
      projectName: project?.name,
      projectSectionId: section?.id,
      projectSectionName: section?.name,
    );
    final taskPath = await _taskPath(task.title);
    if (await File(taskPath).exists()) {
      throw StateError('A Markdown file already exists for this task.');
    }
    await _saveTask(task, taskPath, const {}, expectedContent: null);
    return task;
  }

  @override
  Future<void> updateTask(
    String taskId, {
    String? title,
    String? statusId,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    String? projectName,
    bool clearProject = false,
    String? projectSectionId,
    List<String>? tags,
  }) async {
    if (projectName != null && clearProject) {
      throw ArgumentError('A project cannot be set and cleared together.');
    }
    var snapshot = await _readVault();
    final previous = snapshot.tasksById[taskId];
    if (previous == null) {
      throw TaskNotFoundException(taskId);
    }
    _ensureTaskUnchanged(snapshot, taskId);
    final normalizedTitle = title == null
        ? previous.title
        : _normalizeName(title, 'Task');
    final normalizedProjectName = projectName == null
        ? null
        : _normalizeName(projectName, 'Project');
    if (normalizedProjectName != null &&
        !_projectNameExists(snapshot, normalizedProjectName)) {
      await createProject(name: normalizedProjectName);
      snapshot = await _readVault();
    }

    final project = clearProject
        ? null
        : normalizedProjectName != null
        ? _projectByName(snapshot, normalizedProjectName)
        : previous.projectId == null
        ? null
        : snapshot.projectsById[previous.projectId];
    if (normalizedProjectName != null && project == null) {
      throw StateError('The selected project does not exist.');
    }
    if (projectSectionId != null && project == null) {
      throw ArgumentError('A project section requires a project.');
    }
    final section = project == null
        ? null
        : projectSectionId != null
        ? snapshot.sectionsById[projectSectionId]
        : project.id == previous.projectId && previous.projectSectionId != null
        ? snapshot.sectionsById[previous.projectSectionId]
        : snapshot.sectionsByProject[project.id]!.first;
    if (projectSectionId != null &&
        (section == null || section.projectId != project!.id)) {
      throw ArgumentError('The selected project section does not exist.');
    }
    final status = statusId == null
        ? snapshot.statuses.firstWhere(
            (candidate) => candidate.id == previous.statusId,
          )
        : _statusById(snapshot, statusId);
    final normalizedTags = tags == null ? previous.tags : _normalizeTags(tags);
    final updated = TaskRecord(
      id: previous.id,
      title: normalizedTitle,
      statusId: status.id,
      statusName: status.name,
      priority: priority ?? previous.priority,
      note: previous.note,
      isArchived: previous.isArchived,
      dueDate: clearDueDate
          ? null
          : dueDate == null
          ? previous.dueDate
          : _dateOnly(dueDate),
      reminderAt: clearReminderAt ? null : reminderAt ?? previous.reminderAt,
      projectId: project?.id,
      projectName: project?.name,
      projectSectionId: section?.id,
      projectSectionName: section?.name,
      tags: normalizedTags,
    );
    await _saveTask(
      updated,
      snapshot.taskPaths[taskId]!,
      snapshot.taskDocuments[taskId]!.extraFields,
      expectedContent: snapshot.taskDocuments[taskId]!.sourceContent,
      renameFile: normalizedTitle != previous.title,
    );
  }

  @override
  Future<void> saveNote(String taskId, String markdown) async {
    final snapshot = await _readVault();
    final task = snapshot.tasksById[taskId];
    if (task == null) {
      throw TaskNotFoundException(taskId);
    }
    _ensureTaskUnchanged(snapshot, taskId);
    await _saveTask(
      _copyTask(task, note: markdown),
      snapshot.taskPaths[taskId]!,
      snapshot.taskDocuments[taskId]!.extraFields,
      expectedContent: snapshot.taskDocuments[taskId]!.sourceContent,
    );
  }

  @override
  Future<void> setArchived(String taskId, {required bool archived}) async {
    final snapshot = await _readVault();
    final task = snapshot.tasksById[taskId];
    if (task == null) {
      throw TaskNotFoundException(taskId);
    }
    _ensureTaskUnchanged(snapshot, taskId);
    await _saveTask(
      _copyTask(task, isArchived: archived),
      snapshot.taskPaths[taskId]!,
      snapshot.taskDocuments[taskId]!.extraFields,
      expectedContent: snapshot.taskDocuments[taskId]!.sourceContent,
    );
  }

  @override
  Future<void> deleteTask(String taskId) async {
    final snapshot = await _readVault();
    final path = snapshot.taskPaths[taskId];
    if (path == null) {
      throw TaskNotFoundException(taskId);
    }
    _ensureTaskUnchanged(snapshot, taskId);
    await _deleteTrackedFile(
      path,
      snapshot.taskDocuments[taskId]!.sourceContent,
      taskId,
      isTask: true,
    );
  }

  Future<_MarkdownVaultSnapshot> _readVault({
    bool initializeMissingFolders = true,
    bool initializeStatusesFile = true,
  }) async {
    if (!await _vaultDirectory.exists()) {
      throw FileSystemException(
        'The selected Markdown vault does not exist.',
        _vaultDirectory.path,
      );
    }
    if (initializeMissingFolders) {
      await _tasksDirectory.create(recursive: true);
      await _projectsDirectory.create(recursive: true);
    }
    if (initializeStatusesFile && !await _statusesFile.exists()) {
      await _statusesFile.writeAsString(
        _codec.serializeStatuses(_defaultStatuses),
        flush: true,
      );
    }
    final statuses = await _statusesFile.exists()
        ? _codec.parseStatuses(await _statusesFile.readAsString())
        : _defaultStatuses;

    final projectsById = <String, ProjectRecord>{};
    final projectDocuments = <String, MarkdownProjectDocument>{};
    final projectPaths = <String, String>{};
    final sectionsById = <String, ProjectSectionRecord>{};
    final sectionsByProject = <String, List<ProjectSectionRecord>>{};
    final normalizedProjectNames = <String>{};
    if (await _projectsDirectory.exists()) {
      await for (final entity in _projectsDirectory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File || !_isMarkdownFile(entity.path)) {
          continue;
        }
        if (p.equals(entity.path, _statusesFile.path)) {
          continue;
        }
        final markdown = await entity.readAsString();
        if (!_codec.isProjectFile(markdown)) {
          continue;
        }
        final document = _codec.parseProject(markdown);
        final project = document.project;
        if (projectsById.containsKey(project.id)) {
          throw FormatException('Duplicate project ID "${project.id}".');
        }
        if (!normalizedProjectNames.add(project.name.toLowerCase())) {
          throw FormatException('Duplicate project name "${project.name}".');
        }
        projectsById[project.id] = project;
        projectDocuments[project.id] = document;
        projectPaths[project.id] = entity.path;
        for (final section in document.sections) {
          if (sectionsById.containsKey(section.id)) {
            throw FormatException(
              'Duplicate project section ID "${section.id}".',
            );
          }
          sectionsById[section.id] = section;
          (sectionsByProject[project.id] ??= []).add(section);
        }
      }
    }
    for (final sections in sectionsByProject.values) {
      sections.sort((first, second) {
        final byOrder = first.sortOrder.compareTo(second.sortOrder);
        return byOrder != 0 ? byOrder : first.id.compareTo(second.id);
      });
    }

    final taskDocuments = <String, MarkdownTaskDocument>{};
    final taskPaths = <String, String>{};
    if (await _tasksDirectory.exists()) {
      await for (final entity in _tasksDirectory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File || !_isMarkdownFile(entity.path)) {
          continue;
        }
        final document = _codec.parseTask(
          await entity.readAsString(),
          statuses: statuses,
          projectsById: projectsById,
          sectionsById: sectionsById,
        );
        final id = document.task.id;
        if (taskDocuments.containsKey(id)) {
          throw FormatException('Duplicate task ID "$id".');
        }
        taskDocuments[id] = document;
        taskPaths[id] = entity.path;
      }
    }
    final tasksById = {
      for (final entry in taskDocuments.entries) entry.key: entry.value.task,
    };
    final sortedTasks = tasksById.values.toList()..sort(_compareTasks);
    final allIds = <String>{
      ...statuses.map((status) => status.id),
      ...projectsById.keys,
      ...sectionsById.keys,
      ...tasksById.keys,
    };
    return _MarkdownVaultSnapshot(
      statuses: statuses,
      projectsById: projectsById,
      projectDocuments: projectDocuments,
      projectPaths: projectPaths,
      sectionsById: sectionsById,
      sectionsByProject: {
        for (final entry in sectionsByProject.entries)
          entry.key: List.unmodifiable(entry.value),
      },
      taskDocuments: taskDocuments,
      taskPaths: taskPaths,
      tasksById: tasksById,
      sortedTasks: sortedTasks,
      allIds: allIds,
    );
  }

  Future<void> _writeProject(
    MarkdownProjectDocument document,
    String path, {
    String? expectedContent,
  }) async {
    final file = File(path);
    if (expectedContent == null) {
      if (await file.exists()) {
        throw StateError('A Markdown file already exists at the project path.');
      }
    } else {
      await _ensureCurrentContent(path, expectedContent);
    }
    final content = _codec.serializeProject(
      document.project,
      document.sections,
      extraFields: document.extraFields,
      sectionExtraFields: document.sectionExtraFields,
    );
    await file.writeAsString(content, flush: true);
    _observedProjectContents[document.project.id] = content;
    _cachedSnapshot = null;
  }

  Future<void> _saveTask(
    TaskRecord task,
    String existingPath,
    Map<String, String> extraFields, {
    required String? expectedContent,
    bool renameFile = false,
  }) async {
    final targetPath = renameFile
        ? await _taskPath(task.title, existingPath: existingPath)
        : existingPath;
    if (expectedContent == null) {
      if (await File(targetPath).exists()) {
        throw StateError(
          'A Markdown file already exists at the new task path.',
        );
      }
    } else {
      await _ensureCurrentContent(existingPath, expectedContent);
    }
    if (renameFile &&
        !p.equals(existingPath, targetPath) &&
        await File(targetPath).exists()) {
      throw StateError('A Markdown file already exists at the new task path.');
    }
    final content = _codec.serializeTask(task, extraFields: extraFields);
    await File(targetPath).writeAsString(content, flush: true);
    if (!p.equals(existingPath, targetPath)) {
      await File(existingPath).delete();
    }
    _observedTaskContents[task.id] = content;
    _knownTaskPaths[task.id] = targetPath;
    _cachedSnapshot = null;
  }

  void _ensureTaskUnchanged(_MarkdownVaultSnapshot snapshot, String taskId) {
    final observedContent = _observedTaskContents[taskId];
    final currentContent = snapshot.taskDocuments[taskId]!.sourceContent;
    if (observedContent != null && observedContent != currentContent) {
      throw TaskStoreConflictException(snapshot.taskPaths[taskId]!);
    }
  }

  void _ensureProjectUnchanged(
    _MarkdownVaultSnapshot snapshot,
    String projectId,
  ) {
    final observedContent = _observedProjectContents[projectId];
    final currentContent = snapshot.projectDocuments[projectId]!.sourceContent;
    if (observedContent != null && observedContent != currentContent) {
      throw TaskStoreConflictException(snapshot.projectPaths[projectId]!);
    }
  }

  Future<void> _ensureCurrentContent(
    String path,
    String expectedContent,
  ) async {
    final currentContent = await File(path).readAsString();
    if (currentContent != expectedContent) {
      throw TaskStoreConflictException(path);
    }
  }

  Future<void> _deleteTrackedFile(
    String path,
    String expectedContent,
    String recordId, {
    bool isTask = false,
  }) async {
    await _ensureCurrentContent(path, expectedContent);
    await File(path).delete();
    if (isTask) {
      _observedTaskContents.remove(recordId);
      _knownTaskPaths.remove(recordId);
    } else {
      _observedProjectContents.remove(recordId);
    }
    _cachedSnapshot = null;
  }

  MarkdownProjectDocument _copyProjectDocument(
    MarkdownProjectDocument document, {
    ProjectRecord? project,
    List<ProjectSectionRecord>? sections,
    Map<String, Map<String, String>>? sectionExtraFields,
  }) => MarkdownProjectDocument(
    project: project ?? document.project,
    sections: sections ?? document.sections,
    extraFields: document.extraFields,
    sectionExtraFields: sectionExtraFields ?? document.sectionExtraFields,
    sourceContent: document.sourceContent,
  );

  TaskRecord _copyTask(
    TaskRecord task, {
    String? title,
    String? statusId,
    String? statusName,
    TaskPriority? priority,
    String? note,
    bool? isArchived,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    String? projectId,
    bool clearProject = false,
    String? projectName,
    String? projectSectionId,
    String? projectSectionName,
  }) => TaskRecord(
    id: task.id,
    title: title ?? task.title,
    statusId: statusId ?? task.statusId,
    statusName: statusName ?? task.statusName,
    priority: priority ?? task.priority,
    note: note ?? task.note,
    isArchived: isArchived ?? task.isArchived,
    dueDate: clearDueDate ? null : dueDate ?? task.dueDate,
    reminderAt: clearReminderAt ? null : reminderAt ?? task.reminderAt,
    projectId: clearProject ? null : projectId ?? task.projectId,
    projectName: clearProject ? null : projectName ?? task.projectName,
    projectSectionId: clearProject
        ? null
        : projectSectionId ?? task.projectSectionId,
    projectSectionName: clearProject
        ? null
        : projectSectionName ?? task.projectSectionName,
    tags: task.tags,
  );

  MarkdownProjectDocument _requireProject(
    _MarkdownVaultSnapshot snapshot,
    String id,
  ) {
    final document = snapshot.projectDocuments[id];
    if (document == null) {
      throw StateError('The selected project no longer exists.');
    }
    return document;
  }

  TaskStatus _statusById(_MarkdownVaultSnapshot snapshot, String id) {
    for (final status in snapshot.statuses) {
      if (status.id == id) {
        return status;
      }
    }
    throw ArgumentError('The selected task status does not exist.');
  }

  ProjectRecord? _projectByName(_MarkdownVaultSnapshot snapshot, String name) {
    for (final project in snapshot.projectsById.values) {
      if (project.name.toLowerCase() == name.toLowerCase()) {
        return project;
      }
    }
    return null;
  }

  bool _projectNameExists(_MarkdownVaultSnapshot snapshot, String name) =>
      _projectByName(snapshot, name) != null;

  void _ensureUniqueProjectName(_MarkdownVaultSnapshot snapshot, String name) {
    if (_projectNameExists(snapshot, name)) {
      throw StateError('A project with this name already exists.');
    }
  }

  void _ensureUniqueSectionName(
    List<ProjectSectionRecord> sections,
    String name, {
    String? exceptSectionId,
  }) {
    if (sections.any(
      (section) =>
          section.id != exceptSectionId &&
          section.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw StateError('A section with this name already exists.');
    }
  }

  String _normalizeName(String value, String kind) {
    final normalized = value.trim();
    if (normalized.isEmpty ||
        normalized.contains('\n') ||
        normalized.contains('\r')) {
      throw ArgumentError.value(value, 'name', '$kind name cannot be blank.');
    }
    return normalized;
  }

  List<String> _normalizeTags(List<String> tags) {
    final normalized = <String, String>{};
    for (final tag in tags) {
      final name = tag.trim();
      if (name.isNotEmpty) {
        normalized.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    return List.unmodifiable(normalized.values);
  }

  DateTime? _dateOnly(DateTime? date) =>
      date == null ? null : DateTime(date.year, date.month, date.day);

  String _newStableId(Set<String> usedIds) {
    final id = _idGenerator?.call() ?? _generateStableId();
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) || !usedIds.add(id)) {
      throw StateError('The stable ID generator returned an invalid ID.');
    }
    return id;
  }

  String _generateStableId() {
    final hex = List.generate(
      32,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<String> _taskPath(String title, {String? existingPath}) async {
    final slug = _slug(title);
    for (var suffix = 1; ; suffix++) {
      final fileName = suffix == 1 ? '$slug.md' : '$slug-$suffix.md';
      final path = p.join(_tasksDirectory.path, fileName);
      if (existingPath != null && p.equals(path, existingPath)) {
        return path;
      }
      if (!await File(path).exists()) {
        return path;
      }
    }
  }

  String _projectPath(String name, String id) =>
      p.join(_projectsDirectory.path, '${_slug(name)}-$id.md');

  String _slug(String value) {
    final slug = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'task' : slug;
  }

  bool _isMarkdownFile(String path) => p.extension(path).toLowerCase() == '.md';

  int _compareTasks(TaskRecord first, TaskRecord second) {
    if (first.isCompleted != second.isCompleted) {
      return first.isCompleted ? 1 : -1;
    }
    final byPriority = first.priority.index.compareTo(second.priority.index);
    if (byPriority != 0) {
      return byPriority;
    }
    if (first.dueDate == null && second.dueDate != null) {
      return 1;
    }
    if (first.dueDate != null && second.dueDate == null) {
      return -1;
    }
    if (first.dueDate != null && second.dueDate != null) {
      final byDueDate = first.dueDate!.compareTo(second.dueDate!);
      if (byDueDate != 0) {
        return byDueDate;
      }
    }
    return second.id.compareTo(first.id);
  }
}

class _MarkdownVaultSnapshot {
  const _MarkdownVaultSnapshot({
    required this.statuses,
    required this.projectsById,
    required this.projectDocuments,
    required this.projectPaths,
    required this.sectionsById,
    required this.sectionsByProject,
    required this.taskDocuments,
    required this.taskPaths,
    required this.tasksById,
    required this.sortedTasks,
    required this.allIds,
  });

  final List<TaskStatus> statuses;
  final Map<String, ProjectRecord> projectsById;
  final Map<String, MarkdownProjectDocument> projectDocuments;
  final Map<String, String> projectPaths;
  final Map<String, ProjectSectionRecord> sectionsById;
  final Map<String, List<ProjectSectionRecord>> sectionsByProject;
  final Map<String, MarkdownTaskDocument> taskDocuments;
  final Map<String, String> taskPaths;
  final Map<String, TaskRecord> tasksById;
  final List<TaskRecord> sortedTasks;
  final Set<String> allIds;
}
