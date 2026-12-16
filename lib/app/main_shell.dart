import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../features/persistence/local_database.dart';
import '../features/sessions/session_coordinator.dart';
import '../features/tasks/task_repository.dart';
import '../features/tasks/task_workspace.dart';
import 'persistence_actions_dialog.dart';
import 'persistence_error_presenter.dart';
import 'theme_preference.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.persistenceErrorMessage,
    this.taskRepository,
    this.sessionCoordinator,
    this.localDatabase,
    this.database,
    this.recoveryRequired,
    this.onRecoveryComplete,
    this.themePreference = AppThemePreference.system,
    this.onThemePreferenceChanged,
    this.onPreferencesRestored,
  });

  final String? persistenceErrorMessage;
  final TaskStore? taskRepository;
  final SessionCoordinator? sessionCoordinator;
  final LocalDatabase? localDatabase;
  final Database? database;
  final DatabaseRecoveryRequired? recoveryRequired;
  final Future<void> Function()? onRecoveryComplete;
  final AppThemePreference themePreference;
  final Future<void> Function(AppThemePreference)? onThemePreferenceChanged;
  final Future<void> Function()? onPreferencesRestored;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _destinations = <_ShellDestination>[
    _ShellDestination(
      label: 'Today',
      icon: Icons.today_outlined,
      selectedIcon: Icons.today,
      section: TaskWorkspaceSection.today,
    ),
    _ShellDestination(
      label: 'Inbox',
      icon: Icons.inbox_outlined,
      selectedIcon: Icons.inbox,
      section: TaskWorkspaceSection.inbox,
    ),
    _ShellDestination(
      label: 'High Priority',
      icon: Icons.flag_outlined,
      selectedIcon: Icons.flag,
      section: TaskWorkspaceSection.highPriority,
    ),
    _ShellDestination(
      label: 'Projects',
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder,
      section: TaskWorkspaceSection.projects,
    ),
  ];

  int _selectedIndex = 1;
  int _workspaceGeneration = 0;
  String? _presentedPersistenceError;

  @override
  void initState() {
    super.initState();
    _schedulePersistenceError();
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedulePersistenceError();
  }

  void _schedulePersistenceError() {
    final message = widget.persistenceErrorMessage;
    if (message == null || message == _presentedPersistenceError) {
      return;
    }

    _presentedPersistenceError = message;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showPersistenceError(context, message);
      }
    });
  }

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  Future<void> _showPersistenceActions() async {
    final localDatabase = widget.localDatabase;
    if (localDatabase == null) {
      return;
    }
    await showPersistenceActionsDialog(
      context: context,
      localDatabase: localDatabase,
      database: widget.database,
      recoveryRequired: widget.recoveryRequired,
      onRecoveryComplete: widget.onRecoveryComplete,
      onDataChanged: () {
        if (mounted) {
          setState(() => _workspaceGeneration++);
        }
        return widget.onPreferencesRestored?.call();
      },
    );
  }

  Future<void> _selectThemePreference(AppThemePreference preference) async {
    final onThemePreferenceChanged = widget.onThemePreferenceChanged;
    if (preference == widget.themePreference ||
        onThemePreferenceChanged == null) {
      return;
    }
    try {
      await onThemePreferenceChanged(preference);
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    }
  }

  IconData get _themeIcon => switch (widget.themePreference) {
    AppThemePreference.system => Icons.brightness_auto_outlined,
    AppThemePreference.light => Icons.light_mode_outlined,
    AppThemePreference.dark => Icons.dark_mode_outlined,
  };

  Widget _buildRecoveryMessage(BuildContext context) {
    final recovery = widget.recoveryRequired!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 40,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Local data recovery required',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(recovery.userMessage),
                const SizedBox(height: 12),
                SelectableText(
                  'Preserved copy: ${recovery.preservedDatabasePath}',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _showPersistenceActions,
                  icon: const Icon(Icons.restore),
                  label: const Text('Open recovery options'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 760;
        final destination = _destinations[_selectedIndex];

        final needsRecovery =
            widget.database == null && widget.recoveryRequired != null;
        final canManagePersistence =
            widget.localDatabase != null &&
            (widget.database != null || needsRecovery);

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.center_focus_strong_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('DoRightNow'),
                    Text(
                      'FOCUS · NOTES · TASKS',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              if (widget.onThemePreferenceChanged != null)
                PopupMenuButton<AppThemePreference>(
                  tooltip: 'Theme preference: ${widget.themePreference.label}',
                  icon: Icon(_themeIcon),
                  onSelected: _selectThemePreference,
                  itemBuilder: (context) => [
                    for (final preference in AppThemePreference.values)
                      CheckedPopupMenuItem<AppThemePreference>(
                        value: preference,
                        checked: preference == widget.themePreference,
                        child: Text(preference.label),
                      ),
                  ],
                ),
              if (canManagePersistence)
                IconButton(
                  tooltip: needsRecovery ? 'Recover local data' : 'Local data',
                  onPressed: _showPersistenceActions,
                  icon: const Icon(Icons.storage_outlined),
                ),
            ],
          ),
          body: Row(
            children: [
              if (!isCompact) ...[
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _selectDestination,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final item in _destinations)
                      NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: Text(item.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: needsRecovery
                    ? _buildRecoveryMessage(context)
                    : widget.taskRepository != null &&
                          widget.sessionCoordinator != null
                    ? TaskWorkspace(
                        key: ValueKey(_workspaceGeneration),
                        taskRepository: widget.taskRepository!,
                        sessionCoordinator: widget.sessionCoordinator!,
                        section: destination.section,
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              destination.selectedIcon,
                              size: 48,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '${destination.label} view',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Feature screens will be added in later phases.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
          bottomNavigationBar: isCompact
              ? NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _selectDestination,
                  destinations: [
                    for (final item in _destinations)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: item.label,
                      ),
                  ],
                )
              : null,
        );
      },
    );
  }
}

class _ShellDestination {
  const _ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.section,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final TaskWorkspaceSection section;
}
