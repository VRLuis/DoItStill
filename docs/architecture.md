# Application Architecture

This document records the Phase 1 boundaries for the MVP. It is intentionally
small: create layers and adapters when their behavior is implemented, rather
than scaffolding empty packages for every feature specification.

## Ownership and dependencies

- **App shell and navigation** compose the application, select the active
  section, and apply the system theme. They do not own task, note, timer, or
  persistence rules.
- **Tasks and notes** own task lifecycle, metadata, filtering, projects, project
  board sections, and the task-to-note association. The rest of the app uses
  task-facing queries and commands; it does not depend on task UI or storage
  details.
- **Timer and sessions** own timer modes, elapsed-time accounting, and session
  transitions. A session may refer to a task by its public identifier or be
  standalone; timer rules do not call task storage or desktop plugins.
- **Persistence** owns the database location, schema, migrations, backups, and
  recovery. Feature-owned repositories expose domain contracts and keep SQL and
  row mapping out of presentation code.
- **Preferences** owns shared settings values and persistence contracts,
  including theme, notification, mini-player, and shortcut settings; app
  composition, integrations, and persistence adapters depend on that feature.
- **Desktop integrations** are adapters behind notification, global-shortcut,
  tray, and mini-player contracts. Each reports unavailability or failure so
  core task, note, and timer behavior remains usable without it.
- **Presentation** calls feature-facing application operations and renders
  their state. It does not issue SQL, calculate session time, or call OS plugins
  directly. Shared presentation helpers live outside the app composition layer
  so feature widgets do not depend on app-shell internals.

## Feature contracts

- Task-facing operations list tasks for a selected filter, read and save a task
  and its note, complete, archive or permanently delete a task, and expose
  changes to the interface. They also create projects and board sections,
  assign tasks to a project section, and expose the project list to the UI.
  Permanent deletion must preserve the approved focus-history data.
- Timer-facing operations expose the current timer/session state and explicit
  start, pause, resume, finish, and discard commands. Session records use
  timestamps and may link to a task identifier; switching-task rules are
  enforced by the timer/application boundary, not by widgets.
- Repository contracts use domain values and asynchronous operations. SQLite
  access is isolated behind repositories and persistence adapters; UI code
  never depends on database rows or migration details.
- Desktop contracts expose capabilities and user-facing actions, not plugin
  types. A missing capability must produce a safe fallback rather than a
  dependency from core features on a specific operating system integration.

Concrete domain models and interfaces will be introduced alongside their
implementations as features are built, keeping this boundary stable without
prebuilding unused infrastructure. `TaskStore` and `SessionStore` are now the
workspace-facing contracts; their current SQLite adapters and in-memory UI test
stores can evolve independently.

## Current foundation

`lib/main.dart` selects either the main app or a mini-player child window.
`DoRightNowApp` opens SQLite and provides task/session repositories and optional
desktop adapters to the responsive shell. `TaskWorkspace` supports task
filtering and metadata, Markdown source notes, and stopwatch/countdown/Pomodoro
controls, including standalone Pomodoro sessions with an optional task. Task
lists group by project and show completed tasks after active tasks. Persisted
session timestamps remain the source for elapsed time, and task deletion
retains session snapshots. Schema version 8 supports optional session task links,
the no-priority value, and project-specific board sections alongside theme,
notification, mini-player geometry/opacity, and global-shortcut preferences.

`DesktopIntegrationCoordinator` owns the capability state and routes timer,
tray, mini-player, notification, and quick-capture actions through feature
ports. Native integrations fail independently and retain in-app alternatives.
The Linux debug runner builds and all automated tests pass, but native behavior
has not yet been verified on Windows 11 or Fedora KDE X11/Wayland; no platform
support claim is made until those checks are completed. Statistics and Extreme
Focus Mode remain Version 2.0 features as specified.

The Linux application identifier `com.dorightnow.desktop` is a provisional
development identifier and must be confirmed before release packaging.