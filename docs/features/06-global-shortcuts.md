# Global Keyboard Shortcuts

- **Status:** MVP.
- **Goal:** Allow quick actions from other applications without having to switch windows.
- **Dependencies:** task and notes management; operating system global shortcut integration.

## Scope

- Register a global shortcut to open quick task capture.
- Use `Ctrl + Shift + N` as an initial example, not a definitive shortcut.
- Safely handle conflicts and platforms where global registration is unavailable.

## Acceptance Criteria

- Triggering the registered shortcut from another application opens the quick-capture flow.
- The captured task is saved and can be found in the application.
- A conflict or failure to register the shortcut is communicated to the user and does not prevent using capture from the interface.
- The shortcut and its availability are tested on Windows and target Linux sessions, including differences between X11 and Wayland.

## Verification Status

- Automated tests cover shortcut preference changes, registration failures, and
  quick-task capture using test adapters. OS-level registration, activation from
  another application, and conflict behavior remain unverified on Windows 11
  and Fedora KDE X11/Wayland.

## Confirmed Decisions

- Default to `Ctrl+Shift+N`; users may change or disable the shortcut.
- Quick capture requires a task title and accepts an optional note. Priority, project, and tags are assigned later in the app.
- Explain registration conflicts and let users choose a different shortcut or disable it; in-app task capture remains available.
- Global registration is best-effort on Windows 11 and Fedora KDE X11/Wayland. Do not assume Wayland support; verify the session's provider and permissions before claiming availability.