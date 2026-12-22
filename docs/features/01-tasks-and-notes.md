# Task and Notes Management

- **Status:** MVP.
- **Goal:** Give each task its own notes space, so organizing and documenting work does not require switching applications.
- **Dependencies:** Markdown vault storage; local persistence for vault location; interface and navigation.

## Scope

- Create, select, edit, and delete tasks.
- Associate a note with each task and edit it with basic Markdown formatting: checklists, bold text, and code blocks.
- Allow assigning a priority, due date, reminder, and tags or project.
- Allow creating projects independently of tasks, managing tasks in project-specific board sections, renaming or deleting sections, and deleting projects.
- Interpret task-title shortcuts for due dates (`Today`, `Tomorrow`, or a future
  day and month), priority (`p1`–`p3`), and project (`#project_name`).
- Organize tasks through dedicated Today, Inbox, High Priority, and project views.
- Allow completing or reopening a task from its list row without opening its details.
- Provide a task-card actions menu for quick permanent deletion, with confirmation.
- Provide an inline task-creation action after the task list in each task section.
- Store tasks and their note bodies as ordinary Markdown files in the selected vault's managed `Tasks/` folder.
- Store projects, board sections, and editable task statuses as Markdown files in the managed `Projects/` folder; ignore unrelated vault notes.

## Acceptance Criteria

- A task can be created, modified, selected, and deleted from the interface.
- A task can be permanently deleted from its task-card actions menu after confirmation.
- Creating a task from Today defaults its due date to today; workspace sections continue to show their matching tasks without additional task-list filters.
- Selecting a task displays its note and metadata; when switching tasks, each note remains associated with the correct task.
- Text-field changes to task details are saved when focus leaves the input, and title shortcuts also apply when editing an existing task.
- The specified basic Markdown content can be entered and reopened without being lost.
- Completing a task from the list animates its completed style, checks its checkbox, plays a completion sound, and moves it below active tasks.
- Tasks in the list are grouped by project, with tasks that have no project kept together.
- Projects can be created without tasks and opened in List or Kanban view; the selected view is saved independently for each project, and each project board has independent sections and creates new tasks directly in the chosen section.
- Project sections can be renamed and deleted; deleting a populated section requires moving its tasks to another section first.
- Deleting a project moves its tasks to Inbox while preserving their notes and focus-session history.
- Tasks and each project's selected view are preserved after closing and reopening the application.
- Task metadata and note bodies survive app edits and external file edits followed by a vault refresh or reopen.
- Renaming or moving a task file does not change its stable task ID or its SQLite session-history links.
- Refreshing after external edits preserves the selected task by stable ID and reports changed-on-disk conflicts instead of silently overwriting content.
- Creating a task with a recognized title shortcut applies it to metadata and
  removes the shortcut from the saved title; ordinary title words remain.
- Editing a task title with a recognized shortcut applies it to metadata and
  removes the shortcut from the saved title; ordinary title words remain.

## Confirmed Decisions

- Use one `<title-slug>.md` file per task in `Tasks/`, adding a numeric suffix when titles produce the same filename. Each file begins with a standard checkbox line and visible inline fields such as `id::`, `status::`, `priority::`, `due::`, `reminder::`, `project::`, `section::`, `tags::`, and `archived::`; the remaining Markdown is the task note body.
- A checked checkbox represents completion; an unchecked task may use `status:: in-progress`. DoRightNow parses the fields itself and requires no Obsidian plugin.
- Store project names, stable IDs, view modes, and board sections in individual Markdown files under `Projects/`; keep global editable task statuses in `Projects/Statuses.md`.
- Refresh or reopen the vault to pick up external edits; live filesystem watching and old SQLite task migration are out of scope.
- Start with editable **To do**, **In progress**, and **Done** states. Status names and ordering are edited in `Projects/Statuses.md`; task files refer to statuses by stable ID.
- Archiving is reversible and retains the task, note, and sessions. Permanent deletion requires an explicit action, removes the task and note, and retains linked focus sessions under **Deleted tasks** for statistics.
- Priorities are **High (3)**, **Medium (2)**, **Low (1)**, and **None (0)**, ordered from High to None and shown in red, yellow, green, and grey respectively.
- Task lists group tasks by project; completed tasks remain available after active tasks and can be reopened from the same checkbox.
- Due dates are date-only values in the user's local calendar. One-time reminders use the user's local wall-clock time.
- A task may have multiple tags and at most one project.
- Each project starts with **To do**, **In progress**, and **Done** board sections. Project sections are independent from task statuses; moving a task between board sections does not change its status.
- New tasks created in a project section are assigned to that section immediately. Existing SQLite tasks are not imported when setting up a Markdown vault.
- **Upcoming** contains tasks due after the current local calendar date; overdue tasks are not included.
- The MVP provides Markdown source editing with live inline rendering for headings, checklists, bold text, and fenced code blocks; syntax markers remain available in the source at reduced opacity.