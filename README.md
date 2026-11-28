# Logseq Reminders

Native macOS reminders for Logseq DB graphs. A background agent watches
`scheduled` and `deadline` blocks and sends notifications with **Mark Done** and
**Open in Logseq**. A Logseq plugin is the dashboard.

The agent uses the `logseq` CLI, not the UI. It schedules notifications with
macOS so they survive app restarts, and it reconciles missed reminders on launch
and wake.




## Requirements

- macOS 14 minimum; only macOS 27.2.1 has been tested.
- Logseq 2.x DB graph and the v2 `logseq` CLI.
- Xcode Command Line Tools / Swift 5.9+.
- A code-signing identity. Use Apple Development, or create a local self-signed
  certificate with `macos/scripts/create-signing-cert.sh`. macOS 27 denies
  notification permission to ad-hoc builds.




## Install

```bash
make install
```

The installer builds the app, puts it in `/Applications/Logseq Reminders.app`
(or `~/Applications`), adds a login item, and opens it. Allow notifications when
macOS asks.

Load the plugin in Logseq: Settings → Plugins → Load unpacked plugin →
`<repo>/plugin`.

Open the dashboard with ⌘⇧R, the toolbar icon, command palette → **Reminders:
Open dashboard**, or `/reminders`. Check the graph name in Settings. The agent
defaults to the most recently updated graph.

If notifications are denied, enable them in System Settings → Notifications →
Logseq Reminders.

For a stable self-signed identity:

```bash
bash macos/scripts/create-signing-cert.sh
make install
```

This asks for your login password, needs no Apple Developer account, and does
not notarize. Back up the certificate, losing it means granting notification
permission again. You can also set `CODESIGN_IDENTITY="Apple Development: Name
(TEAMID)" make install`.

## Usage

Add a date to any block:

```text
- Pay rent
  scheduled:: 2026-12-01 09:00
```

Each `scheduled` or `deadline` value produces one notification at its exact
time. Equal values are deduplicated. Date-only values notify at 09:00 local
time. Blocks with status Done or Canceled, and recycled blocks, are ignored.
There is no tag filter: every dated, non-done block is eligible.

**Mark Done** sets `logseq.property/status.done`, adding the property if needed.
Recurring blocks let Logseq advance the next occurrence. **Open in Logseq**
opens the block, clicking the notification body does the same. If Logseq is
closed and the CLI cannot update the block, the action is queued and retried.

Catch-up runs on launch, wake, every poll, and **Sync now**. It looks back 24
hours by default. If more than three reminders were missed, the agent sends one
summary plus the three most recent individual notifications, the dashboard lists
the rest. A reminder that was scheduled counts as delivered once its due time
passes, even if you dismiss or ignore the notification; catch-up only covers
reminders the agent could not schedule before they were due.




## Settings and files

The dashboard controls the graph, all-day time (09:00), poll interval (60s),
catch-up window (24h), and pause state.

- Config: `~/.config/logseq-reminders-native/config.json`
- State: `~/.config/logseq-reminders-native/state.json`
- Log: `~/.config/logseq-reminders-native/agent.log`
- API: `http://127.0.0.1:47823/api/status`
- Plugin setting: Background agent URL, default `http://127.0.0.1:47823`




## Troubleshooting

- **Notifications denied:** enable Logseq Reminders in System Settings →
  Notifications. If it is absent, rebuild with a stable identity.
- **Agent offline:** open `/Applications/Logseq Reminders.app`; check `launchctl
  list | grep logseq-reminders`.
- **Mark Done fails:** the action is queued and retried. Check the log and run
  `logseq list page -g <graph> --limit 1`.
- **No upcoming reminders:** the agent only reads `scheduled` and `deadline`;
  check the graph name.
- **Plugin missing:** reload it or restart Logseq. `plugin/dashboard.html` is a
  template, Logseq generates the entry. Run `make plugin` after editing the
  dashboard or styles.




## Limitations

- macOS only. No iPhone, Watch, Siri, or Reminders.app sync.
- One graph at a time. No tag or page filter. No snooze.
- The local API has no authentication. It is loopback-only for a single-user
  Mac, do not expose the port.
- A reminder created less than one poll interval before its due time may be
  caught by the next pass.
- Catch-up is capped at 24 hours by default and groups overflow into a summary.




## Development

```bash
cd macos && swift build
cd macos && swift test
make install
make plugin
make icon
```

`plugin/index.js` is a generated bundle: it embeds `dashboard.html` and
`style.css` so Logseq loads one script in its plugin iframe. Edit
`dashboard.html`, `style.css`, or the logic below the generated constants, then
run `make plugin`.

The agent binds to `127.0.0.1` and sends no graph data. It reads and writes only
the configured graph through the `logseq` CLI.

MIT. See [LICENSE](LICENSE).
