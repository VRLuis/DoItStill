import 'package:flutter/material.dart';

import 'task_title_shortcut_parser.dart';

class TaskTitleShortcutBadge extends StatelessWidget {
  const TaskTitleShortcutBadge({required this.shortcut, super.key});

  final TaskTitleShortcut shortcut;

  @override
  Widget build(BuildContext context) {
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
}
