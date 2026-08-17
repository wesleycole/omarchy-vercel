# Plan 004: Inspect deployments and follow logs with the Vercel CLI

> **Executor instructions**: Follow this plan step by step and run every verification command. Update `plans/README.md` when complete.
>
> **Drift check (run first)**: `git diff --stat e1e86c6..HEAD -- Panel.qml Service.qml README.md`
> If action or keyboard handling changed materially, stop and reconcile first.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: direction
- **Planned at**: commit `e1e86c6`, 2026-08-16

## Why this matters

The plugin already has deployment IDs and an authenticated Vercel CLI, but diagnosing a build still requires manually finding and typing commands. Visible terminals preserve CLI output, prompts, and Ctrl-C while avoiding a second API/auth implementation.

## Current state

- `Service.qml:182-190` launches redeploy in a visible terminal:

```qml
Quickshell.execDetached([
  "omarchy-launch-floating-terminal-with-presentation",
  "vercel redeploy " + String(deploymentId).replace(/[^A-Za-z0-9_-]/g, "")
])
```

- `Panel.qml:212+` handles single-key actions; uppercase `R` confirms mutations.
- Normalized deployment rows contain `id`, `liveUrl`, state, and name.

## Commands you will need

| Purpose | Command | Expected |
|---|---|---|
| CLI syntax | `vercel inspect --help` and `vercel logs --help` | exit 0; use documented arguments |
| Validate | `omarchy plugin validate .` | exit 0 |
| Reload | `omarchy restart shell` | exit 0 |

## Scope

**In scope**: `Service.qml`, `Panel.qml`, `README.md`

**Out of scope**: parsing terminal output into QML, background log collection, storing logs, undocumented Vercel commands.

## Steps

1. Read the installed CLI help and choose stable commands for deployment inspection, build logs, and following runtime/build logs. Prefer deployment URL when the CLI documents URL input; otherwise use the sanitized deployment ID.
2. Refactor the existing terminal-launch behavior into one helper that safely accepts a fixed command plus a sanitized deployment target. Never interpolate names, URLs with query strings, or API-provided shell text.
3. Add service actions for inspect and logs/follow. These are read-only and require no confirmation.
4. Add keyboard actions on deployment rows: `i` inspect and `l` logs/follow. For project rows, show a transient “select a deployment” status rather than doing nothing.
5. Keep uppercase `R` as the only mutation in this group. Update route legends and README.
6. Close the panel after launching the terminal so focus moves predictably.

## Test plan

- `i` on a deployment opens a terminal and `vercel inspect` authenticates via the existing CLI session.
- `l` opens logs; following mode remains interruptible with Ctrl-C.
- `i`/`l` on project rows show a status and launch nothing.
- A deployment ID containing unexpected characters is rejected or strictly sanitized; no API-provided text becomes shell syntax.
- Existing `R` redeploy still requires confirmation.

## Done criteria

- [ ] Installed CLI help confirms every command and argument used.
- [ ] `omarchy plugin validate .` exits 0.
- [ ] Inspect and logs work against one real deployment without extra credentials.
- [ ] No untrusted response value is interpolated unsafely into a shell command.
- [ ] No files outside scope (plus `plans/README.md`) are modified.

## STOP conditions

Stop if the installed Vercel CLI has no documented command for the desired log mode, or if it requires exposing the OAuth token to argv/environment.

## Maintenance notes

CLI command syntax may change independently of the REST API. Keep commands documented in README and verify them when raising the minimum Vercel CLI version.
