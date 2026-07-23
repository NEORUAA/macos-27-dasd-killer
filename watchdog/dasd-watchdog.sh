#!/bin/zsh
set -u

# One-shot watchdog for macOS dasd memory leaks.
# Intended to be run by launchd every N seconds, not as a hot loop.

PROCESS_NAME="${PROCESS_NAME:-dasd}"
EXPECTED_PROCESS_PATH="${EXPECTED_PROCESS_PATH:-/usr/libexec/dasd}"
EXPECTED_PROCESS_UID="${EXPECTED_PROCESS_UID:-0}"
THRESHOLD_MB="${THRESHOLD_MB:-1024}"
TERM_GRACE_SECONDS="${TERM_GRACE_SECONDS:-5}"
POST_KILL_REFRESH_WAIT_SECONDS="${POST_KILL_REFRESH_WAIT_SECONDS:-2}"
LOG_TAG="${LOG_TAG:-dasd-watchdog}"
STATE_FILE="${STATE_FILE:-/var/tmp/dasd-watchdog.state}"
LAST_KILL_FILE="${LAST_KILL_FILE:-/var/tmp/dasd-watchdog-last-kill.state}"
FOOTPRINT_TOOL="${FOOTPRINT_TOOL:-/usr/local/sbin/dasd-footprint}"

for integer_name in THRESHOLD_MB TERM_GRACE_SECONDS POST_KILL_REFRESH_WAIT_SECONDS EXPECTED_PROCESS_UID; do
  integer_value="${(P)integer_name}"
  if ! [[ "$integer_value" == <-> ]]; then
    echo "$integer_name must be an integer, got: $integer_value" >&2
    exit 2
  fi
done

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

is_expected_process() {
  local pid="$1"
  local identity_output process_uid process_path

  identity_output="$(/bin/ps -p "$pid" -o uid=,comm= 2>/dev/null | /usr/bin/awk 'NR == 1 { print $1; print $2 }')"
  [[ -n "$identity_output" ]] || return 1

  process_uid="$(print -r -- "$identity_output" | /usr/bin/awk 'NR == 1 { print; exit }')"
  process_path="$(print -r -- "$identity_output" | /usr/bin/awk 'NR == 2 { print; exit }')"
  [[ "$process_uid" == "$EXPECTED_PROCESS_UID" && "$process_path" == "$EXPECTED_PROCESS_PATH" ]]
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

find_expected_pids() {
  local pid_output pid
  local -a candidate_pids

  REPLY=()
  pid_output="$(/usr/bin/pgrep -x "$PROCESS_NAME" 2>/dev/null)"
  [[ -n "$pid_output" ]] || return 0
  candidate_pids=("${(@f)pid_output}")

  for pid in "${candidate_pids[@]}"; do
    [[ -n "$pid" ]] || continue
    if is_expected_process "$pid"; then
      REPLY+=("$pid")
    fi
  done
}

write_current_state() {
  local max_memory_kb=0
  local max_rss_kb=0
  local pid_list=""
  local metric_name="phys_footprint"
  local memory_line memory_kb rss_kb
  local pid
  local -a current_pids

  find_expected_pids
  current_pids=("${REPLY[@]}")

  for pid in "${current_pids[@]}"; do
    [[ -z "$pid_list" ]] && pid_list="$pid" || pid_list="${pid_list},$pid"

    memory_line="$(read_process_memory_kb "$pid" || true)"
    [[ -n "$memory_line" ]] || continue
    memory_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $1 }')"
    rss_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $2 }')"
    metric_name="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $3 }')"
    [[ "$memory_kb" == <-> && "$rss_kb" == <-> ]] || continue
    (( memory_kb > max_memory_kb )) && max_memory_kb="$memory_kb"
    (( rss_kb > max_rss_kb )) && max_rss_kb="$rss_kb"
  done

  now_epoch="$(/bin/date +%s)"
  write_state \
    "${#current_pids[@]}" \
    "$(( (max_memory_kb + 1023) / 1024 ))" \
    "$(( (max_rss_kb + 1023) / 1024 ))" \
    "$pid_list" \
    "$metric_name"
}

find_expected_pids
pids=("${REPLY[@]}")
did_kill=0

for pid in "${pids[@]}"; do
  memory_line="$(read_process_memory_kb "$pid" || true)"
  [[ -n "$memory_line" ]] || continue
  memory_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $1 }')"
  rss_kb="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $2 }')"
  metric_name="$(print -r -- "$memory_line" | /usr/bin/awk '{ print $3 }')"
  [[ "$memory_kb" == <-> && "$rss_kb" == <-> ]] || continue
  (( memory_kb >= threshold_kb )) || continue

  # Re-check the PID immediately before signaling it to avoid PID reuse races.
  is_expected_process "$pid" || continue

  memory_mb=$(( (memory_kb + 1023) / 1024 ))
  rss_mb=$(( (rss_kb + 1023) / 1024 ))
  /usr/bin/logger -t "$LOG_TAG" "killing $PROCESS_NAME pid=$pid ${metric_name}=${memory_mb}MB rss=${rss_mb}MB threshold=${THRESHOLD_MB}MB"
  write_last_kill "$pid" "$memory_mb" "$rss_mb"

  /bin/kill -TERM "$pid" 2>/dev/null || continue
  did_kill=1

  seconds_waited=0
  while (( seconds_waited < TERM_GRACE_SECONDS )); do
    is_expected_process "$pid" || break
    /bin/sleep 1
    (( seconds_waited += 1 ))
  done

  if is_expected_process "$pid"; then
    /usr/bin/logger -t "$LOG_TAG" "pid=$pid survived TERM; sending KILL"
    /bin/kill -KILL "$pid" 2>/dev/null || true
  fi
done

if (( did_kill )); then
  seconds_waited=0
  while (( seconds_waited < POST_KILL_REFRESH_WAIT_SECONDS )); do
    find_expected_pids
    (( ${#REPLY[@]} > 0 )) && break
    /bin/sleep 1
    (( seconds_waited += 1 ))
  done
fi

write_current_state
