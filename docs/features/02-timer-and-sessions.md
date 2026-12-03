# Timer and Focus Sessions

- **Status:** MVP.
- **Goal:** Measure time spent on a task and support different focus styles.
- **Dependencies:** task and notes management; local persistence and data; notifications and breaks.

## Scope

- Offer a configurable Pomodoro timer, a free stopwatch, and a countdown with a custom duration.
- Link a session to the active task.
- Automatically record completed time in the task's history.
- Allow pausing and resuming the timer.
- Correctly restore an active session after closing or restarting the application.

## Acceptance Criteria

- The selected mode can be started, and elapsed or remaining time is visible.
- Pomodoro settings allow adjusting work, short-break, and long-break intervals.
- The free stopwatch has no configured time limit; the countdown accepts a duration specified by the user.
- A session is linked to the active task, and when it ends, its duration appears in that task's history.
- Pausing, resuming, or restarting the application does not duplicate time or make the timer depend on the interface updating continuously.

## Confirmed Decisions

- A running session remains linked to its original task. Before starting a session for another task, the user must confirm and pause or finish the current session.
- Session actions are Pause, Finish and record, or Discard; discarding elapsed time requires explicit confirmation.
- Pomodoro defaults are 25 minutes of work, 5-minute short breaks, and a 15-minute long break after every four completed work intervals. Durations and cycle length are configurable.
- Persist elapsed time to the second and retain that precision in session history; the active timer displays seconds.
- If a session ends while the app is fully closed, persisted timestamps determine completion on the next launch, when the app shows an in-app notice.