# Extreme Focus Mode

- **Status:** Version 2.0; out of the initial MVP.
- **Goal:** Reduce distractions by showing only the current task's notes editor and a discreet time indicator.
- **Dependencies:** task and notes management; timer; interface and navigation.

## Planned Scope

- Enter and exit the mode from the active task.
- Hide the general interface while preserving access to the note and time indicator.
- Keep edits synchronized with the task's note.

## Acceptance Criteria

- When activated, the user sees the current note and a discreet time indicator without the general interface.
- On exit, the application returns to the previous task and timer state.
- Changes made to the note are preserved.
- The mode does not interrupt or restart an active session.

## Confirmed Decisions

- Enter from the active task's action menu and exit using a visible control or `Escape`; no global shortcut is required.
- Show the current task's note, a discreet timer, and an exit control. Keep pause/resume and other timer actions in the main view.
- If the active task changes or is deleted, exit Extreme Focus safely, return to the main app, and preserve edits and timer state.