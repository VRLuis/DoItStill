# Feature Specifications

This directory breaks down the product vision into independent work specifications. Before implementing a specification, also review the [product vision and publishing plan for Windows/Linux](../../PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md) and the existing code.

## MVP

- [Task and Notes Management](01-tasks-and-notes.md)
- [Timer and Focus Sessions](02-timer-and-sessions.md)
- [Notifications and Breaks](03-notifications-and-breaks.md)
- [System Tray](05-system-tray.md)
- [Global Shortcuts](06-global-shortcuts.md)
- [Interface and Navigation](07-interface-and-navigation.md)
- [Local Persistence and Data](08-persistence-and-local-data.md)

## Deferred

- [Floating Mini Player](04-mini-player.md) is not part of the current MVP.

## Version 2.0

- [Productivity Statistics](09-productivity-statistics.md)
- [Extreme Focus Mode](10-extreme-focus-mode.md)

## Publishing

11. [Packaging and Publishing](11-packaging-and-publishing.md)

## How to Work with These Specifications

- Status indicates whether the specification belongs to the MVP, Version 2.0, or release preparation; it does not mean the feature has already been implemented.
- Acceptance criteria describe observable outcomes. Verify them on Windows and Linux when a feature interacts with the operating system.
- Items under **Pending Decisions** are not finalized requirements. Do not choose an option on behalf of the product without confirmation; record the decision before depending on it.
- Review dependencies on other specifications and coordinate shared changes, especially around data, the timer, the interface, and desktop integrations.
- Keep technical alternatives as alternatives: Flutter and SQLite are recommendations from the vision, not definitive decisions.