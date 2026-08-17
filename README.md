# Vercel for Omarchy

A keyboard-driven Omarchy bar widget for Vercel projects, live deployment
status, completion notifications, logs, and failed-build alerts. It uses your
existing Vercel CLI login and requires no additional credentials.

## Development install

The plugin is currently developed directly at:

```text
~/.config/omarchy/plugins/io.github.wesleycole.vercel
```

Discover and enable it:

```sh
omarchy-shell shell rescanPlugins
omarchy plugin enable io.github.wesleycole.vercel
omarchy bar move io.github.wesleycole.vercel --section right
```

## Requirements

- Omarchy with the Quattro shell plugin runtime
- `vercel`, authenticated with `vercel login`
- `curl`
- `wl-copy` for copy actions

The plugin reads the Vercel CLI OAuth token from
`$XDG_DATA_HOME/com.vercel.cli/auth.json` and the selected team from
`$XDG_DATA_HOME/com.vercel.cli/config.json`. It does not modify either file.

## Keys

| Key | Action |
|---|---|
| `j` / `k`, arrows | Move selection |
| Enter | Drill into a project or open a deployment |
| `p` | Show all projects |
| `d` | Show recent deployments |
| `/` | Search projects and deployments |
| `o` | Open live URL |
| `b` | Open the Vercel project/deployment dashboard |
| `i` | Inspect a deployment in a visible terminal |
| `l` | Show deployment build logs in a visible terminal |
| `f` | Follow deployment runtime logs in a visible terminal |
| `c` | Copy live URL or ID |
| `R` | Confirm and redeploy in a visible terminal |
| `r` | Refresh |
| `C` | Clear all current Needs Attention items |
| `h` / Escape | Return to overview, then close |

Mouse controls: left click toggles the panel, right click refreshes, and middle
click opens the Vercel dashboard. Deployment rows in the overview and inside a
project use the Git commit message as the title and show the project (where
needed), status, environment, branch, and short SHA instead of repeating the
project name. Project rows load their production-domain favicon through
[`favicon.im`](https://favicon.im), falling back to the original square marker
when no production domain is available. This sends each public production
hostname to that third-party favicon service when the project list is shown.
The panel hero keeps the Vercel triangle in account-level views and switches to
the selected project's favicon while viewing that project's deployments.

## Settings

Add values to the widget entry in `~/.config/omarchy/shell.json`:

```jsonc
{
  "id": "io.github.wesleycole.vercel",
  "refreshIntervalSec": 60,
  "activeRefreshIntervalSec": 8,
  "deploymentRows": 20,
  "notifications": true,
  "teamId": ""
}
```

An empty `teamId` uses `currentTeam` from the Vercel CLI config. Set it to
`personal` to show the personal account instead. The plugin polls every
`activeRefreshIntervalSec` seconds while a deployment is queued, initializing,
or building, then returns to `refreshIntervalSec` when idle. Notifications are
only emitted for deployments first observed running in the current shell
session, so shell startup does not replay historical results.

Clearing Needs Attention acknowledges the current failed deployment IDs. They
remain visible in deployment history, but disappear from Needs Attention and no
longer keep the bar warning badge active. Acknowledgements persist in
`$XDG_STATE_HOME/omarchy/vercel.json`; failures from newer deployments still
appear normally.

## Diagnostics

```sh
omarchy-shell io.github.wesleycole.vercel diagnose
quickshell log -p "$OMARCHY_PATH/shell" --tail 100
```

## Security

This plugin runs unsandboxed with user permissions, like every Omarchy shell
plugin. The existing Vercel CLI token is supplied to `curl -K -` over stdin
rather than placed in process arguments or environment variables. No token
value is included in diagnostics or logs.

## Install from GitHub (after publishing)

```sh
omarchy plugin add https://github.com/wesleycole/omarchy-vercel.git --enable
```
