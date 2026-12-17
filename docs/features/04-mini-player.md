# Floating Mini Player

- **Status:** MVP.
- **Goal:** Show task context and the timer in a compact window that remains visible while working in other applications.
- **Dependencies:** timer and focus sessions; operating system window integration.

## Scope

- Open and close a small, floating, semi-transparent, always-on-top window.
- Show the current task and remaining time.
- Reflect changes to the timer and active task.

## Acceptance Criteria

- The user can open the mini player from the application and close it to return to the main window.
- The window displays the current task and remaining time, and updates when the timer state changes.
- If the platform does not allow a window property, the application continues working and offers an understandable alternative.
- Behavior is validated on Windows and the Linux sessions selected for support.

## Verification Status

- Automated tests cover configuration parsing, player controls and states, and
  preference persistence. Native child-window lifecycle, geometry, opacity, and
  always-on-top behavior remain unverified on Windows 11 and Fedora KDE
  X11/Wayland.

## Confirmed Decisions

- The mini-player is movable and resizable and remembers its last position and size where the platform permits.
- Show the active task, remaining time, and Pause/Resume control.
- Default to 90% opacity, allow the user to adjust transparency, and adapt colors to the selected light/dark theme.
- Attempt always-on-top as a best-effort property. If a window manager or compositor does not support it, explain the limitation and keep the player usable as a normal window.
- Target Windows 11 and the latest stable Fedora KDE release selected for the beta, on X11 and Wayland; platform behavior remains subject to Phase 1 verification.