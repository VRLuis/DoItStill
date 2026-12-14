# Application Architecture

This document records the Phase 1 boundaries for the MVP. It is intentionally
small: create layers and adapters when their behavior is implemented, rather
than scaffolding empty packages for every feature specification.

## Ownership and dependencies

- **App shell and navigation** compose the application, select the active
  section, and apply the system theme. They do not own task, note, timer, or
  persistence rules.
- **Tasks and notes** own task lifecycle, metadata, filtering, and the
  task-to-note association. The rest of the app uses task-facing queries and
  commands; it does not depend on task UI or storage details.
- **Timer and sessions** own timer modes, elapsed-time accounting, and session
  transitions. A session refers to a task by its public identifier; timer rules
  do not call task storage or desktop plugins.
- **Persistence** implements task, note, and session repository contracts. The
  SQLite schema, migrations, backup, and file paths stay behind these adapters
  and do not leak into presentation or domain rules.
- **Desktop integrations** are adapters behind notification, global-shortcut,
  tray, and mini-player contracts. Each reports unavailability or failure so
  core task, note, and timer behavior remains usable without it.
- **Presentation** calls feature-facing application operations and renders
  their state. It does not issue SQL, calculate session time, or call OS plugins
  directly.

## Feature contracts

- Task-facing operations list tasks for a selected filter, read and save a task
  and its note, archive or permanently delete a task, and expose changes to the
  interface. Permanent deletion must preserve the approved focus-history data.
- Timer-facing operations expose the current timer/session state and explicit
  start, pause, resume, finish, and discard commands. Session records use
  timestamps and link to a task identifier; switching-task rules are enforced
  by the timer/application boundary, not by widgets.
- Repository contracts use domain values and asynchronous operations. SQLite
  adapters implement those contracts in the persistence feature; UI code never
  depends on database rows or migration details.
- Desktop contracts expose capabilities and user-facing actions, not plugin
  types. A missing capability must produce a safe fallback rather than a
  dependency from core features on a specific operating system integration.

Concrete domain models and interfaces will be introduced alongside their
implementations in Phases 2–5, keeping this boundary stable without prebuilding
unused infrastructure.

## Current foundation

`lib/app/` contains the application root and responsive navigation shell.
`lib/main.dart` only starts the app. The shell currently provides Today, Inbox,
High Priority, and Projects placeholders; Statistics stays hidden from MVP
navigation as decided. `lib/features/persistence/local_database.dart` opens a
versioned SQLite database in the application-support directory through the
desktop FFI adapter. Its schema includes tasks, editable task states, one-to-one
Markdown notes, projects, tags, and timer sessions. Session task identifiers
and title snapshots intentionally have no task foreign key so permanent task
deletion can retain focus history. Existing databases migrate sequentially in
transactions, with a SQLite online backup created before each migration. The
current schema is version 1; task/session repositories remain to be implemented,
and no desktop-integration package is wired in yet.

The Linux application identifier `com.dorightnow.desktop` is a provisional
development identifier and must be confirmed before release packaging.