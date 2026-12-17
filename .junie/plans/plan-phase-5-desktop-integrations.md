---
sessionId: session-261216-121344-yjg4
---

# Requirements

### Overview & Goals
Plan Phase 5 from `IMPLEMENTATION_PLAN.md`: deliver Windows 11 and Fedora KDE desktop integrations while keeping tasks, notes, and timer behavior usable when an OS capability is missing.

### Scope
- **In scope:** desktop notifications and break actions; floating mini-player; system tray; configurable global shortcut and quick task capture; a shared app-level integration coordinator; capability-specific adapters and fallbacks.
- **Out of scope:** Phase 6 acceptance and packaging/release work; any claim of Windows or Linux-session support before that environment is verified.
- Preserve the Phase 2–4 task/session, persistence, and interface feature boundaries.

### Functional Requirements
- Notifications: explain access before requesting permission; use generic, silent work-completion notices; support **Snooze 2 min** and **Skip**; retain an in-app fallback and reconcile completion on return after the app was closed or suspended. Skip must not auto-start the next Pomodoro phase.
- Mini-player: open/close from the main app; display active task and remaining time; provide Pause/Resume; support movable/resizable geometry, remembered size/position where available, theme-aware colors and adjustable opacity (90% default); treat always-on-top as best-effort with a clear fallback.
- System tray: show timer status and remaining time; provide **Open**, **Pause/Resume**, and **Quit**; minimize on main-window close only when tray support is available, otherwise exit and reconcile on next launch; retain in-window controls if unavailable.
- Global shortcut: default to `Ctrl+Shift+N`, allow changing or disabling it, report conflicts/failures and offer an in-app capture path; capture requires a title and accepts an optional note, with priority/project/tags assigned later.
- Target Windows 11 and latest stable Fedora KDE on X11 and Wayland. Verify actual capabilities and document session-specific limitations before claiming support.

### Acceptance Criteria
- Every integration routes through the same authoritative task/session behavior as the main UI and can fail independently without blocking core workflows.
- All four specifications (`docs/features/03-notifications-and-breaks.md` through `06-global-shortcuts.md`) retain their approved fallbacks and privacy/behavior rules.
- Phase 1 integration prototypes are currently unchecked in `IMPLEMENTATION_PLAN.md`; their platform findings must be resolved before committing to concrete adapters or claiming compatibility.

# Technical Design

### Current Implementation
- `docs/architecture.md` defines the intended boundary: app shell composes features; `SessionCoordinator` owns session transitions; `TaskStore` exposes task commands; desktop integrations are adapters behind contracts and must report unavailability/failure.
- `DoRightNowApp` constructs persistence and feature services and injects them into `MainShell`; `TaskWorkspace` currently reconciles sessions and runs its display ticker while mounted.
- `SessionCoordinator` exposes imperative async session operations but no observable state/event feed. `TaskWorkspace` already uses `SessionRecord` and `SessionCompletion`; `TaskStore.createTask` currently lacks an optional-note creation operation.
- `pubspec.yaml` contains no desktop integration packages. The notification specification names `flutter_local_notifications` only as a provisional candidate pending validation.

### Key Decisions
- **Shared app-level coordinator (selected):** introduce a `DesktopIntegrationCoordinator` to own integration lifecycle, distribute authoritative timer/task state, and route OS actions to feature operations. Keep notification, mini-player, tray, and shortcut implementations as separate capability adapters so one unavailable service cannot disable another.
- Preserve `SessionCoordinator` as the sole authority for session transitions; adapters never access SQLite or duplicate timer rules. Move/extend timer state observation so the coordinator and visible workspace receive the same changes without competing completion polling.
- Validate the Phase 1 Windows 11/Fedora KDE X11/Wayland prototypes first. Select plugin mechanisms only for demonstrated capabilities; treat notification and other integrations as optional, with user-visible fallbacks.
- Keep quick capture task creation in the tasks feature. Extend its task-facing operation to save a required title plus optional note safely; do not expose priority/project/tag assignment in capture.

### Proposed Changes
- Construct, initialize, and dispose the shared coordinator from the app lifecycle; pass callbacks/state to `MainShell` rather than calling plugins from widgets.
- Add adapter contracts and per-capability implementations. Route notification actions, tray controls, mini-player controls, and global-shortcut capture through the coordinator to `SessionCoordinator`, task-facing operations, or app-shell navigation.
- Publish one authoritative session state/completion feed to all surfaces. Preserve the existing startup reconciliation and in-app completion notice when a timed session ends while closed.
- Implement the notification, mini-player, tray, and shortcut slices independently after the contracts are in place; report capability failures and retain equivalent in-app behavior.

### Data Models / Contracts
- `DesktopIntegrationCoordinator`: lifecycle (`initialize`/`dispose`), a stream or equivalent observable snapshot of active session and integration capabilities, and typed action routing to session/task operations.
- Capability ports: separate notification, mini-player/window, tray, and global-shortcut contracts with availability/failure results and disposal; platform/package types stay behind these interfaces.
- Task quick-capture operation: `createQuickTask({required String title, String? note})` (exact placement may follow the existing task feature conventions); task creation defaults remain owned by the task feature.

### Architecture Diagram
```mermaid
graph LR
  A[DoRightNowApp] --> C[DesktopIntegrationCoordinator]
  S[SessionCoordinator] --> C
  T[TaskStore] --> C
  C --> N[NotificationPort]
  C --> M[MiniPlayerPort]
  C --> R[TrayPort]
  C --> G[ShortcutPort]
  N --> C
  M --> C
  R --> C
  G --> C
  C --> U[MainShell]
```

### File Structure
- Update `lib/app/do_right_now_app.dart` and `lib/app/main_shell.dart` for coordinator construction, lifecycle, and window/action routing.
- Update `lib/features/sessions/session_coordinator.dart` (and its tests) for shared state/completion observation without duplicating session rules.
- Add `lib/features/desktop_integrations/` for the coordinator, capability contracts, and isolated OS adapters; add the mini-player surface there or alongside the app shell according to the validated window mechanism.
- Update `lib/features/tasks/task_repository.dart` or the task-facing operation boundary for quick capture with optional note; add a focused capture UI under `lib/features/tasks/`.
- Add corresponding tests under `test/features/desktop_integrations/` and extend affected session, task, and app-shell tests. Add platform dependencies to `pubspec.yaml` only after the feasibility stage.

### Risks
- `IMPLEMENTATION_PLAN.md` still marks Windows launch and all four integration prototypes on Windows 11/Fedora KDE X11/Wayland as incomplete. Current repository notes say the present host cannot verify Windows or Fedora KDE X11; do not silently treat existing service availability as plugin support.
- Notification actions and app/window lifecycle differ by platform/session. Preserve timestamp-based completion reconciliation and make unavailable actions recoverable in the main app.
- Pomodoro behavior says the next phase is recommended but waits for explicit user start; notification **Skip** must not bypass that rule.

# Testing

### Validation Approach
- Follow current test conventions: unit/widget tests with injectable in-memory stores and fakes, as used in `test/features/tasks/task_workspace_test.dart` and app-level tests in `test/app/do_right_now_app_test.dart`.
- Verify coordinator logic and feature behavior without requiring OS plugins; adapters should be replaceable with deterministic fakes.

### Key Scenarios
- Coordinator initializes/disposes all adapters, broadcasts session changes consistently, and routes Pause/Resume/Finish and quick-capture actions to the correct feature operations.
- A failing or unavailable adapter reports its capability state and leaves the other integrations and main task/timer UI usable.
- Notification tests verify generic/silent content, permission denial, Snooze 2 min rescheduling, Skip behavior without auto-starting a Pomodoro phase, and one in-app recovery notice after an expired session is reconciled.
- Mini-player tests verify active-task/time updates, Pause/Resume routing, opacity/theme settings, and fallback when window properties are unavailable.
- Tray tests verify status/menu actions, synchronized timer state, and main-window close behavior with and without tray availability.
- Shortcut tests verify default/change/disable behavior, registration conflict/failure feedback, required title/optional note capture, and task visibility through the task feature.
- Run formatting, analysis, focused tests, and host-platform builds available to the agent; report unavailable target-platform verification instead of asserting parity.

# Delivery Steps

### ✓ Step 1: Validate platform integration capabilities
The supported adapter mechanisms and fallback matrix are recorded for Windows 11 and Fedora KDE X11/Wayland.
- Complete or explicitly record the pending Phase 1 prototypes for notifications, global shortcuts, system tray, and always-on-top/window behavior.
- Validate the provisional `flutter_local_notifications` candidate for permission, action, lifecycle, and packaging needs before adopting it.
- Record what is and is not supported on each target session; do not block later feature behavior on unavailable capabilities.

### ✓ Step 2: Build the shared integration coordinator
A lifecycle-managed app-level coordinator publishes canonical session state and routes integration actions through feature contracts.
- Add the coordinator and separate typed ports for notifications, mini-player, tray, and global shortcuts under `lib/features/desktop_integrations/`.
- Extend `SessionCoordinator` with one authoritative observable state/completion path so the workspace and integrations do not race through separate completion polling.
- Wire construction/disposal through `DoRightNowApp` and callbacks/state through `MainShell`.
- Add fake-adapter tests for lifecycle, action routing, state synchronization, and isolated adapter failures.

### ✓ Step 3: Implement notifications and break actions
Work-session completion produces the approved notification flow and a usable in-app fallback.
- Integrate the validated notification adapter with session completion and the coordinator.
- Implement permission explanation, generic silent content, Snooze 2 min, Skip, and recovery notice behavior.
- Keep Skip from auto-starting a break; preserve the timer specification’s explicit-start requirement for the recommended next Pomodoro phase.
- Test denied permissions, missing services, action behavior, and single completion/reconciliation.

### * Step 4: Implement the floating mini-player
The user can open a compact synchronized timer window with graceful platform-property fallbacks.
- Add a main-app entry point and the mini-player surface using coordinator state and session commands.
- Implement active task/time display, Pause/Resume, movement/resizing, remembered geometry where supported, theme-aware colors, and adjustable opacity with a 90% default.
- Request always-on-top as a best-effort capability and present an understandable normal-window fallback.
- Add widget/coordinator tests for updates, controls, theme/opacity, geometry persistence, and unavailable window properties.

###   Step 5: Implement system tray controls
The tray exposes synchronized timer status/actions and the app remains usable when the tray is unavailable.
- Add tray initialization, status display, and Open/Pause-or-Resume/Quit actions through the validated tray adapter.
- Coordinate main-window close behavior: minimize only when tray support is active; otherwise exit and rely on existing launch reconciliation.
- Keep equivalent controls in the app when the tray cannot initialize.
- Add tests for action routing, state synchronization, initialization failure, and close/exit fallback.

###   Step 6: Implement global shortcut capture
A configurable global shortcut opens quick capture and persists a title with an optional note through the tasks feature.
- Register the default `Ctrl+Shift+N` through the validated platform adapter; support change/disable and report conflicts with a choose-another-or-disable path.
- Add a quick-capture interface requiring a title and optionally accepting a note; keep priority/project/tags out of this flow.
- Add a task-facing operation for saving the captured task and optional note without direct database access from the integration layer.
- Test registration success/failure, conflict handling, validation, saved task/note visibility, and in-app capture fallback.