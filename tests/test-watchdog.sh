#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
REPO_DIR="${SCRIPT_DIR:h}"
TEST_DIR="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/dasd-watchdog-test.XXXXXX")"
TEST_PID=""

cleanup() {
  if [[ -n "$TEST_PID" ]]; then
    /bin/kill -KILL "$TEST_PID" 2>/dev/null || true
  fi
  /bin/rm -rf "$TEST_DIR"
}
trap cleanup EXIT

assert_state_value() {
  local file="$1"
  local key="$2"
  local expected="$3"
  local actual

  actual="$(/usr/bin/awk -F= -v wanted="$key" '$1 == wanted { print substr($0, length($1) + 2); exit }' "$file")"
  if [[ "$actual" != "$expected" ]]; then
    print -u2 -- "Expected $key=$expected, got $actual"
    exit 1
  fi
}

/usr/bin/xcrun clang -O2 -Wall -Wextra \
  -o "$TEST_DIR/dasd" \
  "$SCRIPT_DIR/fixtures/dasd.c"
/usr/bin/xcrun clang -O2 -Wall -Wextra \
  -o "$TEST_DIR/dasd-footprint" \
  "$REPO_DIR/watchdog/dasd-footprint.c"

"$TEST_DIR/dasd" &
TEST_PID="$!"
/bin/sleep 1

PROCESS_NAME="dasd" \
EXPECTED_PROCESS_PATH="$TEST_DIR/not-the-target" \
EXPECTED_PROCESS_UID="$(/usr/bin/id -u)" \
THRESHOLD_MB=0 \
TERM_GRACE_SECONDS=1 \
STATE_FILE="$TEST_DIR/decoy.state" \
LAST_KILL_FILE="$TEST_DIR/decoy-last-kill.state" \
FOOTPRINT_TOOL="$TEST_DIR/dasd-footprint" \
  "$REPO_DIR/watchdog/dasd-watchdog.sh"

if ! /bin/kill -0 "$TEST_PID" 2>/dev/null; then
  print -u2 -- "A same-name process at an unexpected path was killed"
  exit 1
fi
assert_state_value "$TEST_DIR/decoy.state" "process_count" "0"

PROCESS_NAME="dasd" \
EXPECTED_PROCESS_PATH="$TEST_DIR/dasd" \
EXPECTED_PROCESS_UID="$(/usr/bin/id -u)" \
THRESHOLD_MB=0 \
TERM_GRACE_SECONDS=1 \
STATE_FILE="$TEST_DIR/target.state" \
LAST_KILL_FILE="$TEST_DIR/target-last-kill.state" \
FOOTPRINT_TOOL="$TEST_DIR/dasd-footprint" \
  "$REPO_DIR/watchdog/dasd-watchdog.sh"

if /bin/kill -0 "$TEST_PID" 2>/dev/null; then
  print -u2 -- "The expected target process survived"
  exit 1
fi
TEST_PID=""

assert_state_value "$TEST_DIR/target.state" "process_count" "0"
assert_state_value "$TEST_DIR/target.state" "current_memory_mb" "0"

last_kill_memory="$(/usr/bin/awk -F= '$1 == "last_kill_memory_mb" { print $2; exit }' "$TEST_DIR/target-last-kill.state")"
if ! [[ "$last_kill_memory" == <-> && "$last_kill_memory" -gt 0 ]]; then
  print -u2 -- "Missing last-kill memory value"
  exit 1
fi

print -- "watchdog tests passed"
