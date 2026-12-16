---
sessionId: session-261215-084640-4k31
---

# Requirements

### Goal
Complete Phase 3 in `IMPLEMENTATION_PLAN.md` while preserving the existing stopwatch, custom countdown, session history, and task association.

### Remaining Phase 3 scope
- Add configurable Pomodoro work, short-break, and long-break durations with the confirmed defaults of 25, 5, and 15 minutes; the long break follows every fourth completed work interval.
- Automatically complete timed sessions at their target while the app is running. A stopwatch remains untimed.
- Reconcile an expired running session from persisted timestamps on the next launch, record its completion once at the target boundary, and show an in-app completion notice.
- After a Pomodoro phase ends, show the recommended next phase but wait for the user to start it; do not auto-start another interval.
- Preserve the existing confirmation before starting a session for a different task and the existing explicit discard behavior.
- Verify exact-second timing, transitions, persistence, restart recovery, and prevention of duplicate elapsed time.

### Out of scope
- OS notifications, snooze/skip actions, system tray, and mini player; these are specified in Phase 5.
- Rebuilding stopwatch/countdown/session history, which already exist.

# Technical Design

### Current implementation
- `SessionRecord`, `SessionStore`, and `SessionRepository` in `lib/features/sessions/session_repository.dart` persist session mode, target, status, elapsed seconds, and timestamps; repository methods implement start, pause, resume, finish, and discard.
- `TaskWorkspace` in `lib/features/tasks/task_workspace.dart` owns the display ticker and calls the repository directly. Its mode selector currently offers stopwatch and custom countdown; it does not offer Pomodoro or auto-complete at zero.
- `DoRightNowApp` creates the repositories and passes them through `MainShell` to `TaskWorkspace`. `LocalDatabase` is currently schema version 1 and has no timer-preferences table.
- `test/features/sessions/session_repository_test.dart` and `test/features/tasks/task_workspace_test.dart` cover existing persistence and manual controls, but not Pomodoro cycles, expiration, or closed-app reconciliation.

### Key decisions
- Add a `SessionCoordinator` in the sessions feature to own timer transitions, countdown checks, Pomodoro cycle rules, and startup reconciliation. Keep `SessionRepository` as the session persistence boundary and keep `TaskWorkspace` focused on presentation and user actions.
- Persist Pomodoro duration settings with a backward-compatible `LocalDatabase` migration. Derive cycle progress from completed Pomodoro work-session history rather than maintaining a second count that could drift from recorded sessions.
- Complete timed sessions at the target timestamp, even if discovered after restart. Reconciliation returns the completion result for an in-app notice; completed sessions are not treated as active again.
- Completion recommends the next Pomodoro phase, but the coordinator waits for an explicit user start. No OS notification integration is added in this phase.

### Proposed components and flow
```mermaid
graph LR
  A[DoRightNowApp] --> B[MainShell]
  B --> C[TaskWorkspace]
  C --> D[SessionCoordinator]
  D --> E[SessionRepository]
  D --> F[SessionSettingsRepository]
  E --> G[LocalDatabase]
  F --> G
  G --> H[SQLite]
```
- Add `lib/features/sessions/session_coordinator.dart` to coordinate elapsed-time checks, mode transitions, startup recovery, and next-phase recommendations through session/settings store contracts.
- Add `lib/features/sessions/session_settings_repository.dart` for loading and saving configurable Pomodoro durations; update `lib/features/persistence/local_database.dart` with an additive migration for those settings.
- Extend `SessionStore`/`SessionRepository` only where needed for exact-boundary completion and querying completed work intervals. Keep completion transactional and idempotent.
- Wire the coordinator and settings repository in `lib/app/do_right_now_app.dart`, pass them through `lib/app/main_shell.dart`, and update `lib/features/tasks/task_workspace.dart` with Pomodoro selection/settings and coordinator-backed controls.
- Update `docs/features/02-timer-and-sessions.md` and the Phase 3 checklist in `IMPLEMENTATION_PLAN.md` only after their criteria are verified.

### Risks
- A restart at or after a target boundary must not add time beyond the target or record completion twice; use persisted timestamps and a single transactional state transition.
- Paused timed sessions must not expire while paused. Stopwatch sessions must never be auto-completed due to a target.
- Keep settings migration additive so existing task/session data remains intact.

# Testing

### Validation approach
- Add coordinator tests with an injected clock for elapsed-time boundaries, automatic completion, pause/resume, cycle recommendations, and restart reconciliation.
- Add repository/settings tests for Pomodoro preference persistence, migration preservation, exact completion timestamps, and one-time completion behavior.
- Extend workspace/app widget tests for mode selection, editable settings, user-controlled next-phase start, safe in-app recovery notice, task switching confirmation, and existing stopwatch/countdown behavior.
- Run formatting, `flutter analyze`, and the focused session, persistence, task-workspace, and app test suites before marking Phase 3 complete.

### Key scenarios
- Verify a timed session remains active just before its target, completes at the target, and stores exactly the target duration.
- Verify a paused session does not elapse during the pause and resumes from the accumulated duration.
- Verify the fourth completed Pomodoro work interval recommends a long break; other completed work intervals recommend a short break, and completing a break recommends work without starting it automatically.
- Verify an expired running session is reconciled after app restart, yields one in-app notice, and does not create duplicate history or elapsed time on subsequent loads.
- Verify stopwatch sessions remain untimed and custom countdowns remain configurable.

# Delivery Steps

### ✓ Step 1: Persist timer settings and expose session-cycle data
Pomodoro preferences survive app restarts, and the session persistence boundary can supply the history needed to determine cycle progress.
- Add an additive migration in `lib/features/persistence/local_database.dart` for persisted work, short-break, and long-break durations, initialized with the confirmed 25/5/15-minute defaults and a four-work-interval cycle.
- Add `lib/features/sessions/session_settings_repository.dart` for reading and updating those preferences.
- Extend `SessionStore` and `SessionRepository` in `lib/features/sessions/session_repository.dart` with the minimal cycle-history and exact-boundary completion operations needed by the coordinator.
- Add settings/repository tests and migration coverage proving existing task and session data is preserved.

### ✓ Step 2: Implement the session coordinator and recovery rules
Timer transitions, Pomodoro cycle recommendations, expiry handling, and restart reconciliation are owned by the sessions feature.
- Add `lib/features/sessions/session_coordinator.dart`, depending on the session/settings contracts rather than UI widgets or direct database access.
- Automatically complete timed countdown and Pomodoro phases at their target; leave stopwatch sessions untimed and paused sessions unaffected.
- Reconcile expired active sessions on launch from persisted timestamps, recording their exact target-boundary end and returning a completion result for an in-app notice.
- Recommend the next Pomodoro phase based on completed work intervals, including a long break every fourth completion, but do not start it automatically.
- Add clock-controlled tests for before/at/after-target boundaries, pause/resume, repeat reconciliation, and cycle transitions.

### ✓ Step 3: Connect the workspace and app lifecycle to the coordinator
Users can configure and run the complete timer flow through the existing task workspace, including visible recovery when a session expired while the app was closed.
- Create and wire the session coordinator and settings repository from `lib/app/do_right_now_app.dart` through `lib/app/main_shell.dart` into `lib/features/tasks/task_workspace.dart`.
- Add Pomodoro mode and duration controls while retaining the existing stopwatch, custom countdown input, task association, confirmation before switching tasks, and confirmed discard behavior.
- Delegate session actions and timer expiry to the coordinator; keep the workspace ticker limited to rendering refreshes.
- Show a single in-app completion notice after startup reconciliation and display the recommended next Pomodoro phase without auto-starting it.
- Extend `test/features/tasks/task_workspace_test.dart` and `test/app/do_right_now_app_test.dart` for settings, mode behavior, task switching, completion notice, and restart recovery; update the timer spec and Phase 3 checklist with verified results.