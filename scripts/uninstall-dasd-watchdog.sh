#!/bin/zsh
set -eu

DEST_SCRIPT="/usr/local/sbin/dasd-watchdog"
DEST_FOOTPRINT="/usr/local/sbin/dasd-footprint"
DEST_PLIST="/Library/LaunchDaemons/com.local.dasd-watchdog.plist"

sudo /bin/launchctl bootout system "$DEST_PLIST" 2>/dev/null || true
sudo /bin/rm -f "$DEST_PLIST"
sudo /bin/rm -f "$DEST_SCRIPT"
sudo /bin/rm -f "$DEST_FOOTPRINT"
sudo /bin/rm -f /var/tmp/dasd-watchdog.state /var/tmp/dasd-watchdog-last-kill.state

echo "Removed com.local.dasd-watchdog"
