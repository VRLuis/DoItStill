---
name: codigo-limpio
description: Applies clean-code practices when implementing, reviewing, or refactoring features, prioritizing clarity, cohesion, small changes, and verifiable behavior.
---

# Clean Code

Use this skill when writing or modifying application code. The goal is to make every change easy to understand, test, and maintain without adding abstractions the problem does not yet need.

## Workflow

1. Read the relevant feature specification in `docs/features/` and its dependencies. Also consult `PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md` when a platform or product decision is involved.
2. Inspect nearby code and follow its conventions before proposing a new structure.
3. Implement the smallest change that meets the scope and acceptance criteria. Do not include work unrelated to the request.
4. Check relevant normal cases, boundaries, and errors; run the tests and checks available for the modified area.
5. Summarize the changed behavior and what was verified. Explicitly state any pending decisions or limitations.

## Design Rules

- Use names that express intent and product vocabulary. Avoid opaque abbreviations, generic names like `data` or `manager` when they do not explain their responsibility, and booleans with unclear semantics.
- Keep functions, classes, and modules focused on a coherent responsibility. Extract an abstraction only when it removes real duplication or represents a stable concept; do not abstract a single occurrence preemptively.
- Prefer straightforward control flow, explicit state, and appropriate types/models over magic strings or ambiguous structures. Reduce shared mutability and unnecessary side effects.
- Keep domain rules separate from interface, storage, and operating-system details. Make boundaries where side effects occur visible.
- Handle errors explicitly and preserve recoverable data. Do not hide failures with misleading defaults, empty catches, or writes that may overwrite data without warning.
- For timers and sessions, use persisted timestamps as the source for reconstructing state; do not depend on the interface updating continuously or duplicate time after pausing or restarting.
- Comment on the reason for a non-obvious decision, a platform limitation, or an invariant; do not repeat in comments what the code already expresses.
- Avoid broad refactors, new dependencies, and added configuration unless they are necessary for the requested change.
- Do not turn a recommendation from the vision into a settled decision. Respect existing conventions and document or ask when a pending decision is a blocker.

## Testing and Review

- Prioritize tests of observable behavior and acceptance criteria; add negative cases for persistence errors, time boundaries, or system-dependent features where appropriate.
- Do not reduce or disable tests to make a change pass. If a check fails, investigate whether the change caused it and fix the problem.
- For Windows/Linux integrations, account for differences between operating systems and desktop environments. Do not claim support that has not been verified.
- Before finishing, check that the change is understandable without verbal context, left no dead code or accidental changes, and that the tests run are proportional to the risk.

## Quick Checklist

- Does the code implement only confirmed scope?
- Do names and boundaries make it clear who is responsible for each behavior?
- Are important errors and states represented and handled explicitly?
- Were pending decisions left open?
- Were relevant paths verified and any limitations communicated?