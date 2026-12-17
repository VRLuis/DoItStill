# System Tray

- **Status:** MVP.
- **Goal:** Provide access to timer status and quick controls without opening the main window.
- **Dependencies:** timer and focus sessions; system tray integration.

## Scope

- Show an application icon in the system tray or a supported indicator area.
- Provide access to the running timer and pause/resume actions.
- Allow reopening the main window from the icon.

## Acceptance Criteria

- If the platform supports the integration, the icon allows opening the application and pausing or resuming the timer.
- Actions from the tray and main window reflect the same state.
- If the tray is unavailable, the application does not fail and keeps equivalent controls in its window.
- The integration is tested on Windows and target Linux environments; any limitations found are documented.

## Verification Status

- Coordinator tests exercise tray action synchronization and unavailable-adapter
  fallbacks using test ports. Native icon and menu behavior remain unverified on
  Windows 11 and Fedora KDE X11/Wayland.

## Confirmed Decisions

- Show remaining time when available, together with a clear running, paused, or idle status.
- The tray menu provides **Open**, **Pause/Resume**, and **Quit**. Closing the main window minimizes to the tray when available; if no tray is available, closing exits the app and the timer is reconciled on the next launch.
- Tray support is best-effort on Windows 11 and the latest stable Fedora KDE release, targeting both X11 and Wayland. If unavailable, equivalent controls remain in the app while it is open; verify each session before claiming support.