# DoRightNow Implementation Plan

This is the progress checklist for developing the app in this repository. Work through the phases in order unless a dependency or documented decision requires a change. The feature specifications and product vision linked below remain the detailed sources of product scope and acceptance criteria.

## How to track progress

- Change `[ ]` to `[x]` only when the task is complete and its outcome has been verified; keep parent tasks unchecked until all their child tasks are complete.
- For implementation tasks, record the test, build, platform, or other evidence used to verify completion in the Progress Log.
- Resolve an item under **Pending decisions** by writing the chosen decision and rationale in the relevant feature specification before relying on it in implementation. Do not treat an alternative as approved by default.
- If scope or order changes, update this plan and the relevant specification together. Keep completed items checked unless later work invalidates them; if so, explain why in the log.
- Use one checkbox per independently verifiable task or decision. Add dated log entries; do not erase earlier entries.

## Project context and starting point

- Target project directory: this repository. It contains a generated Flutter desktop starter scaffold with Windows and Linux runners; its first app screen was still a template placeholder when Phase 1 began.
- Confirmed technology decisions: Flutter/Dart and SQLite, as recorded in `docs/features/08-persistence-and-local-data.md`.
- The other technology and product alternatives in the vision/specifications remain open until explicitly decided.
- The following documentation review was completed while creating this plan:
  - [x] Read `PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md`.
  - [x] Read `docs/features/README.md` and feature specifications 01–11.
- No application implementation has been verified yet; the app scaffold, feature work, tests, and release artifacts below remain unchecked.

## Phase 0 — Resolve product and platform decisions

Record decisions in the relevant specification before implementing behavior that depends on them.

- [x] Define the supported Windows versions and Linux distribution, desktop-environment, and X11/Wayland matrix; identify which integrations are supported or best-effort.
- [x] Decide MVP scope and release expectations, including which features can be deferred when a platform integration is unavailable.
- [x] Tasks and notes (`01-tasks-and-notes.md`): define task states, deletion/archive behavior and its effect on sessions, priority levels/order, date and time-zone semantics, reminder recurrence, tags/projects, “Upcoming,” and Markdown editing/rendering scope.
- [x] Timer and sessions (`02-timer-and-sessions.md`): define task switching during a session, cancel/discard behavior, Pomodoro defaults and long-break cycle, recorded-time precision/rounding, and sessions that end while the app is closed.
- [x] Notifications and breaks (`03-notifications-and-breaks.md`): define permission behavior, notification text/sound/privacy/actions, behavior while minimized/closed or suspended, and record a provisional integration candidate for Phase 1 validation.
- [x] Mini player (`04-mini-player.md`): define movement/resizing/docking/persistence, controls, transparency/theme behavior, and platform-specific fallback behavior.
- [x] System tray (`05-system-tray.md`): define displayed status, menu actions, main-window close behavior, and required support/extension limitations.
- [x] Global shortcuts (`06-global-shortcuts.md`): choose the default and customizability, quick-capture fields, conflict handling, and platform-specific availability/fallbacks.
- [x] Interface and navigation (`07-interface-and-navigation.md`): define small-window/scaling/accessibility behavior, Statistics-filter MVP visibility, Inbox/empty-state behavior, and theme preference behavior.
- [x] Persistence (`08-persistence-and-local-data.md`): define schema/migration policy, backup and export/import, corruption detection/recovery, and whether external synchronization is out of MVP scope.
- [x] Statistics (`09-productivity-statistics.md`): define time-zone/day/week boundaries, overnight sessions, estimate meaning, chart/export scope, and treatment of deleted-task, untagged, and break sessions.
- [x] Extreme Focus (`10-extreme-focus-mode.md`): define entry/exit, visible controls, and behavior if the active task changes or is deleted.
- [x] Packaging (`11-packaging-and-publishing.md`): choose supported platform versions and Linux matrix, Windows/Linux distribution formats, signing/certificate handling, release channel/versioning, and whether in-app updates are out of scope.
- [x] Create or update a concise decision record in the relevant specs so implementation and testing can refer to approved choices.

## Phase 1 — Create the app and validate the foundation

- [x] Generate the Flutter desktop app in this repository and confirm the project structure is non-empty and runnable.
- [x] Set up the agreed Flutter/Dart SDK constraints, dependencies, formatting, static analysis, and test commands; document how to run them. See [`README.md`](README.md) and `analysis_options.yaml`.
- [x] Build and launch the initial app on Fedora KDE Wayland; record toolchain versions and platform setup. See the Progress Log.
- [ ] Build and launch the initial app on Windows 11; record toolchain versions and platform setup.
- [x] Define feature boundaries and contracts for tasks/notes, timer/sessions, persistence, interface/navigation, and OS integrations; keep product rules independent of database, UI, and OS adapters. See [`docs/architecture.md`](docs/architecture.md).
- [x] Add the minimal application shell and navigation structure needed to develop and exercise features; verify wide and compact navigation in widget tests.
- [ ] Prototype and verify notifications using the provisional `flutter_local_notifications` candidate on Windows 11.
- [ ] Prototype and verify notifications using the provisional `flutter_local_notifications` candidate on Fedora KDE X11.
- [ ] Prototype and verify notifications using the provisional `flutter_local_notifications` candidate on Fedora KDE Wayland.
- [ ] Prototype and verify global shortcuts on Windows 11.
- [ ] Prototype and verify global shortcuts on Fedora KDE X11.
- [ ] Prototype and verify global shortcuts on Fedora KDE Wayland.
- [ ] Prototype and verify the system tray on Windows 11.
- [ ] Prototype and verify the system tray on Fedora KDE X11.
- [ ] Prototype and verify the system tray on Fedora KDE Wayland.
- [ ] Prototype and verify always-on-top mini-player behavior on Windows 11.
- [ ] Prototype and verify always-on-top mini-player behavior on Fedora KDE X11.
- [ ] Prototype and verify always-on-top mini-player behavior on Fedora KDE Wayland.
- [x] Record graceful-fallback requirements for unavailable integrations in the feature specifications; see specifications 03–06.
- [ ] Record platform capabilities and limitations found by the integration prototypes, and agree on any additional fallbacks.
- [x] Record preliminary package/service feasibility findings and explicitly list the still-pending integration prototypes. See [`docs/platform-integration-feasibility.md`](docs/platform-integration-feasibility.md); this does not complete the platform prototype items above.
- [ ] Verify core task, note, and timer workflows remain usable without optional integrations after those workflows are implemented.

## Phase 2 — Local data and task/notes foundations

Specification: [Local Persistence and Data](docs/features/08-persistence-and-local-data.md) and [Task and Notes Management](docs/features/01-tasks-and-notes.md).

- [x] Implement SQLite storage under each operating system's appropriate application-data directory, never beside the executable and without requiring administrator permissions. See [`lib/features/persistence/local_database.dart`](lib/features/persistence/local_database.dart).
- [x] Define and implement the task, note, metadata, and session schema using the approved product decisions. See [`lib/features/persistence/local_database.dart`](lib/features/persistence/local_database.dart).
- [x] Implement schema versioning and migrations; test that upgrades preserve existing data or clearly report recoverable failures. Versioned sequential migrations, protective backups, existing-row preservation, and rollback on failure are verified by [`test/features/persistence/local_database_test.dart`](test/features/persistence/local_database_test.dart).
- [x] Implement safe read/write error handling that informs the user and does not silently overwrite recoverable data. `LocalDatabase` wraps failures in a user-message-bearing `PersistenceException` and makes writes transactional; startup and task-workspace read/write failures display safe messages. Widget and repository tests verify the error paths and rollback.
- [x] Implement and test the approved backup, export/import, and corruption-recovery behavior. User backup restoration, JSON round-trip and invalid-input rollback, damaged-database preservation, recoverable export, and known-good restoration pass in the persistence suite.
- [x] Implement task creation, selection, editing, and deletion/archive behavior according to the approved lifecycle rules. Tasks can be created, updated, archived/restored, and permanently deleted with a confirmation; linked session history is retained.
- [x] Associate one note with the correct task and support the approved Markdown editing/rendering scope, including checklists, bold text, and code blocks. Per-task Markdown source editing, persistence, and live preview are covered by repository and widget tests.
- [x] Implement approved priority, due-date, reminder, tag/project, and Today/Upcoming behaviors and sorting/filtering. Tasks support editable date-only due dates and local wall-clock reminder times, project/tag assignment, and filters for Today, Upcoming, priority, project, and tag. Upcoming excludes overdue tasks; repository sorting and persistence are covered by task tests. OS notification delivery is not part of this task-feature implementation.
- [x] Verify task and note changes survive closing and reopening the app and remain associated with the correct task. Repository tests cover reopening, note association, reversible archiving, and deletion/session retention.
- [x] Add tests for task/note rules, persistence, migrations, data failures, and the agreed deletion/session behavior. See persistence and task/session repository/widget tests.

## Phase 3 — Timer and focus sessions

Specification: [Timer and Focus Sessions](docs/features/02-timer-and-sessions.md).

- [x] Implement configurable Pomodoro work, short-break, and long-break cycles using the approved rules. Settings persist with 25/5/15-minute defaults; the fourth completed work interval recommends a long break. Coordinator and settings tests cover cycle transitions and persistence.
- [x] Implement a free stopwatch and a custom-duration countdown. Stopwatch sessions remain untimed; timed countdown and Pomodoro sessions complete at their exact target boundary.
- [x] Link each session to its active task and expose clear start, pause, resume, completion, and approved cancel/discard transitions. Discard requires explicit confirmation, and switching to another task requires pausing and confirming; workspace tests cover both safeguards.
- [x] Persist session start/end timestamps and state; restore an active session after application restart using persisted time, not UI refresh ticks. `SessionRepository` reconstructs elapsed time from persisted timestamps, and coordinator tests cover reconciliation after reopen.
- [x] Record completed session time exactly once in the task's history, including pause/resume and application restart cases. Completion uses a transactional state transition at the exact target timestamp; tests cover repeated checks and duplicate prevention.
- [x] Implement approved active-task-switching and “session ends while app is closed” behavior. The workspace shows the next-phase recommendation without starting it, and app recovery displays one in-app completion notice.
- [x] Test time boundaries, mode transitions, persistence/recovery, precision/rounding, and prevention of duplicated elapsed time. Focused session, persistence, workspace, and app-recovery tests pass; evidence and suite limitations are recorded in the Progress Log.

## Phase 4 — Main interface and navigation

Specification: [Interface and Navigation](docs/features/07-interface-and-navigation.md).

- [x] Build the responsive workspace with sidebar navigation and centered section content; open task details, notes, metadata, and session controls in a popup dialog.
- [x] Implement the agreed Today, Inbox, High Priority, Projects, and Statistics navigation, respecting the MVP/version 2.0 decision for Statistics. Statistics remains deferred to Version 2.0; MVP navigation includes the other four destinations.
- [x] Implement priority/date sorting and a quick-play action that starts or activates the selected task's timer. Repository ordering is retained, and quick-play uses the existing session safeguards.
- [x] Provide the agreed narrow-window layout, scaling, empty states, and accessibility behavior.
- [x] Add independently creatable projects with List/Kanban workspaces and project-specific board sections; new projects start with To do, In progress, and Done columns.
- [x] Add accessible task creation at each board-section footer and support moving tasks without changing their task status.
- [x] Move task quick capture to the sidebar plus (compact app bar fallback) and remove duplicate list-level create actions.
- [x] Implement keyboard as well as mouse navigation for essential actions.
- [x] Implement light/dark theme behavior and the approved system-theme preference. System, light, and dark preferences persist across restarts.
- [x] Verify navigation preserves task/note association and timer state while changing filters and selected tasks.

## Phase 5 — Desktop integrations

Implement each as an adapter around app behavior. Failure or unavailability must not prevent use of core task, note, or timer functionality.

### Notifications and breaks

Specification: [Notifications and Breaks](docs/features/03-notifications-and-breaks.md).

- [x] Notify the user when a work interval ends, using approved generic content and privacy behavior. Notifications are opt-in and silent; OS-level notification settings may still suppress delivery.
- [x] Implement the 2-minute snooze and skip-break actions and continue the timer flow according to the approved rules. Snooze reschedules in the running app; Skip does not auto-start a break.
- [x] Handle missing notification services, failed preference reads, and adapter errors without blocking the session; show capability status and retain the in-app notice. OS-level permission denial cannot be queried uniformly and remains a platform verification item.
- [ ] Verify behavior on Windows and the supported Linux environments, including relevant minimized/closed/suspend cases.

### Floating mini player

Specification: [Floating Mini Player](docs/features/04-mini-player.md).

- [x] Implement opening and closing the compact floating window from the main app.
- [x] Show the active task and remaining time and reflect task/timer state changes.
- [x] Apply approved always-on-top, transparency, controls, sizing, and persistence behavior where supported.
- [x] Provide an understandable fallback when the OS/window manager cannot provide a requested property.
- [ ] Verify on Windows and each supported Linux session, explicitly recording Wayland limitations.

### System tray

Specification: [System Tray](docs/features/05-system-tray.md).

- [x] Implement the tray/indicator icon and approved timer status/menu actions, including pause/resume and reopening the main window.
- [x] Keep tray and main-window actions synchronized with the same timer state.
- [x] Provide equivalent in-window controls and a clear fallback when the tray is unavailable.
- [ ] Verify on Windows and supported Linux environments (including GNOME/KDE requirements) and document limitations.

### Global shortcuts

Specification: [Global Keyboard Shortcuts](docs/features/06-global-shortcuts.md).

- [x] Register the approved global shortcut and open the approved quick-task capture flow from another application.
- [x] Save captured tasks and make them discoverable in the app.
- [x] Communicate registration conflicts/failures and retain an in-app capture alternative.
- [ ] Verify on Windows and the supported X11/Wayland sessions; document security and platform limits.

## Phase 6 — MVP integration and acceptance

- [x] Integrate task/notes, persistence, timer, interface, and desktop adapters without circular dependencies or direct access to other features' internals.
- [ ] Walk through every acceptance criterion in specifications 01–08 and mark this phase complete only when each has evidence.
- [x] Test fresh install, normal use, application close/restart, data recovery/error paths, and optional-integration failure/fallback paths.
- [x] Run formatting, static analysis, and the relevant automated test suites; fix failures rather than suppressing them.
- [ ] Verify Windows and Linux builds, including the chosen Linux desktop/session matrix; record versions and known limitations.
- [x] Update affected specifications and this checklist with verified behavior and any remaining limitations.

### Phase 6 acceptance evidence

| Specification | Automated evidence reviewed | Remaining verification |
| --- | --- | --- |
| 01 — Tasks and notes | Task repository/workspace, Markdown preview, and title-shortcut tests | None known in the automated local workflow. |
| 02 — Timer and sessions | Session repository/coordinator/settings and workspace tests | Native app lifecycle beyond the previously recorded Linux launch smoke remains unverified on Windows. |
| 03 — Notifications and breaks | Integration coordinator and notification preference-store tests | Live delivery, permissions, action callbacks, and lifecycle on target platforms. |
| 04 — Mini player | Window configuration/surface and preference-store tests | Native window behavior and requested properties on target platforms. |
| 05 — System tray | Integration coordinator tests with test adapters | Native icon/menu behavior on target platforms. |
| 06 — Global shortcuts | Coordinator, quick-capture dialog, and shortcut preference-store tests | OS registration and activation on target platforms. |
| 07 — Interface and navigation | App and task-workspace widget tests | Manual acceptance on target platforms. |
| 08 — Persistence and local data | Database, preference-store, app-startup, recovery, and export/restore tests | Windows data-path behavior and fresh-install verification on a clean Windows system. |

Specs 03–06 now record their platform-specific verification gaps. Therefore the
full acceptance walkthrough and Windows/Fedora KDE X11/Wayland matrix remain
open; no native integration compatibility claim is made.

## Phase 7 — Version 2.0 features

### Productivity statistics

Specification: [Productivity Statistics](docs/features/09-productivity-statistics.md).

- [ ] Calculate local focus totals by day and week using approved time-zone and period-boundary rules.
- [ ] Show time distribution by tag and estimated-versus-actual duration using the approved definitions.
- [ ] Represent empty periods and untagged/deleted-task/break cases without errors or misleading results.
- [ ] Ensure statistics do not modify tasks or sessions; test calculations and boundaries.
- [ ] Verify all acceptance criteria in specification 09 and update the Statistics navigation/view.

### Extreme Focus Mode

Specification: [Extreme Focus Mode](docs/features/10-extreme-focus-mode.md).

- [ ] Enter/exit the mode using the approved controls and show only the approved note editor and discreet time indicator.
- [ ] Preserve the current task, note association, and timer state; keep edits synchronized and persisted.
- [ ] Handle active-task change/deletion according to the approved decision without interrupting or restarting a session.
- [ ] Verify all acceptance criteria in specification 10, including return to the previous app state.

## Phase 8 — Packaging, publishing, and release

Specification: [Packaging and Publishing](docs/features/11-packaging-and-publishing.md) and [Product Vision](PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md).

- [ ] Configure the approved Windows installer/package and Linux package format(s), dependencies, permissions, and signing approach.
- [ ] Build release artifacts on their corresponding target platforms and test installation and launch on clean supported machines.
- [ ] Verify user data is outside the installation directory and survives a normal upgrade; verify uninstall behavior matches the documented policy.
- [ ] Document supported OS versions, Linux distributions/desktops/sessions, dependencies, installation, upgrade, and uninstall steps.
- [ ] Define and apply the approved versioning policy, release notes, and separate platform downloads.
- [ ] State clearly that updates are manual unless in-app updates are separately decided, implemented, and verified.
- [ ] Complete the final release checklist for every supported platform and record artifact names, versions, and verification evidence.

## Definition of done

- [ ] All approved MVP acceptance criteria pass on the supported platforms, including documented fallbacks for unavailable OS integrations.
- [ ] All planned Version 2.0 acceptance criteria pass if Version 2.0 is included in the release scope.
- [ ] Packaging, installation, upgrade/data-preservation, documentation, and release checks pass for every published target.
- [ ] No unresolved product decision is silently assumed by shipped behavior; deferred decisions and limitations are documented.
- [ ] This plan and the feature specifications reflect the final verified state.

## Progress Log

| Date | Phase/task | Verification evidence or decision recorded |
| --- | --- | --- |
| 2026-12-03 | Initial documentation review and plan creation | Read the product vision, feature index, and feature specifications 01–11. App scaffold is still empty (`flutter.create`). |
| 2026-12-03 | Phase 0 product and platform decisions | User-confirmed decisions recorded in feature specifications 01–11. Windows 11 and latest stable Fedora KDE are the beta targets; X11 and Wayland are targeted, but Linux-session verification remains pending because the user cannot test them at present. `flutter_local_notifications` is a provisional candidate only; platform validation remains in Phase 1. |
| 2026-12-03 | Phase 1 foundation started | Corrected the earlier stale scaffold note: generated Windows/Linux desktop runners are present. Replaced the starter screen with a responsive navigation shell and documented feature boundaries in `docs/architecture.md`. The environment has no `flutter` or `dart` executable, so dependency resolution (including refreshing `pubspec.lock`), formatting, analysis, widget tests, desktop launches/builds, and OS-integration prototypes remain unverified. |
| 2026-12-14 | Phase 1 app runnability verification | Flutter 3.50.3 / Dart 3.14.3 was downloaded to temporary session storage and checksum-verified; `flutter pub get` succeeded and `flutter test` passed both widget tests. `flutter run -d linux --no-pub` reached CMake but failed because `gtk+-3.0` development files (`gtk3-devel`) are missing; administrator access is unavailable. The scaffold/runnability item remains unchecked until a native desktop launch succeeds. |
| 2026-12-14 | Phase 1 Linux app launch verified | After GTK 3.24.52 development files became available, Flutter 3.50.3 / Dart 3.14.3 built `build/linux/x64/debug/bundle/do_right_now` and launched it with `flutter run -d linux --no-pub --no-resident`. The generated CMake cache had a stale `/usr/local` install prefix, so it was reconfigured to use the local bundle directory. GTK theme/cursor warnings did not prevent startup. The app structure/runnability item is complete; Windows verification and the separate Phase 1 build/launch checklist item remain open. |
| 2026-12-14 | Phase 1 toolchain setup | Confirmed the SDK constraints, Flutter/test dependencies, `flutter_lints` analysis configuration, and documented `dart format`, `flutter analyze`, and `flutter test` commands. Earlier SDK verification recorded successful dependency resolution and widget tests; formatter and analyzer commands could not be rerun in the current environment because Flutter and Dart are not on `PATH`. |
| 2026-12-14 | Phase 1 shell and integration feasibility status | The existing widget tests cover wide and compact navigation and previously passed with Flutter 3.50.3 / Dart 3.14.3. This Fedora Linux 44 KDE Wayland host (GTK 3.24.52) exposes D-Bus notification, StatusNotifier, and KGlobalAccel services, but no app-level prototypes or plugin behavior have been verified; Flutter/Dart are currently unavailable on `PATH`. Windows 11 and Fedora KDE X11 are unavailable here, and task/note/timer workflows are not implemented yet, so their integration-independent fallback behavior remains unverified. |
| 2026-12-14 | Phase 2 SQLite storage location | Added a desktop SQLite FFI adapter that creates and opens `do_right_now.sqlite` in the OS application-support directory, plus a test for location and close/reopen persistence. Schema and migrations remain the next Phase 2 tasks. |
| 2026-12-14 | Phase 2 task and session schema | Added version-1 tables for tasks, editable states, notes, projects, tags, tag assignments, and timer sessions, with defaults and constraints based on confirmed decisions. Verified by test design that notes and tag assignments cascade on task deletion while session history is retained; runtime tests remain blocked because Flutter/Dart are unavailable on `PATH`. Migrations and repositories remain open. |
| 2026-12-14 | Phase 2 schema migrations | Added sequential transactional migrations with a SQLite online backup before each step, starting with migration 0-to-1. The focused persistence suite passes, verifying existing-row preservation, pre-migration backup contents, and rollback after migration failure; the migration checklist item is complete. |
| 2026-12-14 | Phase 2 persistence error boundary | Added `PersistenceException` with safe messages for open/read/write failures and transactional writes. The focused suite passes read-preservation and write-rollback tests; application startup integration was added afterward, while task/session read/write callers remain pending. |
| 2026-12-14 | Phase 2 startup persistence errors | The app now opens the local database during startup and displays safe opening errors in a dismissible banner. A widget test verifies the failure path; read/write errors remain to be connected when task/session workflows exist. |
| 2026-12-14 | Phase 2 task and session workflows | Added task/session store contracts and SQLite repositories, an integrated task workspace with notes and stopwatch/countdown session controls, confirmation for permanent deletion/discard/task switching, and safe read/write banners. Tests cover task/note persistence and associations, archive/delete behavior, retained session history, timestamp-based pause/resume/reopen, rollback, and workspace errors. Full Pomodoro cycles, countdown auto-completion, Markdown preview, metadata filters, and closed-app completion notices remain open. |
| 2026-12-15 | Phase 2 Markdown preview | Added a live Markdown preview for checklist items, bold text, and fenced code blocks while preserving source editing and saving. `flutter test test/features/tasks/markdown_note_preview_test.dart test/features/tasks/task_workspace_test.dart` passes, including live preview updates and empty-note rendering. |
| 2026-12-15 | Phase 2 backup and recovery | `flutter test test/features/persistence/local_database_test.dart` passes all 10 tests, including user backup restore, JSON export/import and invalid-input rollback, damaged-file preservation, recoverable-data export, and restoration from a known-good backup. The app exposes these actions through its persistence dialog. |
| 2026-12-15 | Phase 2 task metadata and filters | Added date-only due dates, local wall-clock reminders, project/tag assignment, editable task metadata, Today/Upcoming/high-priority/project/tag filters, and priority/date ordering tests. `flutter test test/features/tasks test/features/persistence` passes all 25 tests. `flutter analyze` reports 21 informational diagnostics and exits nonzero; the full `flutter test` run remains blocked by a 10-minute timeout in the corrupt-database recovery widget test. OS notification delivery remains outside Phase 2 task metadata. |
| 2026-12-15 | Phase 3 timer sessions | Added persisted Pomodoro settings and schema-2 migration defaults, exact-boundary timed completion, cycle recommendations, startup reconciliation, and workspace controls/notices. `flutter test test/features/persistence/local_database_test.dart` passes 12 tests; `flutter test test/features/sessions test/features/tasks/task_workspace_test.dart` passes 20; the isolated app recovery test passes. Legacy schema-1 SQLite backups and JSON exports restore with defaults. `dart format --set-exit-if-changed lib test` and `git diff --check` pass. The combined app suite remains blocked by the existing corrupt-database recovery widget test; `flutter analyze` exits nonzero for an unrelated unused local in `test/features/tasks/task_repository_test.dart:129` plus informational diagnostics. No Windows/Linux GUI smoke test was run. |
| 2026-12-16 | Phase 4 main interface and navigation | Completed the shared responsive workspace, approved MVP navigation and Inbox filtering, quick-play, persisted system/light/dark themes, keyboard/accessibility behavior, and task/note/session continuity. `flutter test` passes all 78 tests, including 18 workspace tests; formatting and `git diff --check` pass. `flutter analyze` reports 34 informational lint findings. No platform-specific desktop integration tests were run; Statistics remains deferred to Version 2.0 as specified. |
| 2026-12-16 | Phase 5 platform feasibility review | Added [`docs/platform-integration-feasibility.md`](docs/platform-integration-feasibility.md). Reviewed published package behavior and inspected Fedora 44 KDE Wayland notification actions, StatusNotifier host, and GlobalShortcuts portal. No Flutter adapter prototype was run; Windows 11 and Fedora KDE X11 remain unavailable, and all Phase 1 prototype checks stay open. No dependencies or compatibility claims were added. |
| 2026-12-16 | Phase 5 notifications and breaks | Added opt-in notification preferences with a schema-v4 migration, a `flutter_local_notifications` adapter for generic silent Windows/Linux notices, and coordinator-owned Snooze 2 min/Skip handling plus in-app recovery. Focused notification, persistence, coordinator, and app tests pass; the Linux debug build succeeds. Native notification delivery/actions and OS permission behavior remain unverified; Windows 11 and Fedora KDE X11 are unavailable. |
| 2026-12-16 | Phase 5 mini player, tray, and global shortcuts | Implemented the multi-window mini-player with persisted geometry/opacity and timer/theme updates, a status tray with Open/Pause/Resume/Quit actions, and a configurable persisted quick-capture shortcut with an in-app alternative. `flutter test` passes all 103 tests, `flutter analyze --no-fatal-infos` reports no errors, and `flutter build linux --debug` succeeds. Native interaction is not verified on Windows 11 or Fedora KDE X11/Wayland; those platform checklist items remain open. |
| 2026-12-16 | Phase 5 Linux launch smoke | `flutter run -d linux --no-pub --no-resident` built and reached the display; GTK theme parsing and cursor warnings did not prevent launch. The app process was stopped after startup evidence was captured. Tray, shortcut, and mini-player interactions and all Windows/X11/Wayland compatibility checks remain unverified. |
| 2026-12-17 | Phase 6 integration audit and local verification | Removed app/session/integration dependency cycles by placing shared preference contracts and models under `features/preferences`, using a task ID in `SessionPanel`, and moving the shared persistence-error presenter outside app composition. Reviewed specs 01–08 and recorded each test evidence group and native gaps. Flutter 3.50.3 / Dart 3.14.3: all 103 tests pass, formatting is clean, analysis has no errors (44 informational diagnostics), and the Linux debug build succeeds. Windows and Fedora KDE X11/Wayland behavior remain unverified; Phase 6 acceptance and platform-matrix items stay open. |
| 2026-12-17 | Phase 4 project workspaces | Added first-class project creation, independent project board sections, List/Kanban views, lane task creation and movement, and a sidebar plus task-capture action. Version 8 migrates existing project tasks to each project's default To do section. All 114 tests pass; `flutter analyze --no-fatal-infos` succeeds with 45 informational diagnostics, Dart formatting is clean, and `git diff --check` passes. No Windows/Linux desktop runtime smoke test was performed for this UI change. |
| 2026-12-17 | Centered section content and task-details dialog | Replaced persistent task-details panes with centered section content and a bounded task dialog while retaining note autosave and timer/session controls. Focused workspace tests and all 115 `flutter test` tests pass; `flutter analyze --no-fatal-infos` reports no errors (45 informational diagnostics); formatting, `git diff --check`, and `flutter build linux --debug` pass. |