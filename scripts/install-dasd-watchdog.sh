#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
REPO_DIR="${SCRIPT_DIR:h}"
SRC_SCRIPT="$REPO_DIR/watchdog/dasd-watchdog.sh"
SRC_FOOTPRINT_SOURCE="$REPO_DIR/watchdog/dasd-footprint.c"
SRC_FOOTPRINT_BIN="$REPO_DIR/watchdog/dasd-footprint"
SRC_PLIST="$REPO_DIR/launchd/com.local.dasd-watchdog.plist"

DEST_SCRIPT="/usr/local/sbin/dasd-watchdog"
DEST_FOOTPRINT="/usr/local/sbin/dasd-footprint"
DEST_PLIST="/Library/LaunchDaemons/com.local.dasd-watchdog.plist"

INSTALL_THRESHOLD_MB="${THRESHOLD_MB:-1024}"
INSTALL_INTERVAL_SECONDS="${START_INTERVAL_SECONDS:-60}"
INSTALL_TERM_GRACE_SECONDS="${TERM_GRACE_SECONDS:-5}"

for value_name in INSTALL_THRESHOLD_MB INSTALL_INTERVAL_SECONDS INSTALL_TERM_GRACE_SECONDS; do
  value="${(P)value_name}"
  if ! [[ "$value" == <-> ]]; then
    echo "${value_name#INSTALL_} must be an integer, got: $value" >&2
    exit 2
  fi
done

if [[ ! -f "$SRC_SCRIPT" || ! -f "$SRC_PLIST" ]]; then
  echo "Run this installer from the repository checkout." >&2
  exit 1
fi

sudo /usr/bin/install -d -m 755 /usr/local/sbin
sudo /usr/bin/install -m 755 "$SRC_SCRIPT" "$DEST_SCRIPT"
if [[ -x "$SRC_FOOTPRINT_BIN" ]]; then
  sudo /usr/bin/install -m 755 "$SRC_FOOTPRINT_BIN" "$DEST_FOOTPRINT"
elif [[ -f "$SRC_FOOTPRINT_SOURCE" ]]; then
  /usr/bin/xcrun clang -O2 -Wall -Wextra -o /tmp/dasd-footprint "$SRC_FOOTPRINT_SOURCE"
  sudo /usr/bin/install -m 755 /tmp/dasd-footprint "$DEST_FOOTPRINT"
  /bin/rm -f /tmp/dasd-footprint
else
  echo "Missing dasd-footprint helper; falling back to RSS will not match Activity Monitor." >&2
fi
sudo /usr/bin/install -m 644 "$SRC_PLIST" "$DEST_PLIST"
sudo /usr/sbin/chown root:wheel "$DEST_PLIST"
sudo /usr/libexec/PlistBuddy -c "Set :EnvironmentVariables:THRESHOLD_MB $INSTALL_THRESHOLD_MB" "$DEST_PLIST"
sudo /usr/libexec/PlistBuddy -c "Set :EnvironmentVariables:TERM_GRACE_SECONDS $INSTALL_TERM_GRACE_SECONDS" "$DEST_PLIST"
sudo /usr/libexec/PlistBuddy -c "Set :StartInterval $INSTALL_INTERVAL_SECONDS" "$DEST_PLIST"

sudo /bin/launchctl bootout system "$DEST_PLIST" 2>/dev/null || true
sudo /bin/launchctl bootstrap system "$DEST_PLIST"
sudo /bin/launchctl enable system/com.local.dasd-watchdog
sudo /bin/launchctl kickstart -k system/com.local.dasd-watchdog

echo "Installed com.local.dasd-watchdog"
echo "Policy: check every ${INSTALL_INTERVAL_SECONDS}s, kill dasd only when Activity Monitor-style footprint >= ${INSTALL_THRESHOLD_MB} MB."
echo "Logs: log show --predicate 'process == \"dasd-watchdog\"' --last 1h"
echo "State: /var/tmp/dasd-watchdog.state"
