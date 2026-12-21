# Interface and Navigation

- **Status:** MVP.
- **Goal:** Present tasks, timer, and notes in a unified workspace.
- **Dependencies:** task and notes management; timer and focus sessions.

## Scope

- Present the active section's task list or project workspace in a centered main area, without a persistent task-details aside.
- Open task notes, metadata, and related session controls in a popup dialog when a task is opened.
- Include Today, Inbox, High Priority, Projects, and standalone Pomodoro destinations in the sidebar; show Statistics only when its Version 2.0 feature is implemented.
- Provide task quick capture from a plus button in the sidebar (and in the app bar when the rail is collapsed); project workspaces provide List and Kanban views.
- In a project Kanban view, show project-specific sections with a header plus button to create tasks and actions to rename or delete sections.
- Sort the list by priority or date and provide quick access to start a task's timer.
- Show a three-dot task actions menu on task cards for quick permanent deletion.
- Show an inline Add task action below the tasks in task-list sections.
- Show a pointer cursor when hovering enabled buttons and other clickable controls, including task checkboxes, task cards, and navigation sections.
- Adapt the theme to light or dark based on the operating system.

## Acceptance Criteria

- Users can navigate between task sections and select a task without losing its note association.
- The active section content is centered in the available workspace; task details are not shown in a permanent side panel.
- Opening a task displays its notes and metadata in a dialog, and closing it preserves note edits.
- The centered content and task-details dialog remain usable at narrow window sizes and with operating-system text scaling.
- The quick-play action starts or activates the corresponding task's timer and confirms when it starts; activating an already-running task gives clear feedback.
- Task cards in both list and Kanban views expose a confirmed permanent-delete action.
- Enabled buttons and other clickable controls show a pointer cursor on hover.
- Task-list sections show an Add task action after their tasks; Today-created tasks default to due today.
- Task lists are grouped by project, with completed tasks shown after active tasks.
- Projects can be created independently, opened, and switched between List and Kanban views; the selected view is remembered per project, and each board section can create tasks assigned to that section.
- Projects can be deleted without deleting their tasks; populated sections can be deleted after their tasks are moved elsewhere.
- The sidebar plus opens quick capture, task lists have one contextual Add task action, and project board sections expose their own add action.
- The application provides a light or dark theme and can adapt to the system theme.
- Essential navigation is usable with a keyboard as well as a mouse.

## Confirmed Decisions

- Keep section content centered at all window sizes. Use a scrollable task-details dialog instead of switching between task and details panes at narrow sizes; respect operating-system text scaling, show keyboard focus, support keyboard navigation for essential actions, and preserve readable contrast in both themes.
- Show Statistics navigation only when the Version 2.0 feature is implemented; it is not part of the MVP.
- Inbox contains tasks without a project, including completed tasks, ordered with active work first and completed work last; its empty state offers inline task creation alongside the shared plus action.
- Follow the operating-system theme by default and let the user override it with a fixed light or dark theme.