# Logseq Reminders

Native macOS reminders for Logseq DB graphs. A small background agent watches `scheduled` and `deadline` blocks and posts real macOS notifications with **Mark Done** and **Open in Logseq** actions. A thin Logseq plugin is the dashboard: status, upcoming/missed lists, settings, and a test button.

> **Status:** v0.1.0, macOS 14+, Logseq 2.x DB graphs, one graph at a time.
> This is a local-first personal tool. It is not affiliated with Logseq.

## What it does

- **Exact-time notifications** for `scheduled` and `deadline`, one notification per date. No 15/5/0 pre-alert chain.
- **Mark Done** right in the notification. The block's status is written back to Logseq, including plain non-task blocks.
- **Open in Logseq** from the notification or the dashboard.
- **Catch-up after sleep or a break**: on launch/wake the agent checks the last 24 hours, shows up to three recent missed reminders, and groups the rest into a summary. The full missed list lives in the plugin.
- **Recurring blocks** keep working: marking Done lets Logseq advance the next occurrence, then the agent refreshes.
- **Survives restarts**: notifications are scheduled with macOS `UNCalendarNotificationTrigger`, so they fire even when the agent is not running. The agent catches up on launch.
- **Works while Logseq is closed**: the agent talks to the `logseq` CLI, not the UI.

## Architecture

```
Logseq DB graph
      │
      │  logseq CLI (query / upsert)
      ▼
Logseq Reminders.app  ──  UNUserNotificationCenter  ──  macOS banners
      │  local HTTP API 127.0.0.1:47823
      ▼
Logseq plugin (dashboard)
```

- The **native agent** owns polling, scheduling, notifications, actions, catch-up, and the missed list. It is a background-only app (`LSUIElement`); there is no menu bar or Dock icon.
- The **Logseq plugin** is the only UI. It reads the agent's status over localhost HTTP and writes settings back.
- The CLI path is resolved at startup: configured path → `~/.local/bin/logseq` → `/opt/homebrew/bin/logseq` → `/usr/local/bin/logseq` → `PATH`.

## Requirements

- macOS 14 or later.
- Logseq 2.x with a **DB graph** and the v2 `logseq` CLI.
- Xcode Command Line Tools / Swift 5.9+ to build.
- A code-signing identity for reliable macOS notifications:
  - An **Apple Development** identity if you have one (the build script uses the first one it finds), or
  - A local **self-signed** identity created by `macos/scripts/create-signing-cert.sh` (no Apple Developer account required), or
  - Ad-hoc signing as a last resort. On macOS 26/27 ad-hoc builds may be denied notification permission.

## Install

```bash
# 1. Build and install the agent (also installs a login item and opens the app)
make install

# 2. Load the plugin in Logseq
#    Settings → Plugins → Load unpacked plugin → select:
#    <repo>/plugin
```

The installer puts the app in `/Applications/Logseq Reminders.app` when writable, otherwise `~/Applications`. It also installs `~/Library/LaunchAgents/com.alextsurko.logseq-reminders.plist`.

On first launch:

1. Allow notifications when macOS asks.
2. Open the plugin dashboard (bell icon in the toolbar, command palette → **Reminders: Open dashboard**, or `/reminders`).
3. Check the graph name and settings. The agent auto-detects the most recently updated graph; you can change it in the dashboard.

If macOS does not ask and the dashboard says `Notifications: denied`, open **System Settings → Notifications → Logseq Reminders** and enable banners.

### Optional: stable self-signed identity

```bash
bash macos/scripts/create-signing-cert.sh
make install
```

This creates a local code-signing certificate, imports it into your login keychain, and trusts it. It will ask for your login password. It is not an Apple Developer account and does not notarize anything. Back up your keychain or export the certificate: losing it means re-granting notification permission.

You can also point the build at an existing identity:

```bash
CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" make install
```

## Usage

Add a `scheduled` or `deadline` date/time to any block or task:

```text
- Pay rent
  scheduled:: 2026-12-01 09:00
```

- `scheduled` and `deadline` each produce one notification at their exact time.
- If both are set to the same time, they are deduplicated.
- Date-only values notify at **09:00** local time, configurable in the dashboard.
- Blocks with status **Done** or **Canceled**, and recycled blocks, are ignored.
- There is **no tag filter**: every non-done, non-recycled block with a date is eligible.

### Notification actions

- **Mark Done** — sets `logseq.property/status` to Done. If the block has no status, the status property is added. For recurring blocks, Logseq advances the next occurrence and the agent reschedules.
- **Open in Logseq** — opens `logseq://graph/<graph>?block-id=<uuid>`.
- Clicking the notification body also opens the block.

If Logseq is closed and the CLI cannot update the block immediately, the action is queued and retried on the next poll. The dashboard shows pending actions.

### Catch-up

The agent reconciles on:

- launch,
- system wake,
- every scheduled poll,
- **Sync now** in the dashboard.

It looks back **24 hours** (configurable 1–72h). If more than three reminders were missed, it sends one summary notification plus the three most recent individual notifications. Everything missed is listed in the plugin dashboard, where you can mark it Done or open it.

## Settings

The dashboard's **Settings** section writes to the agent:

| Setting | Default | Meaning |
|---|---|---|
| Graph | auto-detected | Logseq graph name |
| All-day time | `09:00` | Local time for date-only values |
| Poll interval | `60` seconds | How often the agent re-reads the graph |
| Catch-up window | `24` hours | How far back missed reminders are recovered |
| Paused | off | Stops scheduling; existing pending notifications are removed |

Agent config: `~/.config/logseq-reminders-native/config.json`
Agent state: `~/.config/logseq-reminders-native/state.json`
Agent log: `~/.config/logseq-reminders-native/agent.log`
Local API: `http://127.0.0.1:47823/api/status`
Plugin settings: the **Background agent URL** field in Logseq's plugin settings (default `http://127.0.0.1:47823`).

## Theme

The dashboard follows Logseq's **light/dark mode** through the official plugin API:

- `logseq.App.getUserConfigs()` → `preferredThemeMode`
- `logseq.App.onThemeModeChanged(...)`

The palettes are based on the **iA Writer** theme: near-black paper, dulled ink, quiet chrome, and the theme's muted teal/amber only where a status needs it. The plugin does **not** read the host theme's CSS variables; a plugin iframe cannot access them reliably. If you switch to a different custom theme with a different color system, the dashboard keeps this neutral light/dark palette instead of trying to mimic it. That is deliberate: no scraping or injected CSS hacks.

## Troubleshooting

**Notifications are denied.**
Open System Settings → Notifications → Logseq Reminders and enable them. If the app does not appear, the build is unsigned or ad-hoc; rebuild with a valid identity (Apple Development or the self-signed script) and launch it again. Notification permission is tied to the app's identity.

**Dashboard says "Agent offline".**
The app is not running. Open `/Applications/Logseq Reminders.app` (or `~/Applications/...`). Check the LaunchAgent:

```bash
launchctl list | grep logseq-reminders
```

**"Could not mark done".**
The agent could not run the `logseq` CLI. Check the log. The action is queued and retried. Make sure the graph name is correct and the CLI works:

```bash
logseq list page -g <graph> --limit 1
```

**No upcoming reminders.**
The agent only reads blocks with `scheduled` or `deadline`. Check the graph name in the dashboard. The log shows the candidate count each poll.

**Plugin does not appear.**
Reload the plugin from Logseq settings, or restart Logseq. The plugin entry is generated by Logseq; `plugin/dashboard.html` is the dashboard template, not the plugin entry. Run `make plugin` after editing the dashboard or styles.

## Known limitations

- macOS only. No iPhone, Watch, Siri, or Reminders.app sync.
- One graph at a time.
- No tag/page filter. Every dated non-done block is eligible.
- No snooze action.
- No menu bar UI. The Logseq plugin is the dashboard.
- The local HTTP API is bound to `127.0.0.1` and has no authentication. It is designed for a single-user Mac; any local process could call it. Do not expose the port.
- Notifications require a stable code signature on current macOS. Ad-hoc signing may be denied.
- The agent polls on an interval; a reminder created less than one poll interval before its due time may be picked up by the next pass/catch-up rather than at the exact second.
- Catch-up is capped at 24 hours by default and groups overflow into a summary.

## Development

```bash
# native app
cd macos
swift build
swift build -c release
bash scripts/build-app.sh release

# install / uninstall
make install
make uninstall

# regenerate the plugin bundle (dashboard.html + style.css + index.js logic)
make plugin
```

The plugin's `index.js` is a generated bundle: it embeds `dashboard.html` and `style.css` so Logseq can load a single script inside its plugin iframe. Edit `plugin/dashboard.html`, `plugin/style.css`, or the logic in `plugin/index.js` below the generated constants, then run `make plugin`.

Repo layout:

```
macos/                 Swift package, app bundle, install scripts
  Sources/             agent, Logseq CLI client, notifications, HTTP API
  Resources/Info.plist app bundle metadata
  scripts/             build, install, uninstall, signing certificate
plugin/                Logseq plugin (unpacked)
  dashboard.html       dashboard markup template
  style.css            dashboard theme tokens and styles
  index.js             generated bundle + plugin logic
scripts/build-plugin.sh
```

## Security

- The agent binds its HTTP API to `127.0.0.1` only.
- It reads and writes only the configured Logseq graph through the `logseq` CLI.
- It does not send graph data anywhere. The only network access is the optional code-signing/build tooling and any GitHub update check you add yourself.
- The app is not sandboxed; it needs to launch the CLI and read/write local config.

## License

MIT. See [LICENSE](LICENSE).
