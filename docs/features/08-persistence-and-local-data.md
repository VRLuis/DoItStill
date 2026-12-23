# Local Persistence and Data

- **Status:** MVP and technical foundation for release.
- **Goal:** Keep data locally and allow work to be recovered after closing or restarting the application.
- **Dependencies:** task and notes Markdown vault; timer and focus sessions.

## Scope

- Store tasks, notes, and task metadata in the selected Markdown vault; store sessions, timer settings, and app preferences in SQLite.
- Store data in the operating system's application data directory, not alongside the executable.
- Remember the selected vault path in SQLite and reopen it on later launches.
- Persist session start and end times to restore an active session after a restart.
- Preserve optional task links on standalone Pomodoro sessions and the no-priority task value across restarts.
- Plan schema migrations, backups, export, and recovery.

## Acceptance Criteria

- Data survives application closure and restart.
- An active session is reconstructed using persisted timestamps, not only the interface's transient state.
- A schema upgrade preserves existing data or clearly reports if it cannot.
- Legacy task data remains available until the user confirms first vault setup; only that confirmed transition removes the old task and session records.
- Each project's selected List or Kanban view is stored with that project and survives application restarts.
- Read/write failures are handled without silently overwriting data; the user is informed and recoverable information is preserved.
- The data location is appropriate for the user and operating system, and does not require administrator permissions for normal use.
- First vault setup clearly confirms the irreversible cleanup; old SQLite task data and sessions are removed, while app and timer settings remain.
- After setup, the active SQLite database has no task-domain tables; backups and JSON exports contain only session/settings data.
- External task-file edits are picked up by explicit refresh or reopening; concurrent file changes are reported and require refresh before app edits can proceed.

## Confirmed Decisions

- The application uses Flutter/Dart for its Windows and Linux desktop interface. The selected Markdown vault is authoritative for tasks and task organization; SQLite stores sessions, settings, and the vault path.
- Use a versioned schema and numbered, transactional migrations. The pre-vault schema transition intentionally creates no automatic migration backups, honoring the confirmed no-backup cleanup decision.
- Version 7 adds `None` as a task priority and allows sessions without an associated task; existing session snapshots remain intact.
- Schema version 10 changes SQLite session task references to stable text IDs while retaining task-title snapshots.
- Schema version 11 stores the vault path and one-time setup marker. After the user selects a valid vault and explicitly confirms, a single transaction removes legacy task-domain tables and old sessions without a backup, preserving app preferences and timer settings.
- Offer user-triggered, restorable local database backups and explicit JSON export/import. External synchronization is out of MVP scope.
- On corruption, preserve the damaged database, explain the problem, and offer restoration from a known-good backup or export of recoverable data. Never silently overwrite it.
- Store normal application data in the operating system's application-data location, not beside the executable and without administrator permissions.