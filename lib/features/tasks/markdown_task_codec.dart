import 'dart:convert';

import 'task_repository.dart';

class MarkdownTaskDocument {
  const MarkdownTaskDocument({
    required this.task,
    required this.extraFields,
    required this.sourceContent,
  });

  final TaskRecord task;
  final Map<String, String> extraFields;
  final String sourceContent;
}

class MarkdownProjectDocument {
  const MarkdownProjectDocument({
    required this.project,
    required this.sections,
    required this.extraFields,
    required this.sectionExtraFields,
    required this.sourceContent,
  });

  final ProjectRecord project;
  final List<ProjectSectionRecord> sections;
  final Map<String, String> extraFields;
  final Map<String, Map<String, String>> sectionExtraFields;
  final String sourceContent;
}

class MarkdownTaskCodec {
  const MarkdownTaskCodec();
  static const String statusesFileName = 'Statuses.md';

  static const _taskFields = {
    'id',
    'status',
    'priority',
    'due',
    'reminder',
    'project',
    'section',
    'tags',
    'archived',
  };

  static const _projectFields = {'id', 'view'};

  static const _sectionFields = {'id', 'sort-order'};

  MarkdownTaskDocument parseTask(
    String markdown, {
    required List<TaskStatus> statuses,
    required Map<String, ProjectRecord> projectsById,
    required Map<String, ProjectSectionRecord> sectionsById,
  }) {
    final normalizedMarkdown = _normalizeLineEndings(markdown);
    final separator = normalizedMarkdown.indexOf('\n---\n');
    if (separator < 0) {
      throw const FormatException('Task file is missing its metadata divider.');
    }
    final header = normalizedMarkdown.substring(0, separator);
    final lines = header.split('\n');
    final checkbox = RegExp(r'^- \[([ xX])\] (.*)$').firstMatch(lines.first);
    if (checkbox == null || checkbox.group(2)!.trim().isEmpty) {
      throw const FormatException('Task file must start with a task checkbox.');
    }

    final fields = _parseFields(lines.skip(1));
    final id = _requiredStableId(fields, 'id', 'task');
    final statusId = _requiredValue(fields, 'status', 'task');
    final status = statuses.where((candidate) => candidate.id == statusId);
    if (status.length != 1) {
      throw FormatException('Task "$id" refers to an unknown status.');
    }
    final isChecked = checkbox.group(1)!.toLowerCase() == 'x';
    final resolvedStatus = _statusForCheckbox(
      status.single,
      statuses,
      isChecked: isChecked,
      taskId: id,
    );

    final priorityValue =
        fields['priority'] ?? TaskPriority.medium.databaseValue;
    final priority = TaskPriority.values.where(
      (candidate) => candidate.databaseValue == priorityValue.toLowerCase(),
    );
    if (priority.length != 1) {
      throw FormatException('Task "$id" has an invalid priority.');
    }

    final archived = _parseBoolean(fields['archived'] ?? 'false', 'archived');
    final dueDate = _parseDate(fields['due'], id);
    final reminderAt = _parseDateTime(fields['reminder'], id);
    final tags = _parseTags(fields['tags'] ?? '[]', id);
    final projectId = _optionalValue(fields, 'project');
    final project = projectId == null ? null : projectsById[projectId];
    if (projectId != null && project == null) {
      throw FormatException('Task "$id" refers to an unknown project.');
    }
    final projectSectionId = _optionalValue(fields, 'section');
    final section = projectSectionId == null
        ? null
        : sectionsById[projectSectionId];
    if (projectSectionId != null &&
        (project == null ||
            section == null ||
            section.projectId != project.id)) {
      throw FormatException('Task "$id" refers to an unknown project section.');
    }

    return MarkdownTaskDocument(
      task: TaskRecord(
        id: id,
        title: checkbox.group(2)!,
        statusId: resolvedStatus.id,
        statusName: resolvedStatus.name,
        priority: priority.single,
        note: normalizedMarkdown.substring(separator + 5),
        isArchived: archived,
        dueDate: dueDate,
        reminderAt: reminderAt,
        projectId: project?.id,
        projectName: project?.name,
        projectSectionId: section?.id,
        projectSectionName: section?.name,
        tags: tags,
      ),
      extraFields: _extraFields(fields, _taskFields),
      sourceContent: markdown,
    );
  }

  String serializeTask(
    TaskRecord task, {
    required Map<String, String> extraFields,
  }) {
    final buffer = StringBuffer()
      ..write('- [${task.isCompleted ? 'x' : ' '}] ${task.title}')
      ..write('\nid:: ${task.id}')
      ..write('\nstatus:: ${task.statusId}')
      ..write('\npriority:: ${task.priority.databaseValue}')
      ..write(
        '\ndue:: ${task.dueDate == null ? '' : _formatDate(task.dueDate!)}',
      )
      ..write('\nreminder:: ${task.reminderAt?.toIso8601String() ?? ''}')
      ..write('\nproject:: ${task.projectId ?? ''}')
      ..write('\nsection:: ${task.projectSectionId ?? ''}')
      ..write('\ntags:: ${jsonEncode(task.tags)}')
      ..write('\narchived:: ${task.isArchived}');
    _writeExtraFields(buffer, extraFields, _taskFields);
    buffer
      ..write('\n---\n')
      ..write(task.note);
    return buffer.toString();
  }

  MarkdownProjectDocument parseProject(String markdown) {
    final lines = _normalizeLineEndings(markdown).split('\n');
    const projectHeadingPrefix = '# Project: ';
    if (lines.isEmpty || !lines.first.startsWith(projectHeadingPrefix)) {
      throw const FormatException(
        'Project file must start with a project heading.',
      );
    }
    final name = lines.first.substring(projectHeadingPrefix.length).trim();
    if (name.isEmpty) {
      throw const FormatException('Project name cannot be blank.');
    }
    final sectionsHeadingIndex = lines.indexOf('## Sections');
    if (sectionsHeadingIndex < 0) {
      throw FormatException('Project "$name" is missing its sections heading.');
    }
    final fields = _parseFields(lines.skip(1).take(sectionsHeadingIndex - 1));
    final id = _requiredStableId(fields, 'id', 'project');
    final viewValue = _requiredValue(fields, 'view', 'project');
    final viewMode = ProjectViewMode.values.where(
      (candidate) => candidate.databaseValue == viewValue,
    );
    if (viewMode.length != 1) {
      throw FormatException('Project "$id" has an invalid view mode.');
    }

    final sections = <ProjectSectionRecord>[];
    final sectionExtraFields = <String, Map<String, String>>{};
    final seenSectionIds = <String>{};
    for (final sectionFields in _parseBulletBlocks(
      lines.skip(sectionsHeadingIndex + 1),
      context: 'project section',
    )) {
      final sectionId = _requiredStableId(
        sectionFields.fields,
        'id',
        'section',
      );
      if (!seenSectionIds.add(sectionId)) {
        throw FormatException('Project "$id" contains a duplicate section ID.');
      }
      final order = _parseSortOrder(sectionFields.fields, 'section', sectionId);
      sections.add(
        ProjectSectionRecord(
          id: sectionId,
          projectId: id,
          name: sectionFields.label,
          sortOrder: order,
        ),
      );
      sectionExtraFields[sectionId] = _extraFields(
        sectionFields.fields,
        _sectionFields,
      );
    }
    if (sections.isEmpty) {
      throw FormatException('Project "$id" must define at least one section.');
    }
    sections.sort(_compareBySortOrder);
    return MarkdownProjectDocument(
      project: ProjectRecord(id: id, name: name, viewMode: viewMode.single),
      sections: List.unmodifiable(sections),
      extraFields: _extraFields(fields, _projectFields),
      sectionExtraFields: Map.unmodifiable(sectionExtraFields),
      sourceContent: markdown,
    );
  }

  String serializeProject(
    ProjectRecord project,
    List<ProjectSectionRecord> sections, {
    required Map<String, String> extraFields,
    required Map<String, Map<String, String>> sectionExtraFields,
  }) {
    final buffer = StringBuffer()
      ..write('# Project: ${project.name}')
      ..write('\nid:: ${project.id}')
      ..write('\nview:: ${project.viewMode.databaseValue}');
    _writeExtraFields(buffer, extraFields, _projectFields);
    buffer.write('\n\n## Sections');
    final orderedSections = sections.toList()..sort(_compareBySortOrder);
    for (final section in orderedSections) {
      buffer
        ..write('\n\n- ${section.name}')
        ..write('\n  id:: ${section.id}')
        ..write('\n  sort-order:: ${section.sortOrder}');
      _writeExtraFields(
        buffer,
        sectionExtraFields[section.id] ?? const {},
        _sectionFields,
        indentation: '  ',
      );
    }
    return buffer.toString();
  }

  List<TaskStatus> parseStatuses(String markdown) {
    final lines = _normalizeLineEndings(markdown).split('\n');
    if (lines.isEmpty || lines.first != '# Task statuses') {
      throw const FormatException(
        'Status configuration has an invalid heading.',
      );
    }
    final headingIndex = lines.indexOf('## Statuses');
    if (headingIndex < 0) {
      throw const FormatException('Status configuration is missing its list.');
    }
    final statuses = <TaskStatus>[];
    final seenIds = <String>{};
    final seenNames = <String>{};
    for (final fields in _parseBulletBlocks(
      lines.skip(headingIndex + 1),
      context: 'status',
    )) {
      final id = _requiredStableId(fields.fields, 'id', 'status');
      final normalizedName = fields.label.trim();
      if (normalizedName.isEmpty ||
          !seenIds.add(id) ||
          !seenNames.add(normalizedName.toLowerCase())) {
        throw const FormatException(
          'Status configuration contains an empty or duplicate status.',
        );
      }
      statuses.add(
        TaskStatus(
          id: id,
          name: normalizedName,
          sortOrder: _parseSortOrder(fields.fields, 'status', id),
        ),
      );
    }
    if (statuses.isEmpty) {
      throw const FormatException('Status configuration must define a status.');
    }
    statuses.sort(_compareBySortOrder);
    return List.unmodifiable(statuses);
  }

  String serializeStatuses(List<TaskStatus> statuses) {
    final buffer = StringBuffer('# Task statuses\n\n## Statuses');
    final orderedStatuses = statuses.toList()..sort(_compareBySortOrder);
    for (final status in orderedStatuses) {
      buffer
        ..write('\n\n- ${status.name}')
        ..write('\n  id:: ${status.id}')
        ..write('\n  sort-order:: ${status.sortOrder}');
    }
    return buffer.toString();
  }

  bool isProjectFile(String markdown) =>
      _normalizeLineEndings(markdown).startsWith('# Project: ');

  List<_BulletBlock> _parseBulletBlocks(
    Iterable<String> lines, {
    required String context,
  }) {
    final blocks = <_BulletBlock>[];
    String? label;
    var fields = <String, String>{};
    void finishBlock() {
      if (label != null) {
        if (label!.trim().isEmpty) {
          throw FormatException('$context name cannot be blank.');
        }
        blocks.add(_BulletBlock(label: label!, fields: fields));
      }
      label = null;
      fields = <String, String>{};
    }

    for (final sourceLine in lines) {
      final line = sourceLine.trimRight();
      if (line.trim().isEmpty) {
        continue;
      }
      if (line.startsWith('- ')) {
        finishBlock();
        label = line.substring(2).trim();
        continue;
      }
      if (label == null) {
        throw FormatException('Unexpected content in $context configuration.');
      }
      final parsed = _parseFields([line.trimLeft()]);
      for (final entry in parsed.entries) {
        if (fields.containsKey(entry.key)) {
          throw FormatException('Duplicate ${entry.key} field in $context.');
        }
        fields[entry.key] = entry.value;
      }
    }
    finishBlock();
    return blocks;
  }

  Map<String, String> _parseFields(Iterable<String> lines) {
    final fields = <String, String>{};
    final fieldPattern = RegExp(r'^([a-z][a-z0-9-]*)::\s*(.*)$');
    for (final sourceLine in lines) {
      final line = sourceLine.trim();
      if (line.isEmpty) {
        continue;
      }
      final match = fieldPattern.firstMatch(line);
      if (match == null) {
        throw FormatException('Invalid metadata field: $line');
      }
      final key = match.group(1)!;
      if (fields.containsKey(key)) {
        throw FormatException('Duplicate $key metadata field.');
      }
      fields[key] = match.group(2)!.trim();
    }
    return fields;
  }

  String _requiredStableId(
    Map<String, String> fields,
    String key,
    String context,
  ) {
    final value = _requiredValue(fields, key, context);
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      throw FormatException('Invalid $context ID.');
    }
    return value;
  }

  String _requiredValue(
    Map<String, String> fields,
    String key,
    String context,
  ) {
    final value = fields[key];
    if (value == null || value.isEmpty) {
      throw FormatException('The $context file is missing its $key field.');
    }
    return value;
  }

  String? _optionalValue(Map<String, String> fields, String key) {
    final value = fields[key];
    return value == null || value.isEmpty ? null : value;
  }

  bool _parseBoolean(String value, String field) =>
      switch (value.toLowerCase()) {
        'true' => true,
        'false' => false,
        _ => throw FormatException('The $field field must be true or false.'),
      };

  DateTime? _parseDate(String? value, String taskId) {
    if (value == null || value.isEmpty) {
      return null;
    }
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) {
      throw FormatException('Task "$taskId" has an invalid due date.');
    }
    try {
      final date = DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
      if (_formatDate(date) != value) {
        throw FormatException('Task "$taskId" has an invalid due date.');
      }
      return date;
    } on FormatException {
      rethrow;
    } on ArgumentError {
      throw FormatException('Task "$taskId" has an invalid due date.');
    }
  }

  DateTime? _parseDateTime(String? value, String taskId) {
    if (value == null || value.isEmpty) {
      return null;
    }
    try {
      return DateTime.parse(value);
    } on FormatException {
      throw FormatException('Task "$taskId" has an invalid reminder time.');
    }
  }

  List<String> _parseTags(String value, String taskId) {
    if (value.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(value);
      if (decoded is List && decoded.every((tag) => tag is String)) {
        return List.unmodifiable(decoded.cast<String>());
      }
    } on FormatException {
      return value
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList(growable: false);
    }
    throw FormatException('Task "$taskId" has invalid tags.');
  }

  int _parseSortOrder(Map<String, String> fields, String context, String id) {
    final value = int.tryParse(fields['sort-order'] ?? '');
    if (value == null || value < 0) {
      throw FormatException('$context "$id" has an invalid sort order.');
    }
    return value;
  }

  Map<String, String> _extraFields(
    Map<String, String> fields,
    Set<String> knownFields,
  ) => Map.unmodifiable({
    for (final entry in fields.entries)
      if (!knownFields.contains(entry.key)) entry.key: entry.value,
  });

  void _writeExtraFields(
    StringBuffer buffer,
    Map<String, String> fields,
    Set<String> knownFields, {
    String indentation = '',
  }) {
    final orderedFields = fields.entries.toList()
      ..sort((first, second) => first.key.compareTo(second.key));
    for (final entry in orderedFields) {
      if (knownFields.contains(entry.key) ||
          !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(entry.key) ||
          entry.value.contains('\n')) {
        continue;
      }
      buffer.write('\n$indentation${entry.key}:: ${entry.value}');
    }
  }

  TaskStatus _statusForCheckbox(
    TaskStatus fieldStatus,
    List<TaskStatus> statuses, {
    required bool isChecked,
    required String taskId,
  }) {
    bool isDone(TaskStatus status) =>
        status.id.toLowerCase() == 'done' ||
        status.name.trim().toLowerCase() == 'done';

    if (isDone(fieldStatus) == isChecked) {
      return fieldStatus;
    }
    final matchingStatus = statuses.where((status) => isDone(status));
    if (isChecked && matchingStatus.isNotEmpty) {
      return matchingStatus.first;
    }
    if (!isChecked) {
      final activeStatuses = statuses.where((status) => !isDone(status));
      if (activeStatuses.isNotEmpty) {
        return activeStatuses.first;
      }
    }
    throw FormatException('Task "$taskId" checkbox conflicts with its status.');
  }

  int _compareBySortOrder(Object first, Object second) {
    final firstSortOrder = switch (first) {
      TaskStatus status => status.sortOrder,
      ProjectSectionRecord section => section.sortOrder,
      _ => 0,
    };
    final secondSortOrder = switch (second) {
      TaskStatus status => status.sortOrder,
      ProjectSectionRecord section => section.sortOrder,
      _ => 0,
    };
    return firstSortOrder.compareTo(secondSortOrder);
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _normalizeLineEndings(String value) =>
      value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
}

class _BulletBlock {
  const _BulletBlock({required this.label, required this.fields});

  final String label;
  final Map<String, String> fields;
}
