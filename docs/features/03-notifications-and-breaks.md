# Notifications and Breaks

- **Status:** MVP.
- **Goal:** Notify the user when a work interval ends and make it easier to manage breaks.
- **Dependencies:** timer and focus sessions; operating system notification integration.

## Scope

- Show a desktop notification when a work interval ends.
- Offer actions to snooze the break for 2 minutes or skip it.
- Work on Windows and supported Linux desktop environments.
- Keep the timer usable if notifications are unavailable.

## Acceptance Criteria

- When a work interval ends, a notification appears with break-related context.
- Snoozing schedules another notification for 2 minutes later; skipping the break allows the timer flow to continue.
- The application handles denied permissions, unavailable notifications, and service failures gracefully without blocking the session.
- Behavior is tested on Windows and across the chosen matrix of supported Linux distributions, desktop environments, and sessions.

## Verification Status

- Automated coordinator and preference-store tests cover notification settings,
  failure/fallback handling, and snooze/skip routing. Live delivery, OS
  permission behavior, action callbacks, and minimized/closed lifecycle remain
  unverified on Windows 11 and Fedora KDE X11/Wayland.

## Confirmed Decisions

- Explain notifications before requesting access when the user enables them. Denial or service unavailability must not block timer use and must leave an in-app fallback.
- Work-completion notifications use generic wording without task names, are silent by default, and offer **Snooze 2 min** and **Skip** actions.
- Deliver notifications while the app is open or minimized. Do not promise delivery while fully closed or suspended; reconcile timer state and show any completion notice on return.
- `flutter_local_notifications` is the user-approved provisional integration candidate because its package documentation lists Windows toast and Linux desktop-notification support ([package documentation](https://pub.dev/packages/flutter_local_notifications)). Validate actions, lifecycle behavior, and required packaging on Windows 11 and Fedora KDE before relying on or claiming support.