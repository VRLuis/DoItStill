# Interface and Navigation

- **Status:** MVP.
- **Goal:** Present tasks, filters, timer, and notes in a unified workspace.
- **Dependencies:** task and notes management; timer and focus sessions.

## Scope

- Provide a sidebar, a central task list, and a right-hand timer and notes panel.
- Include quick filters for Today, Inbox, High Priority, Projects, and Statistics.
- Sort the list by priority or date and provide quick access to start a task's timer.
- Adapt the theme to light or dark based on the operating system.

## Acceptance Criteria

- Users can navigate between filters and select a task without losing its note association.
- The main view presents the three described areas, with a usable alternative for narrow windows.
- The quick-play action starts or activates the corresponding task's timer.
- The application provides a light or dark theme and can adapt to the system theme.
- Essential navigation is usable with a keyboard as well as a mouse.

## Confirmed Decisions

- At narrow window sizes, collapse the three-area workspace into responsive, switchable panels. Respect operating-system text scaling, show keyboard focus, support keyboard navigation for essential actions, and preserve readable contrast in both themes.
- Show Statistics navigation only when the Version 2.0 feature is implemented; it is not part of the MVP.
- Inbox contains non-completed tasks without a project, ordered by priority and then due date; its empty state offers task creation.
- Follow the operating-system theme by default and let the user override it with a fixed light or dark theme.