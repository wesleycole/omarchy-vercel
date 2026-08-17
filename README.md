# Vercel for Omarchy

A keyboard-driven Omarchy bar widget for Vercel projects, recent deployments,
failed-build alerts, and AI Gateway credit usage.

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
- An AI Gateway API key for the AI usage card

The plugin reads the Vercel CLI token from
`$XDG_DATA_HOME/com.vercel.cli/auth.json` and the selected team from
`$XDG_DATA_HOME/com.vercel.cli/config.json`. It does not modify either file.

### AI Gateway usage

Create an AI Gateway API key in Vercel, then store only the key in a private
file:

```sh
install -d -m 700 ~/.config/vercel
install -m 600 /dev/null ~/.config/vercel/ai-gateway-key
$EDITOR ~/.config/vercel/ai-gateway-key
```

The default path can be changed with `aiGatewayKeyPath` in the widget settings.
The widget polls the free `GET /v1/credits` endpoint, showing remaining balance
and lifetime spend. It deliberately does **not** poll the paid Custom Reporting
API (`GET /v1/report`, currently billed per query).

## Keys

| Key | Action |
|---|---|
| `j` / `k`, arrows | Move selection |
| Enter | Open selected project or deployment |
| `p` | Show all projects |
| `d` | Show recent deployments |
| `a` | Open AI Gateway dashboard |
| `/` | Search projects and deployments |
| `o` | Open live URL |
| `c` | Copy live URL or ID |
| `R` | Confirm and redeploy in a visible terminal |
| `r` | Refresh |
| `h` / Escape | Return to overview, then close |

Mouse controls: left click toggles the panel, right click refreshes, and middle
click opens the Vercel dashboard.

## Settings

Add values to the widget entry in `~/.config/omarchy/shell.json`:

```jsonc
{
  "id": "io.github.wesleycole.vercel",
  "refreshIntervalSec": 60,
  "aiRefreshIntervalSec": 900,
  "deploymentRows": 20,
  "teamId": "",
  "aiGatewayKeyPath": ""
}
```

An empty `teamId` uses `currentTeam` from the Vercel CLI config. Set it to
`personal` to show the personal account instead.

## Diagnostics

```sh
omarchy-shell io.github.wesleycole.vercel diagnose
quickshell log -p "$OMARCHY_PATH/shell" --tail 100
```

## Security

This plugin runs unsandboxed with user permissions, like every Omarchy shell
plugin. Tokens are supplied to `curl -K -` over stdin rather than placed in
process arguments. No token value is included in diagnostics or logs.

## Install from GitHub (after publishing)

```sh
omarchy plugin add https://github.com/wesleycole/omarchy-vercel.git --enable
```
