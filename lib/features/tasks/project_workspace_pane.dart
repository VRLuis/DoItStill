import 'package:flutter/material.dart';

import 'task_repository.dart';

enum _ProjectAction { delete }

enum _ProjectSectionAction { rename, delete }

enum _ProjectTaskAction { delete }

class ProjectWorkspacePane extends StatelessWidget {
  const ProjectWorkspacePane({
    required this.projects,
    required this.tasks,
    required this.selectedProject,
    required this.view,
    required this.isLoading,
    required this.loadError,
    required this.listContent,
    required this.kanbanContent,
    required this.onProjectSelected,
    required this.onProjectBack,
    required this.onViewChanged,
    required this.onCreateProject,
    required this.onDeleteProject,
    required this.onRetryLoad,
    required this.onRefresh,
    super.key,
  });

  final List<ProjectRecord> projects;
  final List<TaskRecord> tasks;
  final ProjectRecord? selectedProject;
  final ProjectViewMode view;
  final bool isLoading;
  final String? loadError;
  final Widget listContent;
  final Widget kanbanContent;
  final ValueChanged<ProjectRecord> onProjectSelected;
  final VoidCallback onProjectBack;
  final ValueChanged<ProjectViewMode> onViewChanged;
  final ValueChanged<String> onCreateProject;
  final ValueChanged<ProjectRecord> onDeleteProject;
  final VoidCallback onRetryLoad;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final selectedProject = this.selectedProject;
    if (selectedProject == null) {
      return _buildProjectList(context);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              IconButton(
                key: const Key('projects-back-button'),
                tooltip: 'All projects',
                onPressed: onProjectBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectedProject.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Project workspace',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('project-refresh-button'),
                tooltip: 'Refresh vault',
                onPressed: isLoading ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
              SegmentedButton<ProjectViewMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ProjectViewMode.list,
                    icon: Icon(Icons.view_list_outlined),
                    label: Text('List'),
                  ),
                  ButtonSegment(
                    value: ProjectViewMode.kanban,
                    icon: Icon(Icons.view_kanban_outlined),
                    label: Text('Kanban'),
                  ),
                ],
                selected: {view},
                onSelectionChanged: (selection) =>
                    onViewChanged(selection.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: view == ProjectViewMode.list ? listContent : kanbanContent,
        ),
      ],
    );
  }

  Widget _buildProjectList(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.layers_outlined,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Projects',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            '${projects.length} projects',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('project-refresh-button'),
                tooltip: 'Refresh vault',
                onPressed: isLoading ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
              FilledButton.icon(
                key: const Key('projects-create-button'),
                onPressed: () => _requestProjectCreation(context),
                icon: const Icon(Icons.add),
                label: const Text('New project'),
              ),
            ],
          ),
        ),
        Expanded(child: _buildProjectListBody(context)),
      ],
    );
  }

  Widget _buildProjectListBody(BuildContext context) {
    if (isLoading && projects.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (loadError != null && projects.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetryLoad,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (projects.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Icon(
                  Icons.folder_open_outlined,
                  size: 30,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'No projects yet',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  'Create one to bring related tasks and board sections together.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('projects-empty-create-button'),
                onPressed: () => _requestProjectCreation(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create a project'),
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: constraints.maxWidth >= 560 ? 2 : 1,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 2,
        ),
        itemCount: projects.length,
        itemBuilder: (context, index) {
          final project = projects[index];
          final projectTasks = tasks
              .where((task) => task.projectId == project.id && !task.isArchived)
              .toList(growable: false);
          final completedCount = projectTasks
              .where((task) => task.isCompleted)
              .length;
          return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('project-open-${project.id}'),
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () => onProjectSelected(project),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.folder_outlined,
                            size: 19,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            project.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            child: Text(
                              '${projectTasks.length} tasks',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                        PopupMenuButton<_ProjectAction>(
                          key: Key('project-actions-${project.id}'),
                          tooltip: 'Project actions',
                          onSelected: (action) {
                            switch (action) {
                              case _ProjectAction.delete:
                                _requestProjectDeletion(context, project);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              key: Key('project-delete-action-${project.id}'),
                              value: _ProjectAction.delete,
                              child: const Text('Delete project'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      '$completedCount completed · '
                      '${projectTasks.length - completedCount} remaining',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _requestProjectCreation(BuildContext context) async {
    final name = await _showNameDialog(
      context,
      title: 'Create project',
      fieldLabel: 'Project name',
      fieldKey: const Key('project-name-field'),
      submitLabel: 'Create project',
      submitKey: const Key('project-create-submit'),
    );
    if (name != null) {
      onCreateProject(name);
    }
  }

  Future<void> _requestProjectDeletion(
    BuildContext context,
    ProjectRecord project,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete project?'),
        content: Text(
          '“${project.name}” and its board sections will be removed. Its tasks '
          'will stay in Inbox with their notes and focus-session history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: Key('project-delete-confirm-${project.id}'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete project'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onDeleteProject(project);
    }
  }
}

class ProjectKanbanBoard extends StatelessWidget {
  const ProjectKanbanBoard({
    required this.project,
    required this.sections,
    required this.tasks,
    required this.selectedTaskId,
    required this.onCreateSection,
    required this.onRenameSection,
    required this.onDeleteSection,
    required this.onCreateTask,
    required this.onTaskSelected,
    required this.onTaskCompletionChanged,
    required this.onTaskMoved,
    required this.onDeleteTask,
    super.key,
  });

  final ProjectRecord project;
  final List<ProjectSectionRecord> sections;
  final List<TaskRecord> tasks;
  final String? selectedTaskId;
  final ValueChanged<String> onCreateSection;
  final Future<void> Function(ProjectSectionRecord, String) onRenameSection;
  final Future<void> Function(ProjectSectionRecord, String?) onDeleteSection;
  final ValueChanged<ProjectSectionRecord> onCreateTask;
  final ValueChanged<TaskRecord> onTaskSelected;
  final void Function(TaskRecord, bool) onTaskCompletionChanged;
  final void Function(TaskRecord, ProjectSectionRecord) onTaskMoved;
  final ValueChanged<TaskRecord> onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final unassignedTasks = tasks
        .where((task) => task.projectSectionId == null)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Text(
                '${sections.length} sections',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                key: const Key('projects-add-section-button'),
                onPressed: () => _requestSectionCreation(context),
                icon: const Icon(Icons.add),
                label: const Text('Add section'),
              ),
            ],
          ),
        ),
        Expanded(
          child: sections.isEmpty
              ? Center(
                  child: FilledButton.icon(
                    onPressed: () => _requestSectionCreation(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Create first section'),
                  ),
                )
              : SingleChildScrollView(
                  key: const Key('project-kanban-board'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final section in sections) ...[
                        _buildSectionColumn(
                          context,
                          section,
                          tasks
                              .where(
                                (task) => task.projectSectionId == section.id,
                              )
                              .toList(growable: false),
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (unassignedTasks.isNotEmpty)
                        _buildSectionColumn(context, null, unassignedTasks),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSectionColumn(
    BuildContext context,
    ProjectSectionRecord? section,
    List<TaskRecord> sectionTasks,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final sectionName = section?.name ?? 'Unassigned';
    final content = Container(
      width: 252,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    sectionName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (section != null)
                  IconButton(
                    key: Key('project-section-create-task-${section.id}'),
                    tooltip: 'Add task to $sectionName',
                    onPressed: () => onCreateTask(section),
                    icon: const Icon(Icons.add_rounded),
                  ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${sectionTasks.length}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (section != null) ...[
                  const SizedBox(width: 4),
                  PopupMenuButton<_ProjectSectionAction>(
                    key: Key('project-section-actions-${section.id}'),
                    tooltip: 'Section actions',
                    onSelected: (action) {
                      switch (action) {
                        case _ProjectSectionAction.rename:
                          _requestSectionRename(context, section);
                        case _ProjectSectionAction.delete:
                          _requestSectionDeletion(
                            context,
                            section,
                            sectionTasks,
                          );
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        key: Key('project-section-rename-${section.id}'),
                        value: _ProjectSectionAction.rename,
                        child: const Text('Rename section'),
                      ),
                      PopupMenuItem(
                        key: Key('project-section-delete-${section.id}'),
                        value: _ProjectSectionAction.delete,
                        child: const Text('Delete section'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: sectionTasks.isEmpty
                ? Center(
                    child: Text(
                      'No tasks in this section',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: sectionTasks.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 6),
                    itemBuilder: (context, index) =>
                        _buildTaskCard(context, sectionTasks[index]),
                  ),
          ),
        ],
      ),
    );

    if (section == null) {
      return content;
    }
    return DragTarget<TaskRecord>(
      onWillAcceptWithDetails: (details) =>
          details.data.projectId == project.id &&
          details.data.projectSectionId != section.id,
      onAcceptWithDetails: (details) => onTaskMoved(details.data, section),
      builder: (context, candidates, rejected) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: candidates.isEmpty
              ? null
              : Border.all(color: colorScheme.primary, width: 2),
        ),
        child: content,
      ),
    );
  }

  Widget _buildTaskCard(BuildContext context, TaskRecord task) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final completionAnimationDuration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final priorityColor = switch (task.priority) {
      TaskPriority.high =>
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
      TaskPriority.medium => const Color(0xFFF9A825),
      TaskPriority.low => const Color(0xFF2E7D32),
      TaskPriority.none => const Color(0xFF9E9E9E),
    };
    final priorityDescription = switch (task.priority) {
      TaskPriority.high => 'High priority',
      TaskPriority.medium => 'Medium priority',
      TaskPriority.low => 'Low priority',
      TaskPriority.none => 'No priority',
    };
    final card = AnimatedContainer(
      key: Key('project-task-completion-animation-${task.id}'),
      duration: completionAnimationDuration,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: task.id == selectedTaskId
            ? colorScheme.primaryContainer
            : task.isCompleted
            ? colorScheme.surfaceContainerHighest
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: task.id == selectedTaskId
              ? colorScheme.primary.withValues(alpha: 0.42)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: Key('project-task-card-${task.id}'),
          borderRadius: BorderRadius.circular(12),
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => onTaskSelected(task),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  key: Key('project-task-completion-${task.id}'),
                  value: task.isCompleted,
                  visualDensity: VisualDensity.compact,
                  semanticLabel: task.isCompleted
                      ? 'Mark ${task.title} as not complete'
                      : 'Mark ${task.title} as complete',
                  onChanged: (value) {
                    if (value != null) {
                      onTaskCompletionChanged(task, value);
                    }
                  },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: completionAnimationDuration,
                        curve: Curves.easeOutCubic,
                        style:
                            Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: task.isCompleted
                                  ? colorScheme.onSurfaceVariant
                                  : null,
                              decoration: task.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ) ??
                            const TextStyle(),
                        child: Text(task.title),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            task.statusName,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                          Tooltip(
                            message: priorityDescription,
                            child: Semantics(
                              label: priorityDescription,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: task.priority == TaskPriority.high
                                      ? colorScheme.tertiaryContainer
                                      : colorScheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      key: Key(
                                        'project-task-priority-${task.id}',
                                      ),
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: priorityColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      task.priority.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color:
                                                task.priority ==
                                                    TaskPriority.high
                                                ? colorScheme
                                                      .onTertiaryContainer
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (task.dueDate != null)
                            Text(
                              'Due ${_formatTaskDate(task.dueDate!)}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<Object>(
                  key: Key('task-actions-menu-${task.id}'),
                  tooltip: 'Task actions for ${task.title}',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (action) {
                    if (action is ProjectSectionRecord) {
                      onTaskMoved(task, action);
                    } else if (action == _ProjectTaskAction.delete) {
                      onDeleteTask(task);
                    }
                  },
                  itemBuilder: (context) => [
                    if (sections.length > 1)
                      for (final section in sections)
                        if (section.id != task.projectSectionId)
                          PopupMenuItem<Object>(
                            value: section,
                            child: Text('Move to ${section.name}'),
                          ),
                    PopupMenuItem<Object>(
                      key: Key('task-delete-action-${task.id}'),
                      value: _ProjectTaskAction.delete,
                      child: const Text('Delete task'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Draggable<TaskRecord>(
      data: task,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 252, child: card),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: card,
    );
  }

  String _formatTaskDate(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today';
    }
    return '${date.month}/${date.day}';
  }

  Future<void> _requestSectionCreation(BuildContext context) async {
    final name = await _showNameDialog(
      context,
      title: 'Add board section',
      fieldLabel: 'Section name',
      fieldKey: const Key('project-section-name-field'),
      submitLabel: 'Add section',
      submitKey: const Key('project-section-create-submit'),
    );
    if (name != null) {
      onCreateSection(name);
    }
  }

  Future<void> _requestSectionRename(
    BuildContext context,
    ProjectSectionRecord section,
  ) async {
    final name = await _showNameDialog(
      context,
      title: 'Rename board section',
      fieldLabel: 'Section name',
      fieldKey: Key('project-section-rename-field-${section.id}'),
      submitLabel: 'Save section',
      submitKey: Key('project-section-rename-submit-${section.id}'),
      initialValue: section.name,
    );
    if (name != null) {
      await onRenameSection(section, name);
    }
  }

  Future<void> _requestSectionDeletion(
    BuildContext context,
    ProjectSectionRecord section,
    List<TaskRecord> sectionTasks,
  ) async {
    final otherSections = sections
        .where((candidate) => candidate.id != section.id)
        .toList(growable: false);
    if (sectionTasks.isNotEmpty && otherSections.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Move the tasks first'),
          content: const Text(
            'Create another board section so these tasks have a place to go.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }

    String? destinationSectionId = otherSections.isEmpty
        ? null
        : otherSections.first.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Delete board section?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sectionTasks.isEmpty
                    ? '“${section.name}” is empty and will be removed.'
                    : '${sectionTasks.length} ${sectionTasks.length == 1 ? 'task' : 'tasks'} '
                          'will move to another section before “${section.name}” is removed.',
              ),
              if (sectionTasks.isNotEmpty) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: Key('project-section-move-target-${section.id}'),
                  initialValue: destinationSectionId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Move tasks to'),
                  items: [
                    for (final otherSection in otherSections)
                      DropdownMenuItem(
                        value: otherSection.id,
                        child: Text(otherSection.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => destinationSectionId = value);
                    }
                  },
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: Key('project-section-delete-confirm-${section.id}'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete section'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await onDeleteSection(
        section,
        sectionTasks.isEmpty ? null : destinationSectionId,
      );
    }
  }
}

Future<String?> _showNameDialog(
  BuildContext context, {
  required String title,
  required String fieldLabel,
  required Key fieldKey,
  required String submitLabel,
  required Key submitKey,
  String initialValue = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => _NameDialog(
    title: title,
    fieldLabel: fieldLabel,
    fieldKey: fieldKey,
    submitLabel: submitLabel,
    submitKey: submitKey,
    initialValue: initialValue,
  ),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.fieldLabel,
    required this.fieldKey,
    required this.submitLabel,
    required this.submitKey,
    required this.initialValue,
  });

  final String title;
  final String fieldLabel;
  final Key fieldKey;
  final String submitLabel;
  final Key submitKey;
  final String initialValue;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) {
      Navigator.of(context).pop(name);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      key: widget.fieldKey,
      autofocus: true,
      controller: _controller,
      decoration: InputDecoration(labelText: widget.fieldLabel),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: widget.submitKey,
        onPressed: _submit,
        child: Text(widget.submitLabel),
      ),
    ],
  );
}
