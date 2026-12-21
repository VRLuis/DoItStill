# Local Persistence and Data

- **Status:** MVP and technical foundation for release.
- **Goal:** Keep data locally and allow work to be recovered after closing or restarting the application.
- **Dependencies:** task and notes model; timer and focus sessions.

## Scope

- Store tasks, notes, metadata, and timer sessions on the device.
- Store data in the operating system's application data directory, not alongside the executable.
- Persist session start and end times to restore an active session after a restart.
- Preserve optional task links on standalone Pomodoro sessions and the no-priority task value across restarts.
- Plan schema migrations, backups, export, and recovery.

## Acceptance Criteria

- Data survives application closure and restart.
- An active session is reconstructed using persisted timestamps, not only the interface's transient state.
- A schema upgrade preserves existing data or clearly reports if it cannot.
- The version 8 migration preserves task, note, tag, project, and session data while adding project board sections and task-to-section assignments.
- Each project's selected List or Kanban view is stored with that project and survives application restarts.
- Read/write failures are handled without silently overwriting data; the user is informed and recoverable information is preserved.
- The data location is appropriate for the user and operating system, and does not require administrator permissions for normal use.

## Confirmed Decisions

- The application uses Flutter/Dart for its Windows and Linux desktop interface and SQLite for local tasks, notes, metadata, and timer sessions.
- Use a versioned schema and numbered, transactional migrations. Create a protective backup before each migration.
- Version 7 adds `None` as a task priority and allows sessions without an associated task; existing session snapshots remain intact.
- Version 8 adds project-specific board sections and task section links; existing project tasks are placed in their project's default **To do** section, and new projects receive **To do**, **In progress**, and **Done** sections.
- Version 9 adds a per-project List/Kanban preference, defaulting existing projects to List.
- Offer user-triggered, restorable local database backups and explicit JSON export/import. External synchronization is out of MVP scope.
- On corruption, preserve the damaged database, explain the problem, and offer restoration from a known-good backup or export of recoverable data. Never silently overwrite it.
- Store normal application data in the operating system's application-data location, not beside the executable and without administrator permissions.