import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../features/desktop_integrations/desktop_integration_coordinator.dart';
import '../features/desktop_integrations/desktop_integration_ports.dart';
import '../features/persistence/local_database.dart';
import '../features/preferences/theme_preference.dart';
import '../presentation/persistence_error_presenter.dart';
import '../features/sessions/session_coordinator.dart';
import '../features/tasks/task_repository.dart';
import '../features/tasks/task_workspace.dart';
import 'persistence_actions_dialog.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.persistenceErrorMessage,
    this.taskRepository,
    this.sessionCoordinator,
    this.desktopIntegrationCoordinator,
    this.localDatabase,
    this.database,
    this.recoveryRequired,
    this.onRecoveryComplete,
    this.themePreference = AppThemePreference.system,
    this.onThemePreferenceChanged,
    this.onPreferencesRestored,
    this.onQuickCaptureRequested,
    this.quickCaptureGeneration = 0,
  });

  final String? persistenceErrorMessage;
  final TaskStore? taskRepository;
  final SessionCoordinator? sessionCoordinator;
  final DesktopIntegrationCoordinator? desktopIntegrationCoordinator;
  final LocalDatabase? localDatabase;
  final Database? database;
  final DatabaseRecoveryRequired? recoveryRequired;
  final Future<void> Function()? onRecoveryComplete;
  final AppThemePreference themePreference;
  final Future<void> Function(AppThemePreference)? onThemePreferenceChanged;
  final Future<void> Function()? onPreferencesRestored;
  final Future<void> Function()? onQuickCaptureRequested;
  final int quickCaptureGeneration;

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
      label: 'Pomodoro',
      icon: Icons.timer_outlined,
      selectedIcon: Icons.timer,
      section: TaskWorkspaceSection.pomodoro,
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMiniPlayerTheme();
  }

  void _syncMiniPlayerTheme() {
    final coordinator = widget.desktopIntegrationCoordinator;
    if (coordinator == null) {
      return;
    }
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    if (coordinator.state.isDarkTheme != isDarkTheme) {
      unawaited(coordinator.updateMiniPlayerTheme(isDarkTheme));
    }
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

  Widget _buildDesktopIntegrationStatusButton() {
    final coordinator = widget.desktopIntegrationCoordinator;
    if (coordinator == null) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<DesktopIntegrationState>(
      stream: coordinator.stateChanges,
      initialData: coordinator.state,
      builder: (context, snapshot) => IconButton(
        tooltip: 'Desktop integration status',
        icon: const Icon(Icons.desktop_windows_outlined),
        onPressed: snapshot.data == null
            ? null
            : () => _showDesktopIntegrationStatus(snapshot.data!),
      ),
    );
  }

  Widget _buildMiniPlayerButton() {
    final coordinator = widget.desktopIntegrationCoordinator;
    if (coordinator == null) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<DesktopIntegrationState>(
      stream: coordinator.stateChanges,
      initialData: coordinator.state,
      builder: (context, snapshot) {
        final capability = (snapshot.data ?? coordinator.state).capability(
          DesktopIntegrationCapability.miniPlayer,
        );
        return IconButton(
          tooltip: capability.isAvailable
              ? 'Open mini-player'
              : 'Mini-player unavailable',
          onPressed: capability.isAvailable ? _openMiniPlayer : null,
          icon: const Icon(Icons.picture_in_picture_alt_outlined),
        );
      },
    );
  }

  Widget _buildQuickCaptureButton() {
    if (widget.onQuickCaptureRequested == null) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const Key('sidebar-create-task'),
      tooltip: 'Create task',
      onPressed: () => unawaited(_requestQuickCaptureInApp()),
      icon: const Icon(Icons.add_rounded),
    );
  }

  Future<void> _requestQuickCaptureInApp() async {
    try {
      await widget.onQuickCaptureRequested?.call();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Quick capture could not be opened.')),
        );
      }
    }
  }

  Future<void> _openMiniPlayer() async {
    try {
      await widget.desktopIntegrationCoordinator?.openMiniPlayer();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The mini-player could not be opened.')),
        );
      }
    }
  }

  Future<void> _showDesktopIntegrationStatus(DesktopIntegrationState state) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Desktop integrations'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final capability in DesktopIntegrationCapability.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    state.capability(capability).isAvailable
                        ? Icons.check_circle_outline
                        : Icons.info_outline,
                  ),
                  title: Text(_capabilityLabel(capability)),
                  subtitle: Text(
                    state.capability(capability).message ??
                        _capabilityStatusLabel(
                          state.capability(capability).status,
                        ),
                  ),
                ),
            ],
          ),
          actions: [
            if (state
                .capability(DesktopIntegrationCapability.notifications)
                .isAvailable)
              TextButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  if (state.notificationsEnabled) {
                    await _setNotificationsEnabled(false);
                  } else {
                    await _showNotificationEnableExplanation();
                  }
                },
                child: Text(
                  state.notificationsEnabled
                      ? 'Disable notifications'
                      : 'Enable notifications',
                ),
              ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await _showGlobalShortcutSettings();
              },
              child: const Text('Configure shortcut'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );

  Future<void> _showGlobalShortcutSettings() async {
    final coordinator = widget.desktopIntegrationCoordinator;
    if (coordinator == null) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _GlobalShortcutSettingsDialog(
        currentAccelerator: coordinator.state.globalShortcut,
        capability: coordinator.state.capability(
          DesktopIntegrationCapability.globalShortcut,
        ),
        onSave: coordinator.setGlobalShortcut,
      ),
    );
  }

  Future<void> _showNotificationEnableExplanation() async {
    final shouldEnable = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Enable work notifications?'),
        content: const Text(
          'DoRightNow will show a silent notification when a Pomodoro work '
          'interval ends. Notifications never include task names. Your '
          'operating system can still block delivery in its notification '
          'settings; the in-app completion notice will remain available.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enable notifications'),
          ),
        ],
      ),
    );
    if (shouldEnable == true) {
      await _setNotificationsEnabled(true);
    }
  }

  Future<void> _setNotificationsEnabled(bool enabled) async {
    try {
      await widget.desktopIntegrationCoordinator?.setNotificationsEnabled(
        enabled,
      );
    } on PersistenceException catch (error) {
      if (mounted) {
        showPersistenceError(context, error.userMessage);
      }
    }
  }

  String _capabilityLabel(DesktopIntegrationCapability capability) =>
      switch (capability) {
        DesktopIntegrationCapability.notifications => 'Notifications',
        DesktopIntegrationCapability.miniPlayer => 'Mini-player',
        DesktopIntegrationCapability.systemTray => 'System tray',
        DesktopIntegrationCapability.globalShortcut => 'Global shortcut',
      };

  String _capabilityStatusLabel(DesktopIntegrationStatus status) =>
      switch (status) {
        DesktopIntegrationStatus.initializing => 'Checking availability',
        DesktopIntegrationStatus.available => 'Available',
        DesktopIntegrationStatus.unavailable => 'Unavailable',
        DesktopIntegrationStatus.failed => 'Could not initialize',
      };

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
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.center_focus_strong_rounded,
                    color: Theme.of(context).colorScheme.onPrimary,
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
                      'A CALMER WAY TO FOCUS',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              if (isCompact) _buildQuickCaptureButton(),
              _buildDesktopIntegrationStatusButton(),
              _buildMiniPlayerButton(),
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
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: _buildQuickCaptureButton(),
                    ),
                  ),
                  destinations: [
                    for (final item in _destinations)
                      NavigationRailDestination(
                        icon: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Icon(item.icon),
                        ),
                        selectedIcon: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Icon(item.selectedIcon),
                        ),
                        label: MouseRegion(
                          key: Key(
                            'navigation-destination-cursor-${item.label}',
                          ),
                          cursor: SystemMouseCursors.click,
                          child: Text(item.label),
                        ),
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
                        quickCaptureGeneration: widget.quickCaptureGeneration,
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
                        icon: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Icon(item.icon),
                        ),
                        selectedIcon: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Icon(item.selectedIcon),
                        ),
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

class _GlobalShortcutSettingsDialog extends StatefulWidget {
  const _GlobalShortcutSettingsDialog({
    required this.currentAccelerator,
    required this.capability,
    required this.onSave,
  });

  final String? currentAccelerator;
  final DesktopCapabilityState capability;
  final Future<DesktopCapabilityState> Function(String?) onSave;

  @override
  State<_GlobalShortcutSettingsDialog> createState() =>
      _GlobalShortcutSettingsDialogState();
}

class _GlobalShortcutSettingsDialogState
    extends State<_GlobalShortcutSettingsDialog> {
  static const _disabledValue = 'disabled';
  static const _shortcutOptions = <String, String>{
    'Ctrl+Shift+N': 'Ctrl + Shift + N',
    'Ctrl+Alt+N': 'Ctrl + Alt + N',
    'Alt+Shift+N': 'Alt + Shift + N',
    _disabledValue: 'Disabled',
  };

  late String _selectedValue = widget.currentAccelerator ?? _disabledValue;
  String? _message;
  bool _isSaving = false;

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _message = null;
    });
    try {
      final result = await widget.onSave(
        _selectedValue == _disabledValue ? null : _selectedValue,
      );
      if (!mounted) {
        return;
      }
      if (result.isAvailable) {
        Navigator.of(context).pop();
      } else {
        setState(
          () => _message =
              result.message ?? 'The shortcut could not be registered.',
        );
      }
    } on PersistenceException catch (error) {
      if (mounted) {
        setState(() => _message = error.userMessage);
      }
    } on Object {
      if (mounted) {
        setState(
          () => _message = 'The shortcut preference could not be saved.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Quick-capture shortcut'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Choose a system-wide shortcut. If another app already uses it, '
            'your current shortcut stays active.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _selectedValue,
            decoration: const InputDecoration(labelText: 'Shortcut'),
            items: [
              for (final entry in _shortcutOptions.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: _isSaving
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => _selectedValue = value);
                    }
                  },
          ),
          if (_message != null || widget.capability.message != null) ...[
            const SizedBox(height: 12),
            Text(
              _message ?? widget.capability.message!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: widget.capability.isAvailable
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _isSaving ? null : _save,
        child: Text(_isSaving ? 'Saving…' : 'Save shortcut'),
      ),
    ],
  );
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
