# Plan 003: Drill from a project into its deployments

> **Executor instructions**: Follow this plan step by step and run every verification command. Update `plans/README.md` when complete.
>
> **Drift check (run first)**: `git diff --stat e1e86c6..HEAD -- Panel.qml Model.js Api.js Service.qml README.md`
> If navigation functions no longer match Current state, stop and report.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: MED
- **Depends on**: none
- **Category**: direction
- **Planned at**: commit `e1e86c6`, 2026-08-16

## Why this matters

Projects and deployments are currently separate flat lists. Opening a project immediately leaves the shell for the dashboard, when the more useful local action is seeing that project's recent deployment history.

## Current state

- `Panel.qml:62-69` supports only `""`, `projects`, and `deployments` routes.
- `Panel.qml:84-89` opens project rows directly in the browser.
- `Api.js:64-66` fetches one account-wide deployment list.
- `Model.buildRows` shapes account-wide project and deployment routes.

## Commands you will need

| Purpose | Command | Expected |
|---|---|---|
| Validate | `omarchy plugin validate .` | exit 0 |
| Reload | `omarchy restart shell` | exit 0 |
| Runtime | `omarchy-shell io.github.wesleycole.vercel diagnose` | valid JSON, empty `lastError` |

## Scope

**In scope**: `Panel.qml`, `Model.js`, `Api.js`, `Service.qml`, `README.md`

**Out of scope**: pagination beyond configured deployment limit, new API credentials, project mutation.

## Steps

1. Extend normalized deployment rows with a stable project identifier/name from the Vercel response. Confirm the actual field from a sanitized response or official API schema; do not guess silently.
2. Represent navigation with a selected project ID/name alongside the existing route. Enter/Return on a project row should select it and route to project deployments.
3. Filter deployments for that project in `Model.buildRows`. If the account-wide deployment response does not contain enough history, add a project-filter query supported by `GET /v7/deployments` and fetch on drill-down.
4. Make `h`/Escape return to the projects route with cursor position restored. A second back returns to overview.
5. Preserve explicit browser actions: use `o` for the production/live URL and add `b` for the Vercel project dashboard. Update legends and README.
6. Update hero title/meta to show the project name and deployment count. Add selected project details to diagnostics, never raw API payloads.

## Test plan

- Enter project from overview and projects route; both show only matching deployments.
- Back restores the prior project cursor.
- Project with zero recent deployments shows a non-selectable empty row.
- `o` opens the live site and `b` opens the Vercel dashboard.
- Search remains account-wide and leaving search restores the previous route.

## Done criteria

- [ ] `omarchy plugin validate .` exits 0.
- [ ] Project drill-down contains no deployments from another project.
- [ ] Back navigation and cursor restoration work from mouse and keyboard.
- [ ] Empty projects render a clear empty state.
- [ ] No files outside scope (plus `plans/README.md`) are modified.

## STOP conditions

Stop if the list-deployments API does not provide or support a stable project filter, or if satisfying the feature requires an undocumented endpoint.

## Maintenance notes

Keep filtering in `Model.js` when the account-wide payload is sufficient; only add network requests when necessary. Preserve keyboard-first behavior and the existing panel lifecycle.
