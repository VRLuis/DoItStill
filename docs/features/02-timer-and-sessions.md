# Timer and Focus Sessions

- **Status:** MVP.
- **Goal:** Measure time spent on a task and support different focus styles.
- **Dependencies:** task and notes management; local persistence and data; notifications and breaks.

## Scope

- Offer a configurable Pomodoro timer, a free stopwatch, and a countdown with a custom duration.
- Provide a standalone Pomodoro destination where a task can be selected optionally; no task is selected by default.
- Automatically complete timed countdown and Pomodoro sessions at their target while the application is running; paused sessions do not elapse, and the stopwatch remains untimed.
- Link task-based sessions to the selected task while allowing standalone Pomodoro sessions without a task link.
- Automatically record completed time in the task's history.
- Allow pausing and resuming the timer.
- Correctly restore an active session after closing or restarting the application.
- After a Pomodoro phase ends, recommend the next phase but wait for the user to start it.

## Acceptance Criteria

- The selected mode can be started, and elapsed or remaining time is visible.
- Pomodoro settings allow adjusting work, short-break, and long-break intervals.
- Pomodoro defaults are 25 minutes of work, 5-minute short breaks, and a 15-minute long break after every four completed work intervals; settings persist across application restarts.
- The free stopwatch has no configured time limit; the countdown accepts a duration specified by the user.
- A Pomodoro can start with no task selected or with a selected task; linked sessions appear in that task's history.
- Pausing, resuming, or restarting the application does not duplicate time or make the timer depend on the interface updating continuously.
- A timed session completes once at its exact target boundary, including when a running session is reconciled after restart; the application shows one in-app notice for a session that expired while it was closed.
- Completing a Pomodoro phase displays its recommended next phase without starting that phase automatically.

## Confirmed Decisions

- A running session remains linked to its original task. Before starting a session for another task, the user must confirm and pause or finish the current session.
- Standalone Pomodoro starts with no task selected; choosing a task attaches that session to the selected task.
- Session actions are Pause, Finish and record, or Discard; discarding elapsed time requires explicit confirmation.
- Pomodoro defaults are 25 minutes of work, 5-minute short breaks, and a 15-minute long break after every four completed work intervals. Durations and cycle length are configurable.
- Persist elapsed time to the second and retain that precision in session history; the active timer displays seconds.
- If a session ends while the app is fully closed, persisted timestamps determine completion on the next launch, when the app shows an in-app notice.
- A completed Pomodoro phase recommends the next phase but requires an explicit user start; no OS notification integration is part of this timer behavior.