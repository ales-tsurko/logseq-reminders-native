#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
APP_NAME="Logseq Reminders"
LABEL="com.alextsurko.logseq-reminders"
OLD_LABEL="com.alextsurko.logseq-reminders-native"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
if [[ -w /Applications ]]; then
  APP_DEST="/Applications/$APP_NAME.app"
else
  APP_DEST="$HOME/Applications/$APP_NAME.app"
fi

bash "$ROOT/scripts/build-app.sh" release

echo "==> Removing previous installs"
launchctl bootout "gui/$(id -u)/$OLD_LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
rm -rf "$HOME/Applications/$APP_NAME.app"

echo "==> Installing to $APP_DEST"
mkdir -p "$(dirname "$APP_DEST")"
rm -rf "$APP_DEST"
cp -R "$ROOT/dist/$APP_NAME.app" "$APP_DEST"

echo "==> Installing login item"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/open</string>
        <string>-a</string>
        <string>$APP_DEST</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
open -a "$APP_DEST"

cat <<EOF

Installed.

Next steps:
  1. Allow notifications for "Logseq Reminders" when macOS asks.
  2. In Logseq: Settings -> Plugins -> Load unpacked plugin -> select:
       $(dirname "$ROOT")/plugin
  3. Open the "Reminders" command from the command palette or toolbar.

Agent API: http://127.0.0.1:47823/api/status
Logs:     $HOME/.config/logseq-reminders-native/agent.log
Config:   $HOME/.config/logseq-reminders-native/config.json
EOF
