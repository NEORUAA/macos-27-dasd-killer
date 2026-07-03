#!/bin/zsh
set -u

# One-shot watchdog for macOS dasd memory leaks.
# Intended to be run by launchd every N seconds, not as a hot loop.

PROCESS_NAME="${PROCESS_NAME:-dasd}"
THRESHOLD_MB="${THRESHOLD_MB:-1024}"
TERM_GRACE_SECONDS="${TERM_GRACE_SECONDS:-5}"
LOG_TAG="${LOG_TAG:-dasd-watchdog}"
STATE_FILE="${STATE_FILE:-/var/tmp/dasd-watchdog.state}"
LAST_KILL_FILE="${LAST_KILL_FILE:-/var/tmp/dasd-watchdog-last-kill.state}"
FOOTPRINT_TOOL="${FOOTPRINT_TOOL:-/usr/local/sbin/dasd-footprint}"

if ! [[ "$THRESHOLD_MB" == <-> ]]; then
  echo "THRESHOLD_MB must be an integer, got: $THRESHOLD_MB" >&2
  exit 2
fi

threshold_kb=$(( THRESHOLD_MB * 1024 ))
now_epoch="$(/bin/date +%s)"

read_state_value() {
  local file="$1"
  local key="$2"
  [[ -r "$file" ]] || return 0
  /usr/bin/awk -F= -v wanted="$key" '$1 == wanted { print substr($0, length($1) + 2); exit }' "$file" 2>/dev/null
}

write_state() {
  local process_count="$1"
  local current_memory_mb="$2"
  local current_rss_mb="$3"
  local current_pids="$4"
  local metric_name="$5"
  local last_kill_epoch last_kill_memory_mb last_kill_rss_mb last_kill_pid temp_file

  last_kill_epoch="$(read_state_value "$LAST_KILL_FILE" "last_kill_epoch")"
  last_kill_memory_mb="$(read_state_value "$LAST_KILL_FILE" "last_kill_memory_mb")"
  last_kill_rss_mb="$(read_state_value "$LAST_KILL_FILE" "last_kill_rss_mb")"
  last_kill_pid="$(read_state_value "$LAST_KILL_FILE" "last_kill_pid")"

  [[ "$last_kill_epoch" == <-> ]] || last_kill_epoch=""
  [[ "$last_kill_memory_mb" == <-> ]] || last_kill_memory_mb=""
  [[ "$last_kill_rss_mb" == <-> ]] || last_kill_rss_mb=""
  [[ "$last_kill_pid" == <-> ]] || last_kill_pid=""

  temp_file="${STATE_FILE}.$$"
  {
    print -r -- "process_name=$PROCESS_NAME"
    print -r -- "last_check_epoch=$now_epoch"
    print -r -- "threshold_mb=$THRESHOLD_MB"
    print -r -- "process_count=$process_count"
    print -r -- "metric=$metric_name"
    print -r -- "current_memory_mb=$current_memory_mb"
    print -r -- "current_rss_mb=$current_rss_mb"
    print -r -- "current_pids=$current_pids"
    print -r -- "last_kill_epoch=$last_kill_epoch"
    print -r -- "last_kill_memory_mb=$last_kill_memory_mb"
    print -r -- "last_kill_rss_mb=$last_kill_rss_mb"
    print -r -- "last_kill_pid=$last_kill_pid"
  } > "$temp_file"
  /bin/chmod 644 "$temp_file" 2>/dev/null || true
  /bin/mv -f "$temp_file" "$STATE_FILE"
}

write_last_kill() {
  local pid="$1"
  local memory_mb="$2"
  local rss_mb="$3"
  local temp_file

  temp_file="${LAST_KILL_FILE}.$$"
  {
    print -r -- "last_kill_epoch=$(/bin/date +%s)"
    print -r -- "last_kill_memory_mb=$memory_mb"
    print -r -- "last_kill_rss_mb=$rss_mb"
    print -r -- "last_kill_pid=$pid"
  } > "$temp_file"
  /bin/chmod 644 "$temp_file" 2>/dev/null || true
  /bin/mv -f "$temp_file" "$LAST_KILL_FILE"
}

read_process_memory_kb() {
  local pid="$1"
  local footprint_output footprint_bytes resident_bytes rss_kb

  if [[ -x "$FOOTPRINT_TOOL" ]]; then
    footprint_output="$("$FOOTPRINT_TOOL" "$pid" 2>/dev/null || true)"
    if [[ -n "$footprint_output" ]]; then
      footprint_bytes="$(print -r -- "$footprint_output" | /usr/bin/awk 'NR == 1 { print $2 }')"
      resident_bytes="$(print -r -- "$footprint_output" | /usr/bin/awk 'NR == 1 { print $3 }')"
      if [[ "$footprint_bytes" == <-> && "$resident_bytes" == <-> ]]; then
        print -r -- "$(( (footprint_bytes + 1023) / 1024 )) $(( (resident_bytes + 1023) / 1024 )) phys_footprint"
        return 0
      fi
    fi
  fi

  rss_kb="$(/bin/ps -o rss= -p "$pid" 2>/dev/null | /usr/bin/tr -d '[:space:]')"
  if [[ "$rss_kb" == <-> ]]; then
    print -r -- "$rss_kb $rss_kb rss_fallback"
    return 0
  fi

  return 1
}

pid_output="$(/usr/bin/pgrep -x "$PROCESS_NAME" 2>/dev/null)"
if [[ -z "$pid_output" ]]; then
  write_state 0 0 0 "" "phys_footprint"
  exit 0
fi
pids=("${(@f)pid_output}")

max_memory_kb=0
max_rss_kb=0
pid_list=""
metric_name="phys_footprint"

for pid in "${pids[@]}"; do
  [[ -n "$pid" ]] || continue
  [[ -z "$pid_list" ]] && pid_list="$pid" || pid_list="${pid_list},$pid"

  memory_line="$(read_process_memory_kb "$pid" || true)"
  [[ -n "$memory_line" ]] || continue
  memory_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $1 }')"
  rss_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $2 }')"
  metric_name="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $3 }')"
  [[ "$memory_kb" == <-> && "$rss_kb" == <-> ]] || continue
  (( memory_kb > max_memory_kb )) && max_memory_kb="$memory_kb"
  (( rss_kb > max_rss_kb )) && max_rss_kb="$rss_kb"

  if (( memory_kb < threshold_kb )); then
    continue
  fi

  memory_mb=$(( (memory_kb + 1023) / 1024 ))
  rss_mb=$(( (rss_kb + 1023) / 1024 ))
  /usr/bin/logger -t "$LOG_TAG" "killing $PROCESS_NAME pid=$pid ${metric_name}=${memory_mb}MB rss=${rss_mb}MB threshold=${THRESHOLD_MB}MB"
  write_last_kill "$pid" "$memory_mb" "$rss_mb"

  /bin/kill -TERM "$pid" 2>/dev/null || continue
  /bin/sleep "$TERM_GRACE_SECONDS"

  if /bin/kill -0 "$pid" 2>/dev/null; then
    /usr/bin/logger -t "$LOG_TAG" "pid=$pid survived TERM; sending KILL"
    /bin/kill -KILL "$pid" 2>/dev/null || true
  fi
done

max_memory_mb=$(( (max_memory_kb + 1023) / 1024 ))
max_rss_mb=$(( (max_rss_kb + 1023) / 1024 ))
write_state "${#pids[@]}" "$max_memory_mb" "$max_rss_mb" "$pid_list" "$metric_name"
