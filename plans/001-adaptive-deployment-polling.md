# Plan 001: Poll rapidly only while deployments are active

> **Executor instructions**: Follow this plan step by step and run every verification command. Update `plans/README.md` when complete.
>
> **Drift check (run first)**: `git diff --stat e1e86c6..HEAD -- Service.qml Model.js manifest.json README.md`
> If these files changed, compare the live code to Current state and stop on a material mismatch.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: direction
- **Planned at**: commit `e1e86c6`, 2026-08-16

## Why this matters

The fixed 60-second poll can show a deployment as building for nearly a minute after it finishes. Polling rapidly all day would waste requests. An adaptive timer gives near-live status while work is active and returns to the normal interval when idle.

## Current state

- `Model.js:12-15` already classifies `BUILDING`, `QUEUED`, and `INITIALIZING` as active.
- `Service.qml:219-225` uses one fixed timer:

```qml
Timer {
  interval: root.refreshIntervalSec * 1000
  repeat: true
  running: true
  triggeredOnStart: true
  onTriggered: root.refresh()
}
```

- Settings are declared in `manifest.json`; defaults are restated defensively in `Service.qml`.

## Commands you will need

| Purpose | Command | Expected |
|---|---|---|
| Validate | `omarchy plugin validate .` | exit 0 |
| Reload JS | `omarchy restart shell` | exit 0 |
| Runtime | `omarchy-shell io.github.wesleycole.vercel diagnose` | JSON with no `lastError` |

## Scope

**In scope**: `Service.qml`, `Model.js`, `manifest.json`, `README.md`

**Out of scope**: notification behavior, API endpoints, panel layout, credentials.

## Steps

1. Add a pure `activeCount(deployments)` helper to `Model.js`, reusing `isBuilding` so status definitions remain centralized.
2. Add a read-only `activeDeployments` property in `Service.qml` and an `activeRefreshIntervalSec` setting defaulting to 8 seconds, clamped to 5–60 seconds.
3. Change the resource timer interval to `activeRefreshIntervalSec` while `activeDeployments > 0`, otherwise `refreshIntervalSec`. Ensure changing the bound interval restarts/reschedules the timer naturally and never overlaps requests (`refresh()` already guards on `refreshing`).
4. Add `activeRefreshIntervalSec` to the manifest defaults/schema and README settings example.
5. Include `activeDeployments` in IPC diagnostics.

## Test plan

- With no running deployment, diagnose and confirm `activeDeployments` is `0`; polling uses the normal interval.
- Start or identify a deployment in `QUEUED`, `INITIALIZING`, or `BUILDING`; diagnose must report at least `1` and refresh within the active interval.
- Confirm `READY`, `ERROR`, and `CANCELED` are not counted active.

## Done criteria

- [ ] `omarchy plugin validate .` exits 0.
- [ ] Runtime diagnostics include numeric `activeDeployments` and empty `lastError`.
- [ ] Active deployments poll at the fast interval; idle state returns to the normal interval.
- [ ] No files outside scope (plus `plans/README.md`) are modified.

## STOP conditions

Stop if Vercel returns a running state not represented in `Model.isBuilding`; report the observed state before expanding semantics. Stop if timer interval rebinding causes concurrent requests or a tight loop.

## Maintenance notes

Keep all active-state names in `Model.isBuilding`. Review Vercel state additions when API behavior changes.
