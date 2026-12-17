# Desktop Integration Feasibility

**Reviewed:** 2026-12-16  
**Target:** Windows 11 and latest stable Fedora KDE, X11 and Wayland.

This is a feasibility record, not a platform support claim. Flutter adapters are implemented and the Linux debug runner builds, but live behavior still needs to be verified on each target session before marking the Phase 1 prototype checklist complete.

## Selected mechanisms

| Capability | Package/version | Documented behavior and constraints |
| --- | --- | --- |
| Notifications | `flutter_local_notifications` 22.3.3 | Documents Windows toast and Linux Desktop Notifications support. Windows actions are supported; notification history/cancellation behavior has package-identity limitations. Linux actions depend on the notification server, callbacks run only while the app is running, and scheduled/pending notifications are not supported. |
| Global shortcut | `hotkey_manager` 0.4.1 | Documents Windows and Linux system shortcuts. Linux uses X11/XWayland or the XDG Global Shortcuts portal on native Wayland. The Wayland portal/provider must allow registration; unsandboxed use requires a matching `.desktop` application ID. Registration errors must remain recoverable in the app. |
| System tray | `tray_manager` 0.9.2 | Documents Windows and Linux tray support. Linux exports a StatusNotifierItem over D-Bus; a panel must host it. KDE Plasma normally provides this host. Linux tray-click/menu behavior is panel-controlled, so test the required menu actions rather than assuming Windows-style click callbacks. |
| Mini-player window | `desktop_multi_window` 0.3.1 and `window_manager` 0.7.2 | Multi-window messaging creates the child window; `window_manager` provides sizing, moving, visibility, opacity, and always-on-top APIs. The Linux platform listing does not establish parity between X11 and Wayland; always-on-top remains best-effort and must have a normal-window fallback. |

`flutter_local_notifications`, `hotkey_manager`, `tray_manager`, `desktop_multi_window`, and `window_manager` are now wired behind optional adapters. Automated tests and a Linux debug build pass, and a bounded launch smoke reached the current Linux display; live notification delivery, shortcut registration, tray actions, and native window properties have not yet been exercised. Keep each capability independent so initialization failures do not block core task/session behavior.

## Phase 6 code verification (2026-12-17)

With Flutter 3.50.3 and Dart 3.14.3, `flutter test` passes all 103 tests,
`dart format --set-exit-if-changed lib test` reports no changes,
`flutter analyze --no-fatal-infos` reports no errors (44 informational
diagnostics), and `flutter build linux --debug` succeeds. This verifies app-side
coordinator behavior and fallbacks, not native integration delivery or session
compatibility; the platform matrix below remains open.

## Target-session evidence matrix

| Capability | Windows 11 | Fedora KDE X11 | Fedora KDE Wayland (host inspected) |
| --- | --- | --- | --- |
| Notifications | Not available for testing. Windows toast identity, action callbacks, close/reopen behavior, and packaging requirements remain to be prototyped. | Not tested. Linux notification-server capabilities and actions must be checked in this session. | Fedora Linux 44 Workstation, KDE, Wayland; `org.freedesktop.Notifications` answered `GetCapabilities` with `actions`. This verifies the service and advertised capability only, not plugin delivery, action callback routing, permissions, or lifecycle. |
| Mini-player / always-on-top | Not available for testing. | Not tested. | Not tested through the app. Wayland compositor handling of always-on-top, opacity, geometry, and remembered position remains unverified; fall back to a normal movable/resizable window if a requested property is unavailable. |
| System tray | Not available for testing. | Not tested. | KDE's `org.kde.StatusNotifierWatcher` is active, reports a registered host, and lists registered items. This verifies a panel host is present, not that the app's tray adapter or menu works. |
| Global shortcut | Not available for testing. | Not tested. | `org.freedesktop.portal.GlobalShortcuts` is introspectable at version 2 and exposes session/binding methods; `org.kde.kglobalaccel` is also active. Registration, user approval, application identity, key conflicts, and activation delivery have not been tested. |

The host reports Fedora Linux 44 Workstation, `XDG_CURRENT_DESKTOP=KDE`, `XDG_SESSION_TYPE=wayland`, Flutter 3.50.3, and Dart 3.14.3. `flutter doctor -v` confirms the Linux desktop toolchain. Windows 11 and Fedora KDE X11 are unavailable in this environment. Host service inspection is not equivalent to a prototype or compatibility verification.

## Implementation constraints and fallbacks

- Explain notification behavior before enabling it. Desktop permission APIs differ; treat permission denial, service absence, and plugin errors as capability failures, preserve an in-app completion notice, and never block timer use.
- Keep the Linux two-minute snooze timer in the running app rather than depending on scheduled desktop notifications. If the app is closed or suspended, do not promise OS delivery; reconcile the persisted session on return. Do not put task names in notifications, and route Skip without auto-starting the next Pomodoro phase.
- On Windows, validate the configured application identity and notification action lifecycle in both the intended development build and the eventual distribution path. Do not make MSIX packaging a Phase 5 prerequisite; package identity-sensitive history/cancellation behavior remains a known verification item for the packaging phase.
- On Wayland, a shortcut may be refused or require portal approval and a matching app identity. Surface registration failure and keep in-app quick capture. X11 shortcut behavior must be tested separately.
- Tray absence or initialization failure must leave the app's controls usable. Minimize to tray only after successful tray initialization; otherwise close and rely on session reconciliation at next launch.
- An unsupported always-on-top request must be reported as a normal-window fallback. Do not claim that a plugin's Linux support implies Wayland support for this window property.

## Phase 1 prototype status

All Windows 11, Fedora KDE X11, and Fedora KDE Wayland integration prototype checklist items in `IMPLEMENTATION_PLAN.md` remain unchecked. This record explicitly documents the pending work; package documentation and the Fedora Wayland service probes are preliminary feasibility evidence, not completed prototypes. No platform compatibility claim is made.

## References

- [`flutter_local_notifications` on pub.dev](https://pub.dev/packages/flutter_local_notifications)
- [`hotkey_manager` on pub.dev](https://pub.dev/packages/hotkey_manager)
- [`tray_manager` on pub.dev](https://pub.dev/packages/tray_manager)
- [`window_manager` on pub.dev](https://pub.dev/packages/window_manager)
- [XDG Desktop Portal Global Shortcuts](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html)
- [Notification and break behavior](features/03-notifications-and-breaks.md)
- [Mini-player behavior](features/04-mini-player.md)
- [System tray behavior](features/05-system-tray.md)
- [Global shortcut behavior](features/06-global-shortcuts.md)