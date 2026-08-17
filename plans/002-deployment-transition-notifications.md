# Plan 002: Notify only when an observed deployment finishes

> **Executor instructions**: Follow this plan step by step and run every verification command. Update `plans/README.md` when complete.
>
> **Drift check (run first)**: `git diff --stat e1e86c6..HEAD -- Service.qml Model.js manifest.json README.md`
> Plan 001 is expected to change these files; verify its active-state helper exists before proceeding.

## Status

- **Priority**: P1
- **Effort**: S–M
- **Risk**: MED
- **Depends on**: `plans/001-adaptive-deployment-polling.md`
- **Category**: direction
- **Planned at**: commit `e1e86c6`, 2026-08-16

## Why this matters

A live monitor should tell the user when a build completes without requiring the panel to remain open. Notifications must be transition-based: alerting for every historical deployment on shell startup would be noisy and incorrect.

## Current state

- `Service.qml:161-165` replaces the full deployments array after each successful poll.
- `Model.js` provides `deploymentState`, `isFailed`, and (after Plan 001) active-state classification.
- Omarchy notifications are invoked elsewhere with `Quickshell.execDetached(["omarchy-notification-send", title, body])`; match that pattern.

## Commands you will need

| Purpose | Command | Expected |
|---|---|---|
| Validate | `omarchy plugin validate .` | exit 0 |
| Reload | `omarchy restart shell` | exit 0 |
| Runtime | `omarchy-shell io.github.wesleycole.vercel diagnose` | valid JSON, empty `lastError` |

## Scope

**In scope**: `Service.qml`, `Model.js`, `manifest.json`, `README.md`

**Out of scope**: persistent notification history, webhook/event streaming, sound customization.

## Steps

1. Add a pure deployment ID→state snapshot helper in `Model.js` using `uid || id`.
2. In `Service.qml`, retain the previous snapshot and a boolean indicating whether the first successful deployment response has completed.
3. Before replacing `root.deployments`, compare old and new states. Notify only when a deployment previously observed in an active state becomes `READY`, `ERROR`, `FAILED`, or `CANCELED`.
4. Never notify on first load, for deployments absent from the prior snapshot, or repeatedly for an unchanged terminal state.
5. Send concise notifications containing project/deployment name and terminal state. Use urgent wording for failures but do not include tokens, URLs, commit messages, or API error bodies.
6. Add a `notifications` boolean setting defaulting to true and document it. Include only enabled/disabled state—not deployment contents—in diagnostics.

## Test plan

- First response containing historical terminal deployments: zero notifications.
- `BUILDING → READY`: exactly one success notification.
- `QUEUED → ERROR`: exactly one failure notification.
- `READY → READY`: zero notifications.
- Newly appearing `READY`: zero notifications.
- Notifications disabled: zero notifications for all transitions.

## Done criteria

- [ ] `omarchy plugin validate .` exits 0.
- [ ] All five transition cases above are manually or fixture-tested.
- [ ] Startup never emits historical notifications.
- [ ] Diagnostics expose `notificationsEnabled` without sensitive data.
- [ ] No files outside scope (plus `plans/README.md`) are modified.

## STOP conditions

Stop if deployment IDs are unstable between polls or if a single deployment can legitimately move from one terminal state back into active state; report the observed response shape before improvising.

## Maintenance notes

State snapshots are session-local by design. A shell restart resets the baseline and must remain silent on its first response.
