# Local Persistence and Data

- **Status:** MVP and technical foundation for release.
- **Goal:** Keep data locally and allow work to be recovered after closing or restarting the application.
- **Dependencies:** task and notes model; timer and focus sessions.

## Scope

- Store tasks, notes, metadata, and timer sessions on the device.
- Store data in the operating system's application data directory, not alongside the executable.
- Persist session start and end times to restore an active session after a restart.
- Plan schema migrations, backups, export, and recovery.

## Acceptance Criteria

- Data survives application closure and restart.
- An active session is reconstructed using persisted timestamps, not only the interface's transient state.
- A schema upgrade preserves existing data or clearly reports if it cannot.
- Read/write failures are handled without silently overwriting data; the user is informed and recoverable information is preserved.
- The data location is appropriate for the user and operating system, and does not require administrator permissions for normal use.

## Confirmed Decisions

- The application uses Flutter/Dart for its Windows and Linux desktop interface and SQLite for local tasks, notes, metadata, and timer sessions.
- Use a versioned schema and numbered, transactional migrations. Create a protective backup before each migration.
- Offer user-triggered, restorable local database backups and explicit JSON export/import. External synchronization is out of MVP scope.
- On corruption, preserve the damaged database, explain the problem, and offer restoration from a known-good backup or export of recoverable data. Never silently overwrite it.
- Store normal application data in the operating system's application-data location, not beside the executable and without administrator permissions.