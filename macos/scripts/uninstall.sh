#!/usr/bin/env bash
set -euo pipefail

LABEL="com.alextsurko.logseq-reminders"
OLD_LABEL="com.alextsurko.logseq-reminders-native"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

for item in "$LABEL" "$OLD_LABEL"; do
  launchctl bootout "gui/$(id -u)/$item" 2>/dev/null || true
done
rm -f "$PLIST" "$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
rm -rf "/Applications/Logseq Reminders.app" "$HOME/Applications/Logseq Reminders.app"

echo "Removed the app and login item."
echo "Kept config/logs at $HOME/.config/logseq-reminders-native"
echo "Remove them manually if you want a clean uninstall."
