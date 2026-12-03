# Productivity Statistics

- **Status:** Version 2.0; out of the initial MVP.
- **Goal:** Help users review how they distribute their focus time.
- **Dependencies:** tasks and notes; recorded focus sessions; tags or projects.

## Planned Scope

- Show focus hours by day and week.
- Show time distribution by tag.
- Compare duration estimates with actual time.
- Keep data and calculations local.

## Acceptance Criteria

- Totals are calculated from recorded sessions and can be viewed by day and week.
- Tag distribution and estimated/actual comparisons use visible, consistent rules.
- Periods without sessions and tasks without tags are represented without errors or misleading data.
- Statistics do not modify the source tasks or sessions.

## Confirmed Decisions

- Calculate day and week periods in the user's local timezone, with Monday-start weeks; split sessions that cross local midnight across the affected days.
- Estimates are user-entered expected task durations. Use simple bar charts for daily/weekly focus, tag distribution, and estimate-versus-actual comparisons; allow CSV export of the viewed statistics.
- Retain focus sessions for permanently deleted tasks under a **Deleted tasks** category, group missing tags under **Untagged**, and exclude break sessions from focus totals.