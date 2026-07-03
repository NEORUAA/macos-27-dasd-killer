#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
REPO_DIR="${SCRIPT_DIR:h}"
SRC_APP="$REPO_DIR/dist/Dasd Watchdog.app"
DEST_DIR="$HOME/Applications"
DEST_APP="$DEST_DIR/Dasd Watchdog.app"
AGENT_DIR="$HOME/Library/LaunchAgents"
AGENT_PLIST="$AGENT_DIR/com.local.dasd-watchdog-menubar.plist"
UID_VALUE="$(/usr/bin/id -u)"

if [[ ! -d "$SRC_APP" ]]; then
  echo "Dasd Watchdog.app was not found; building it now."
  "$REPO_DIR/menubar/scripts/build_app.sh" >/dev/null
fi

/bin/mkdir -p "$DEST_DIR" "$AGENT_DIR"
/bin/rm -rf "$DEST_APP"
/usr/bin/ditto "$SRC_APP" "$DEST_APP"

/bin/cat > "$AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.local.dasd-watchdog-menubar</string>

  <key>ProgramArguments</key>
  <array>
    <string>$DEST_APP/Contents/MacOS/DasdWatchdogMenuBar</string>
  </array>

  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
PLIST

/bin/launchctl bootout "gui/$UID_VALUE" "$AGENT_PLIST" 2>/dev/null || true
/bin/launchctl bootstrap "gui/$UID_VALUE" "$AGENT_PLIST"
/bin/launchctl enable "gui/$UID_VALUE/com.local.dasd-watchdog-menubar"
/bin/launchctl kickstart -k "gui/$UID_VALUE/com.local.dasd-watchdog-menubar"

echo "Installed Dasd Watchdog menu bar app"
echo "App: $DEST_APP"
