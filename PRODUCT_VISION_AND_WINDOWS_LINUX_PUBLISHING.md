
## 1. Value Proposition and Concept

- **Working title:** DoItStill.

- **The problem:** Most users keep notes in one app (Notion, Obsidian), tasks in another (Todoist), and a timer in a third. Switching contexts breaks focus.

- **The solution:** A unified, lightweight workspace where each task is both a notes document and a timed session, running natively on the desktop with global keyboard shortcuts.

## 2. Core Features (MVP)

### A. Task and Notes Management ("Task-Notes")

- **Task workspace:** Tasks and project boards use the central section area. Opening a task brings up its associated notes, metadata, and session controls in a dialog.

- **Markdown support:** Quick editing with clean formatting (checklists, bold text, and code blocks).

- **Essential metadata:**

	- **Priorities:** A clear visual system (e.g., High/Urgent, Medium, Low, or an Eisenhower matrix).
	
	- **Dates:** Due dates, reminders, and a "Today" vs. "Upcoming" view.
	
	- **Tags/Projects:** Group tasks by context (e.g., `#work`, `#study`, `#personal`).

### B. Timer and Focus System

- **Timing modes:**

    - _**Classic Pomodoro:**_ 25 min work / 5 min short break / 15 min long break (fully customizable).

    - **_Free stopwatch:_** Measure how long a task actually takes, with no preset time limit.

    - **_Custom countdown:_** E.g., "I'm going to spend exactly 45 minutes on this report."

- **Direct association:** The timer is linked to the active task. When it ends, the time spent is automatically recorded in that task's history.

- **Break management:** Native desktop notifications (on Windows and Linux desktop environments such as GNOME/KDE) with options to "Snooze 2 min" or "Skip break."


### C. Desktop Integration (The differentiator)

- **Mini-player mode (Always on Top):** A small, semi-transparent floating window that shows only the current task and time remaining. This differentiator is deferred from the current MVP; its specification is retained for future consideration.

- **System tray:** An icon in the top/bottom panel showing the running timer and quick controls (Pause/Resume) without opening the app.

- **Global keyboard shortcuts:** For example, `Ctrl + Shift + N` to capture a quick task from anywhere in the operating system.


## 3. Advanced Features (Version 2.0)

- **Productivity statistics:** Local charts showing focused hours by day/week, time distribution by tag, and estimated vs. actual time.

- **"Read-only / Extreme focus" mode:** Hides the entire interface except the current task's notes editor and a discreet time indicator.

- **Local-first storage:** Save notes and tasks in local files (SQLite or plain `.md` files) so users own their data and can easily sync it with Syncthing, Dropbox, or Git.

## 4. Recommended Technology Stack (Windows and Linux)

Since you want native support on Windows and Linux, choosing the framework is key to avoiding excessive memory usage:

| **Technology**                  | **Advantages**                                                                                                                    | **Disadvantages**                                                                   | **Ideal if...**                                                                |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| **Flutter Desktop (Dart)**      | Smooth custom rendering, with a single codebase and an identical look on both systems.                                             | Integration with some native Linux libraries may require extra adjustments.        | You want smooth animations and a highly customized interface.                  |

**Recommended database:** Local **SQLite** for managing tasks, time, and priorities instantly and without an internet connection.

## 5. Interface Design (UI/UX)

- **Aesthetics:** Minimalist, with native support for **Dark Mode and Light Mode** (automatically adapting to the operating system theme).

- **Focused workspace layout:**

    1. _Narrow sidebar:_ Quick navigation (Today, Inbox, High Priority, Projects, and Statistics when available).

    2. _Central section area:_ Task lists and project boards are centered and use the available workspace width, with quick timer actions on tasks.

    3. _Task details dialog:_ Opening a task shows its Markdown notebook, metadata, and related timer controls without a persistent details panel.

## 6. Windows and Linux Considerations

Flutter allows much of the interface and logic to be shared, but features integrated with the operating system do not necessarily behave the same on both platforms. Global shortcuts, the tray icon, and notifications must be validated separately; check that the selected plugins support Windows and Linux, including the versions you plan to offer. Mini-player validation is deferred until that feature is brought back into scope.

Linux requires special attention because behavior can vary between desktop environments such as GNOME and KDE, and between X11 and Wayland sessions. In some environments, global shortcuts or the system tray may be limited. Define what the app will do when an integration is unavailable, and ensure that tasks, notes, and the timer continue to work.

Before committing to an implementation, create a small prototype and test it on both systems: global shortcuts, tray, and notifications. Also test packaged builds, not just development runs. Explicitly define which Linux distributions, versions, and sessions are considered compatible. Prototype always-on-top behavior only if the deferred mini-player returns to scope.

## 7. Packaging and Publishing

- **Windows:** Build and test the release version on Windows. You can distribute it as an MSIX package or through an installer created with tools such as Inno Setup or NSIS. Code signing helps users trust the installer and may reduce warnings; consider the cost and certificate renewal.
- **Linux:** Build and test on Linux. Initially choose one or a few formats based on your audience: AppImage for a portable download, `.deb` for Debian/Ubuntu users, or Flatpak for broader distribution through app stores. Each format has different dependency and permission requirements.
- **Releases:** Publish numbered versions with release notes and separate downloads for Windows and Linux, for example, on GitHub Releases. Document supported operating systems and installation steps. Publishing a new version does not by itself provide in-app updates; those require a separate decision and implementation.

## 8. Technical Preparation Before Release

- Store the SQLite database in the operating system's application data directory, not alongside the executable. Plan schema migrations, backups, export, and recovery.
- Save the start and end times of each session and restore the active session after restarting the app. Do not rely on an interface timer running continuously.
- Start with installers or packages, clear versions, and manual updates. Consider automatic updates only after choosing the distribution method and defining how they will be verified and signed.

## 9. Feature Specifications

The implementation specifications are organized in [`docs/features/README.md`](docs/features/README.md). Each defines the scope, acceptance criteria, and pending decisions so a person or agent can work on a feature without assuming requirements that have not yet been defined.