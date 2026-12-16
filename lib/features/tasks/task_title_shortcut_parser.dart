import 'task_repository.dart';

class ParsedTaskTitle {
  const ParsedTaskTitle({
    required this.title,
    this.dueDate,
    this.priority,
    this.projectName,
    this.shortcuts = const [],
  });

  final String title;
  final DateTime? dueDate;
  final TaskPriority? priority;
  final String? projectName;
  final List<TaskTitleShortcut> shortcuts;
}

enum TaskTitleShortcutType { dueDate, priority, project }

class TaskTitleShortcut {
  const TaskTitleShortcut({
    required this.start,
    required this.end,
    required this.token,
    required this.badgeLabel,
    required this.type,
  });

  final int start;
  final int end;
  final String token;
  final String badgeLabel;
  final TaskTitleShortcutType type;
}

class TaskTitleShortcutParser {
  const TaskTitleShortcutParser();

  static final _relativeDatePattern = RegExp(
    r'(?<![\w#])(today|tomorrow)(?!\w)',
    caseSensitive: false,
  );
  static final _calendarDatePattern = RegExp(
    r'(?<![\w#])(\d{1,2})\s+'
    r'(january|february|march|april|may|june|july|august|september|october|november|december)(?!\w)',
    caseSensitive: false,
  );
  static final _priorityPattern = RegExp(
    r'(?<![\w#])p([123])(?!\w)',
    caseSensitive: false,
  );
  static final _projectPattern = RegExp(r'(?<!\w)#([A-Za-z0-9][\w-]*)');

  static const _months = {
    'january': 1,
    'february': 2,
    'march': 3,
    'april': 4,
    'may': 5,
    'june': 6,
    'july': 7,
    'august': 8,
    'september': 9,
    'october': 10,
    'november': 11,
    'december': 12,
  };

  ParsedTaskTitle parse(
    String input, {
    required DateTime now,
    Iterable<String> existingProjects = const [],
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final dateShortcuts = <_TitleShortcut<DateTime>>[];
    for (final match in _relativeDatePattern.allMatches(input)) {
      final dueDate = match.group(1)!.toLowerCase() == 'today'
          ? today
          : DateTime(today.year, today.month, today.day + 1);
      dateShortcuts.add(
        _TitleShortcut(
          match.start,
          match.end,
          dueDate,
          token: match.group(0)!,
          badgeLabel: _capitalize(match.group(1)!),
        ),
      );
    }
    for (final match in _calendarDatePattern.allMatches(input)) {
      final day = int.parse(match.group(1)!);
      final month = _months[match.group(2)!.toLowerCase()]!;
      DateTime? dueDate;
      for (var year = today.year; year <= today.year + 8; year++) {
        final daysInMonth = DateTime(year, month + 1, 0).day;
        if (day <= daysInMonth) {
          final candidate = DateTime(year, month, day);
          if (!candidate.isBefore(today)) {
            dueDate = candidate;
            break;
          }
        }
      }
      if (dueDate != null) {
        final monthName = match.group(2)!;
        dateShortcuts.add(
          _TitleShortcut(
            match.start,
            match.end,
            dueDate,
            token: match.group(0)!,
            badgeLabel: '${dueDate.day} ${_capitalize(monthName)}',
          ),
        );
      }
    }

    final dateShortcut = dateShortcuts.isEmpty
        ? null
        : (dateShortcuts..sort((first, second) => first.start - second.start))
              .first;
    final priorityMatch = _priorityPattern.firstMatch(input);
    final priorityShortcut = priorityMatch == null
        ? null
        : _TitleShortcut(
            priorityMatch.start,
            priorityMatch.end,
            switch (priorityMatch.group(1)) {
              '1' => TaskPriority.high,
              '2' => TaskPriority.medium,
              _ => TaskPriority.low,
            },
            token: priorityMatch.group(0)!,
            badgeLabel: switch (priorityMatch.group(1)) {
              '1' => 'High',
              '2' => 'Medium',
              _ => 'Low',
            },
          );
    final projectMatch = _projectPattern.firstMatch(input);
    final projectShortcut = projectMatch == null
        ? null
        : _TitleShortcut(
            projectMatch.start,
            projectMatch.end,
            _resolveProjectName(projectMatch.group(1)!, existingProjects),
            token: projectMatch.group(0)!,
            badgeLabel: _resolveProjectName(
              projectMatch.group(1)!,
              existingProjects,
            ),
          );

    final shortcuts = [?dateShortcut, ?priorityShortcut, ?projectShortcut]
      ..sort((first, second) => first.start - second.start);
    final visibleShortcuts = [
      if (dateShortcut != null)
        TaskTitleShortcut(
          start: dateShortcut.start,
          end: dateShortcut.end,
          token: dateShortcut.token,
          badgeLabel: dateShortcut.badgeLabel,
          type: TaskTitleShortcutType.dueDate,
        ),
      if (priorityShortcut != null)
        TaskTitleShortcut(
          start: priorityShortcut.start,
          end: priorityShortcut.end,
          token: priorityShortcut.token,
          badgeLabel: priorityShortcut.badgeLabel,
          type: TaskTitleShortcutType.priority,
        ),
      if (projectShortcut != null)
        TaskTitleShortcut(
          start: projectShortcut.start,
          end: projectShortcut.end,
          token: projectShortcut.token,
          badgeLabel: projectShortcut.badgeLabel,
          type: TaskTitleShortcutType.project,
        ),
    ]..sort((first, second) => first.start - second.start);

    final remainingTitle = StringBuffer();
    var cursor = 0;
    for (final shortcut in shortcuts) {
      remainingTitle
        ..write(input.substring(cursor, shortcut.start))
        ..write(' ');
      cursor = shortcut.end;
    }
    remainingTitle.write(input.substring(cursor));

    return ParsedTaskTitle(
      title: remainingTitle.toString().replaceAll(RegExp(r'\s+'), ' ').trim(),
      dueDate: dateShortcut?.value,
      priority: priorityShortcut?.value,
      projectName: projectShortcut?.value,
      shortcuts: visibleShortcuts,
    );
  }

  String _capitalize(String value) =>
      '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';

  String _resolveProjectName(String shortcutName, Iterable<String> projects) {
    final normalizedShortcut = shortcutName.replaceAll('_', ' ').trim();
    for (final project in projects) {
      if (project.toLowerCase() == normalizedShortcut.toLowerCase()) {
        return project;
      }
    }
    return normalizedShortcut;
  }
}

class _TitleShortcut<T> {
  const _TitleShortcut(
    this.start,
    this.end,
    this.value, {
    required this.token,
    required this.badgeLabel,
  });

  final int start;
  final int end;
  final T value;
  final String token;
  final String badgeLabel;
}
