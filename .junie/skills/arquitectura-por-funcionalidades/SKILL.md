---
name: arquitectura-por-funcionalidades
description: Organizes design and changes as cohesive features with clear boundaries, controlled dependencies, and infrastructure and platform adapters.
---

# Feature-Oriented Architecture

Use this skill when planning a new feature, changing boundaries between components, or modifying shared code. Organize the system around product capabilities, not just broad technical categories.

## Source of Truth

- Start with the relevant specification in `docs/features/` and review its dependencies and acceptance criteria.
- Treat **Pending Decisions** sections as unresolved questions: do not silently choose storage, domain models, platform compatibility, or product behavior.
- The vision recommends Flutter/Dart and SQLite, but does not establish them as decisions. Design boundaries so the architecture can adapt to the confirmed choice.
- Before implementation, inspect the repository and preserve its existing conventions and boundaries. Do not impose a hypothetical structure if the code uses another coherent organization.

## How to Define a Feature

1. Identify the behavior and data covered by the specification, its consumers, and its dependencies.
2. Keep together the pieces that change for the same reasons. When the project size warrants it, a feature can group its rules/models, use cases, presentation, and data access; use only the layers needed.
3. Expose a small, deliberate surface for other features to consume. Do not make one feature depend on another's internal details.
4. Keep dependencies pointed toward stable rules: presentation and infrastructure adapters depend on interfaces/use cases, not the other way around.
5. Place storage and operating-system integrations behind explicit boundaries. Product rules should not be coupled to a database, widget, plugin, or native API.
6. Review dependencies between specifications and coordinate shared changes before duplicating models or creating cycles.

## Recommended Boundaries for This Product

- **Tasks and Notes:** owns task/note rules and operations; screens and filters consume its interface instead of modifying its storage directly.
- **Timer and Sessions:** centralizes session transitions and time calculations; consumes the active task through an explicit contract and persists the timestamps needed to restore state after a restart.
- **Local Persistence:** encapsulates reading, writing, data location, and schema evolution. Do not assume SQLite or Markdown until the decision is confirmed.
- **Notifications, System Tray, Shortcuts, and Mini Player:** desktop integration adapters. Keep task and session rules independent of them, and define safe behavior when a capability is unavailable.
- **Interface and Navigation:** coordinates presentation and flow between features; avoid turning it into the place where domain rules or direct data access are implemented.
- **Statistics and Focus Mode:** consume existing data and operations through contracts; avoid coupling to tables or private components of other features.

These boundaries are guidance for assigning responsibilities, not a requirement to create a package, plugin, or layer for every specification if the actual project size does not warrant it.

## Rules for Cross-Cutting Changes

- Keep internal types private; share only the necessary contracts and avoid a `common` module that accumulates logic without a clear owner.
- If two features need the same concept, confirm that they share the same semantics before moving it into a common model.
- Avoid circular dependencies. For collaboration between features, use a small interface, an explicit use case, or a higher-level coordinator.
- Encapsulate Windows/Linux differences in platform-selected adapters. Verify actual support for Windows and Linux, and consider X11/Wayland when the feature requires it.
- Keep infrastructure failures visible to the boundary that can respond appropriately; do not let notification or system tray failures prevent the use of tasks and sessions.
- For persistence changes, preserve existing data or clearly report migration/recovery failures; do not store user data alongside the executable.

## Architectural Verification

- Test each feature's rules without depending on the interface or platform where practical.
- Test contracts between features at affected integration points.
- Verify system adapters on each target platform before claiming compatibility.
- Check that the change does not introduce cycles, direct access to other features' details, or a new abstraction without a demonstrated need.
- Update the specification or record a decision when a change resolves a pending question; do not alter the scope of other specifications for convenience.