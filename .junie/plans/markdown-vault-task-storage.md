---
sessionId: session-261221-162255-15uc
---

# Requirements

### Goal
Let DoRightNow use an markdown vault as the source of truth for tasks and task organization, so task data is readable and editable as ordinary Markdown files.

### Confirmed decisions
- Select a vault folder inside the app and remember it between launches.
- Store one Markdown file per task in a managed `Tasks/` subfolder; use Markdown config files for projects, sections, and editable task statuses.
- Use standard checkbox syntax plus visible inline fields; do not require an markdown plugin.
- Refresh or reopen the vault to pick up edits made outside DoRightNow; no live file watcher in this scope.
- Keep future focus-session history and app/timer settings in SQLite. Use a stable task ID so session links survive file moves and renames.
- Do not import old SQLite tasks. On vault setup, clear old task and session data without creating a backup; preserve app and timer settings.

### Scope
- **In scope:** vault selection and remembered location; Markdown task and project storage; bidirectional task-file edits; refresh/reopen handling; stable session-to-task IDs; one-time SQLite cleanup.
- **Out of scope:** markdown plugin/API integration, live filesystem watching, old task/session migration, and SQLite as an active task source.

### Acceptance criteria
- A selected vault uses `Tasks/` and `Projects/` Markdown data without treating unrelated vault notes as tasks.
- Task fields and note bodies survive app edits, external edits followed by refresh/reopen, and file renames/moves.
- Existing task workspace behavior (including project boards, statuses, priorities, tags, reminders, and task-note editing) continues through the storage contract.
- First vault setup clearly confirms the irreversible cleanup; task records and old sessions are removed, while app and timer settings remain.
- Missing folders, malformed files, and file read/write conflicts are reported without silently overwriting user content.

# Technical Design

### Current implementation
- `lib/features/tasks/task_repository.dart` defines `TaskStore`, task/project/status records, and the SQLite-backed `TaskRepository`. Its identifiers are integers; `TaskWorkspace` consumes the `TaskStore` abstraction, and `lib/app/main_shell.dart` already accepts that abstraction.
- `lib/features/sessions/session_repository.dart` and `lib/features/sessions/session_coordinator.dart` use integer task IDs; `SessionRecord` also keeps a task-title snapshot.
- `lib/app/do_right_now_app.dart` currently constructs task, session, and preference repositories together in `_initializePersistence()`. `lib/features/persistence/local_database.dart` owns their SQLite schema and migrations.
- `docs/features/01-tasks-and-notes.md` requires projects that may exist without tasks, editable statuses, and project-specific board sections. `docs/architecture.md` describes task and session stores as independent boundaries.

### Key decisions
- Replace the active SQLite task adapter with a `MarkdownTaskStore` implementing `TaskStore`; retain the existing workspace-facing separation rather than putting file I/O in widgets.
- Use stable string IDs in task/project/config files and in SQLite session references, updating task/session contracts and the SQLite session schema accordingly.
- Store the selected vault path as an app preference in SQLite. Keep session records, Pomodoro settings, and other app preferences there; do not use SQLite as a task cache or sync authority.
- Perform the user-requested no-backup cleanup only after a valid vault is selected and the user confirms. Remove legacy task-domain and session records/tables while retaining preferences and timer settings.

### Data model and Markdown contract
- Use `<vault>/Tasks/<title-slug>-<stable-id>.md` for tasks, `<vault>/Projects/<title-slug>-<stable-id>.md` for project definitions, and a Markdown config file under `Projects/` for global task statuses.
- Each task file begins with a standard checkbox task line and visible, app-managed inline fields such as `id::`, `status::`, `priority::`, `due::`, `reminder::`, `project::`, `section::`, `tags::`, and `archived::`; the remaining Markdown is the task note body. `status:: in-progress` distinguishes that state from the ordinary unchecked state; a checked box represents completion. The app parses these fields itself and requires no markdown plugin.
- Project files carry stable IDs, project names, view mode, and section definitions; global status definitions remain editable in Markdown. Task and project filenames may change without changing their IDs.
- Change `TaskRecord`, `TaskStore`, `SessionRecord`, `SessionStore`, and `SessionCoordinator` identifier signatures to use stable string IDs; SQLite session records continue retaining their task-title snapshot.

### Architecture diagram
```mermaid
graph LR
  VP[Vault folder picker] --> PREF[Saved vault path]
  PREF --> APP[DoRightNowApp]
  APP --> TS[MarkdownTaskStore]
  UI[TaskWorkspace] --> TS
  TS --> MD[Tasks and project Markdown]
  UI --> SC[SessionCoordinator]
  SC --> SS[SQLite SessionStore]
  SS --> DB[SQLite sessions and settings]
  MD -. stable task ID .-> SS
```

### File structure
- Add `lib/features/tasks/markdown_task_store.dart` and a focused Markdown codec for parsing/serializing task and project files.
- Add a vault-location preference contract and SQLite adapter under `lib/features/preferences/` and `lib/features/persistence/`, plus a Windows/Linux-compatible folder-picker adapter.
- Update `lib/features/tasks/task_repository.dart` domain contracts, `lib/features/sessions/session_repository.dart`, `lib/features/sessions/session_coordinator.dart`, `lib/features/persistence/local_database.dart`, and `lib/app/do_right_now_app.dart` for stable IDs, storage composition, and the one-time cleanup.
- Add vault setup/refresh UI under `lib/app/` or the task feature as appropriate; update `docs/architecture.md` and the task/persistence feature specs to record the confirmed storage boundary.
- Add Markdown store/codec tests and update task, session, and app-startup tests under `test/features/` and `test/app/`.

### Risks and mitigations
- External edits can race with app edits: compare the current file with the version read before writing, show a conflict, and require refresh rather than overwriting silently.
- Duplicate or malformed IDs/configuration must produce a visible recovery error; do not rewrite unrelated Markdown files.
- The no-backup SQLite cleanup is irreversible by choice; require explicit confirmation and do not clear anything if the vault path is invalid or inaccessible.

# Testing

### Validation approach
- Extend the existing repository-oriented tests (`test/features/tasks/task_repository_test.dart`, session tests, and `test/app/do_right_now_app_test.dart`) to cover the Markdown adapter, string IDs, vault selection, cleanup, and retained settings.
- Exercise the new codec and filesystem adapter using temporary directories so tests verify actual Markdown round trips and file operations without depending on an markdown installation.
- Run `flutter analyze` and `flutter test`; verify the folder picker and application build on Windows and Linux where the environment permits.

### Key scenarios
- Parse and serialize a task with each supported field and a multiline Markdown note; confirm title, checkbox/status, dates, priority, tags, project/section, archive state, and stable ID are preserved.
- Create, update, archive, and delete tasks; create standalone projects, edit statuses and sections, and preserve project view settings using Markdown files.
- Rename or move a task file and confirm its stable ID still links new SQLite sessions to the task.
- Modify a task file externally, refresh/reopen the vault, and confirm the UI shows the latest content; simulate a concurrent change during a save and confirm it is not overwritten.
- Select and remember a vault folder; handle missing/unavailable paths without falling back to SQLite tasks.
- Confirm first setup clears legacy task/session data exactly once without a backup, while preserving app preferences and timer settings; verify cancellation leaves existing SQLite data untouched.

### Edge cases
- Ignore Markdown files outside `Tasks/`; report malformed task/project files and duplicate IDs without corrupting valid files.
- Verify empty vaults, missing managed folders, invalid dates/status values, filesystem permission failures, and interrupted writes are handled visibly and safely.

# Delivery Steps

### ✓ Step 1: Move task and session contracts to stable IDs
Task and session contracts use stable Markdown-backed identifiers while preserving SQLite session storage.
- Update task, project, section, and status identifiers in `lib/features/tasks/task_repository.dart` from SQLite-generated integers to stable string IDs.
- Update `SessionRecord`, `SessionStore`, and `SessionCoordinator` signatures in `lib/features/sessions/session_repository.dart` and `lib/features/sessions/session_coordinator.dart` to accept stable string task IDs.
- Update the SQLite session schema and row mapping in `lib/features/persistence/local_database.dart`; retain session timestamps and task-title snapshots.
- Adapt workspace call sites, test fakes, and session tests to the new identifiers; verify linked and standalone sessions still behave correctly.

### ✓ Step 2: Implement Markdown task and project storage
A file-backed `TaskStore` reads and writes tasks and organization data in the selected vault’s managed Markdown folders.
- Add `MarkdownTaskStore` and a Markdown codec under `lib/features/tasks/` for `<vault>/Tasks/` task files and `<vault>/Projects/` project/config files.
- Implement the agreed checkbox-plus-inline-field contract, stable IDs, task note bodies, project view modes, sections, statuses, and all current task-store operations.
- Preserve title-based readable filenames while retaining stable IDs across app-managed renames and external moves.
- Add temporary-directory tests for parsing/serialization, CRUD, standalone projects, malformed files, duplicate IDs, and round-trip data preservation.

### ✓ Step 3: Connect vault selection and clean legacy SQLite data
DoRightNow opens a remembered vault and uses Markdown for tasks while SQLite retains only sessions and app/timer preferences.
- Add a Windows/Linux-compatible folder picker and persist the selected vault path through an app preference store; show setup or recovery UI when no usable folder is configured.
- Update `DoRightNowApp._initializePersistence()` and quick capture to use the Markdown `TaskStore`, while retaining the SQLite session and preference repositories.
- After selecting a valid vault, require explicit confirmation, then clear old SQLite task-domain and session data without a backup; preserve app preferences and timer settings and prevent the reset from running again.
- Update schema initialization/migrations and task/persistence documentation so the active SQLite database no longer stores tasks; test cancellation, first setup, restart, and preservation of settings.

### ✓ Step 4: Add vault refresh and safe external-edit handling
External Markdown changes appear after refresh or reopening, and conflicts or filesystem failures cannot silently overwrite vault content.
- Add a rescan/refresh action to the task workspace and reload files on vault startup; do not add a live filesystem watcher.
- Preserve the selected task by stable ID after refresh and show updated task/project content from disk.
- Detect files changed externally since they were loaded and report a conflict instead of overwriting them; surface inaccessible vaults and read/write errors.
- Test external edits, moves/renames, conflicting writes, invalid files, and Windows/Linux filesystem behavior; run the existing widget and feature test suites.