# Interface and Navigation

- **Status:** MVP.
- **Goal:** Present tasks, filters, timer, and notes in a unified workspace.
- **Dependencies:** task and notes management; timer and focus sessions.

## Scope

- Present the active section's task list or project workspace in a centered main area, without a persistent task-details aside.
- Open task notes, metadata, and related session controls in a popup dialog when a task is opened.
- Include Today, Inbox, High Priority, Projects, and standalone Pomodoro destinations in the sidebar; show Statistics only when its Version 2.0 feature is implemented.
- Provide task quick capture from a plus button in the sidebar (and in the app bar when the rail is collapsed); project workspaces provide List and Kanban views.
- In a project Kanban view, show project-specific sections with an accessible task-creation action at each section's footer.
- Sort the list by priority or date and provide quick access to start a task's timer.
- Adapt the theme to light or dark based on the operating system.

## Acceptance Criteria

- Users can navigate between filters and select a task without losing its note association.
- The active section content is centered in the available workspace; task details are not shown in a permanent side panel.
- Opening a task displays its notes and metadata in a dialog, and closing it preserves note edits.
- The centered content and task-details dialog remain usable at narrow window sizes and with operating-system text scaling.
- The quick-play action starts or activates the corresponding task's timer.
- Task lists are grouped by project, with completed tasks shown after active tasks.
- Projects can be created independently, opened, and switched between List and Kanban views; each board section can create tasks assigned to that section.
- Task lists do not duplicate task-creation buttons; the sidebar plus opens quick capture, while project board sections expose their contextual add action.
- The application provides a light or dark theme and can adapt to the system theme.
- Essential navigation is usable with a keyboard as well as a mouse.

## Confirmed Decisions

- Keep section content centered at all window sizes. Use a scrollable task-details dialog instead of switching between task and details panes at narrow sizes; respect operating-system text scaling, show keyboard focus, support keyboard navigation for essential actions, and preserve readable contrast in both themes.
- Show Statistics navigation only when the Version 2.0 feature is implemented; it is not part of the MVP.
- Inbox contains tasks without a project, including completed tasks, ordered with active work first and completed work last; its empty state directs users to the shared plus action rather than adding a separate create button.
- Follow the operating-system theme by default and let the user override it with a fixed light or dark theme.