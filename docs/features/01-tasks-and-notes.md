# Task and Notes Management

- **Status:** MVP.
- **Goal:** Give each task its own notes space, so organizing and documenting work does not require switching applications.
- **Dependencies:** local persistence and data; interface and navigation.

## Scope

- Create, select, edit, and delete tasks.
- Associate a note with each task and edit it with basic Markdown formatting: checklists, bold text, and code blocks.
- Allow assigning a priority, due date, reminder, and tags or project.
- Interpret task-title shortcuts for due dates (`Today`, `Tomorrow`, or a future
  day and month), priority (`p1`–`p3`), and project (`#project_name`).
- Allow organizing tasks by priority and date, and distinguishing tasks due today from upcoming tasks.

## Acceptance Criteria

- A task can be created, modified, selected, and deleted from the interface.
- Selecting a task displays its note and metadata; when switching tasks, each note remains associated with the correct task.
- The specified basic Markdown content can be entered and reopened without being lost.
- Tasks can be viewed by priority, date, tags/project, and temporal status (today/upcoming), depending on the filters available in the interface.
- Changes are preserved after closing and reopening the application.
- Creating a task with a recognized title shortcut applies it to metadata and
  removes the shortcut from the saved title; ordinary title words remain.

## Confirmed Decisions

- Start with editable **To do**, **In progress**, and **Done** states. Users may create, rename, reorder, and delete states; deleting a state requires reassigning its tasks first.
- Archiving is reversible and retains the task, note, and sessions. Permanent deletion requires an explicit action, removes the task and note, and retains linked focus sessions under **Deleted tasks** for statistics.
- Priorities are **High**, **Medium**, and **Low**, ordered from High to Low.
- Due dates are date-only values in the user's local calendar. One-time reminders use the user's local wall-clock time.
- A task may have multiple tags and at most one project.
- **Upcoming** contains tasks due after the current local calendar date; overdue tasks are not included.
- The MVP provides Markdown source editing with live inline rendering for headings, checklists, bold text, and fenced code blocks; syntax markers remain available in the source at reduced opacity.