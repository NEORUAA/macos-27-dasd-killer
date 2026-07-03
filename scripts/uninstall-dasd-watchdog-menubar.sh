#!/bin/zsh
set -eu

DEST_APP="$HOME/Applications/Dasd Watchdog.app"
AGENT_PLIST="$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist"
UID_VALUE="$(/usr/bin/id -u)"

/bin/launchctl bootout "gui/$UID_VALUE" "$AGENT_PLIST" 2>/dev/null || true
/usr/bin/pkill -x DasdWatchdogMenuBar 2>/dev/null || true
/bin/rm -f "$AGENT_PLIST"
/bin/rm -rf "$DEST_APP"

echo "Removed Dasd Watchdog menu bar app"
