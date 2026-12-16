---
sessionId: session-261216-093436-bot2
---

# Requirements

### Overview & Goals
Complete Phase 4, Main interface and navigation, using the existing Flutter workspace as the foundation rather than rebuilding the application shell.

### Scope
- Finish the sidebar/filter, task-list, and selected-task details/notes/timer workspace for desktop and narrow windows.
- Keep Today, Inbox, High Priority, and Projects as MVP navigation destinations. Statistics remains out of scope until Version 2.0.
- Define Inbox as tasks whose status name is not `Done` and which have no project; the existing archived-task control continues to govern archived visibility.
- Preserve the existing priority-then-due-date ordering and add a per-task quick-play action that starts or focuses that task’s timer.
- Support essential mouse and keyboard navigation, visible focus, readable text scaling, useful empty states, and system/light/dark themes. The selected theme preference must persist across restarts.
- Preserve task/note association and active session state while changing navigation filters.

### Acceptance Criteria
- Each MVP destination shows its matching tasks; Inbox excludes `Done` and project-assigned tasks and offers task creation when empty.
- Task lists retain the priority/date order already supplied by the task repository.
- Quick-play selects the task and starts its session or focuses its already-active session without bypassing existing cross-task safeguards.
- Wide and compact layouts remain usable, essential controls are keyboard reachable, and focus/labels remain visible and understandable at larger text scales.
- Theme defaults to the system setting; users can select fixed light or dark modes, and the choice survives restart.
- Navigation changes do not lose note edits or alter the active timer’s task association.

# Technical Design

### Current Implementation
- `lib/app/main_shell.dart` already defines Today, Inbox, High Priority, and Projects, using a navigation rail at wider widths and a bottom navigation bar in compact layouts. When repositories are injected, it passes section changes to the same `TaskWorkspace` instance.
- `lib/features/tasks/task_workspace.dart` owns task selection, note-save handling, filters, compact Tasks/Details switching, task details, and session controls. It already saves pending note edits on section changes and retains active session state.
- `TaskRepository.getTasks()` in `lib/features/tasks/task_repository.dart` orders tasks by priority, due date, and creation time. `_matchesTaskFilters` currently allows every task through Inbox, so Inbox needs the specified `Done` and project exclusions.
- `lib/app/do_right_now_app.dart` builds both light and dark themes but hardcodes `ThemeMode.system`. `lib/features/persistence/local_database.dart` currently uses schema version 2 and supports versioned migrations plus backup/export/restore table ordering. `SessionSettingsRepository` demonstrates the existing settings-store pattern.

### Key Decisions
- **Workspace structure:** Keep `TaskWorkspace` as the shared state coordinator, as selected. Extract focused presentation panes while keeping selection, pending-note handling, and session coordination centralized; panes receive state and callbacks rather than accessing storage.
- **Inbox completion:** Treat the status name `Done` as completed, as selected. Renaming that status changes the Inbox predicate; no task-status schema change is included.
- **Sorting:** Keep the existing repository ordering as the single source of priority/date order; avoid duplicating sort logic in presentation.
- **Theme persistence:** Add a `system | light | dark` application preference through the existing SQLite migration and settings-store pattern. Include the new setting in backup/export/restore handling; do not add a preference package.
- **MVP boundary:** Do not add Statistics navigation or global OS shortcuts in this phase.

### Proposed Changes
Complete the section filters and workspace presentation, add task-row quick-play using the current session transition rules, and connect an app-level theme selector to a persisted preference. Keep domain operations behind `TaskStore` and `SessionCoordinator`; all theme database access goes through a preference-store boundary rather than widgets or `MaterialApp` issuing SQL.

### Components
- `MainShell` remains responsible for navigation and the theme-selection affordance, passing the selected section and theme preference through explicit callbacks.
- `TaskWorkspace` remains the coordinator for selected task, filters, note-save-before-navigation, and timer/session state.
- `TaskListPane` renders ordered/filter-matched tasks and quick-play actions; `TaskDetailsPane` presents selected-task metadata and notes; `SessionPanel` presents timer state and actions. These panes use callbacks and existing feature-facing operations.
- `DoRightNowApp` loads the theme preference, applies the corresponding Flutter `ThemeMode`, and persists user changes through the settings contract.
- The SQLite preference adapter and `LocalDatabase` migration own persistence, error propagation, and inclusion of the new setting in backup/export/restore flows.

### Data Models / Contracts
- Add an app-level `AppThemePreference` enum with `system`, `light`, and `dark` values.
- Add a `ThemePreferenceStore` contract exposing asynchronous load/save operations for `AppThemePreference`; provide a SQLite implementation using the existing `LocalDatabase` APIs.
- Continue to use the current `TaskStore` and `SessionCoordinator` contracts for task and timer behavior.

### Architecture Diagram
```mermaid
graph LR
  App[DoRightNowApp] --> Shell[MainShell]
  Shell --> Workspace[TaskWorkspace coordinator]
  Workspace --> List[TaskListPane]
  Workspace --> Details[TaskDetailsPane]
  Workspace --> Timer[SessionPanel]
  Workspace --> Tasks[TaskStore]
  Workspace --> Sessions[SessionCoordinator]
  Shell -->|theme choice| App
  App --> ThemeStore[ThemePreferenceStore]
  ThemeStore --> DB[SQLite LocalDatabase]
  App --> Mode[MaterialApp ThemeMode]
```

### File Structure
- Modify `lib/app/do_right_now_app.dart`, `lib/app/main_shell.dart`, `lib/features/tasks/task_workspace.dart`, and `lib/features/persistence/local_database.dart`.
- Add `lib/app/theme_preference.dart` for the preference type/contract and `lib/features/persistence/sqlite_theme_preference_store.dart` for the SQLite adapter.
- Extract presentation into `lib/features/tasks/task_list_pane.dart`, `lib/features/tasks/task_details_pane.dart`, and `lib/features/sessions/session_panel.dart` while leaving coordinating state in `TaskWorkspace`.
- Extend `test/app/do_right_now_app_test.dart`, `test/widget_test.dart`, `test/features/tasks/task_workspace_test.dart`, and `test/features/persistence/local_database_test.dart`; add focused preference-store tests under `test/features/persistence/`.

### Risks
- The selected name-based completion rule means renaming `Done` changes Inbox behavior; tests and UI copy should reflect that rule.
- Quick-play must focus an already-running session for the same task and must retain the existing safeguards when another task has an active session.
- The theme setting must participate in migration and backup/export/restore without changing or losing existing task/session data.

# Testing

### Validation Approach
Validate behavior through the existing Flutter widget, repository, and SQLite persistence test patterns. Keep tests focused on observable navigation, session transitions, persisted preference behavior, and preservation of existing data.

### Key Scenarios
- Verify Today, Inbox, High Priority, and Projects filters, including Inbox exclusion of `Done` and project-assigned tasks and its create-task empty state.
- Verify filtering retains the repository’s priority/date order and changing sections preserves note association and active session context.
- Verify quick-play starts the selected task’s timer, focuses an active session for the same task, and respects safeguards when a different task has an active session.
- Verify system theme follows the platform default, fixed light/dark selections render correctly, and the preference survives reopening the app.
- Verify migration from the current schema preserves task/session data and the theme preference remains included in backup/export/restore flows.
- Exercise wide and compact layouts, keyboard traversal/focus visibility, accessible control labels, and larger text scaling.

### Test Changes
Extend the existing workspace, shell, app-startup, and local-database suites; add focused tests for the SQLite theme-preference adapter. No platform-specific desktop integration tests are added in Phase 4.

# Delivery Steps

### ✓ Step 1: Complete section filters and extract workspace panes
The shared responsive workspace presents the three areas and applies the approved filters without losing task, note, or session context.

- Keep `TaskWorkspace` as the single coordinator while extracting task-list, task-details, and session presentation into focused panes.
- Implement the Inbox predicate for non-`Done`, unprojected tasks while preserving the existing archive toggle and section-change note-save behavior.
- Retain `TaskRepository.getTasks()` as the source of priority/date ordering; ensure filtered panes do not reorder the result.
- Add an Inbox empty state with a direct task-creation action and update workspace tests for filter and continuity behavior.

### ✓ Step 2: Add task-row quick-play through the session coordinator
Each eligible task can start or focus its timer directly from the task list without bypassing session safeguards.

- Add a per-task quick-play control to the task-list pane and route it through the existing `TaskWorkspace` start/session behavior.
- Select the associated task and focus its current running session instead of creating a duplicate session when it is already active.
- Preserve the existing pause/finish and confirmation rules when a different task has an active session.
- Extend workspace tests for new-session, same-task activation, and cross-task safeguard cases.

### ✓ Step 3: Persist theme preference through SQLite
The app follows the system theme by default and remembers a user-selected light or dark theme across restarts.

- Add `AppThemePreference` and a `ThemePreferenceStore` contract, plus a SQLite adapter following the existing settings repository pattern.
- Add the next versioned migration in `LocalDatabase` and include the preference record in backup/export/restore table handling.
- Load and apply the preference in `DoRightNowApp`; expose system/light/dark selection from `MainShell` without placing database calls in widgets.
- Test default behavior, light/dark selection, restart persistence, migration preservation, and preference backup/restore.

### ✓ Step 4: Finish keyboard access and responsive validation
Essential Phase 4 actions remain discoverable and usable by mouse and keyboard across supported workspace sizes and themes.

- Ensure navigation and pane controls have accessible names, visible focus, and logical keyboard traversal; do not add global OS shortcuts in this phase.
- Verify the existing compact navigation and Tasks/Details switcher remain usable at narrow widths and with increased text scaling.
- Add widget coverage for focus, keyboard interaction, empty states, and both theme modes, and resolve any regressions in note/session continuity.