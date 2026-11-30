#!/usr/bin/env bash
# Self-contained, QML-independent display transaction & recovery helper (CC7.4).
#
# Hardened against Hydrogen's CC7.3 findings (#1-#9):
# - Private, ownership-validated (mode 700, non-symlink, owned by UID) storage.
# - Rejects reused/historical transaction IDs and stale/expired transactions.
# - Closes lock fd (9) before spawning ANY external command and bounds every
#   helper + its descendant process group via `timeout -k 2`.
# - Watchdog recovery never silently gives up on lock contention; terminates
#   a hung apply/confirm holder if needed and ALWAYS attempts restoration.
# - Copies itself into `$tx_dir/display-tx.sh` and schedules a wall-clock
#   (`OnCalendar`, `AccuracySec=100ms`) systemd user timer pointing at the
#   transaction-scoped copy with captured `HYPRLAND_INSTANCE_SIGNATURE` and
#   `XDG_RUNTIME_DIR`, so plugin removal/replacement or suspend cannot break recovery.
# - Enforces authoritative wall-clock deadline during confirmation.
# - Verifies persistence by physical monitor identity (mode, refresh rate,
#   position, scale, transform) AND preserves unrelated monitor lines; handles
#   initially absent settings files; restores backup atomically on any failure.
# - Strictly scoped to active non-mirrored outputs; explicitly rejects
#   Mirror/Single/disabled mutations and docked internal-display scale changes
#   (which conflict with Omarchy's 2s `omarchy-hyprland-monitor-clamshell` loop).
set -euo pipefail

SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
SELF_REAL=$(readlink -f "$SELF" 2>/dev/null || printf '%s' "$SELF")
TX_ROOT="${DISPLAY_TX_DIR:-${XDG_RUNTIME_DIR:-/tmp}/floating-islands-display-tx}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
SETTINGS_FILE="$STATE_HOME/omarchy/monitors/settings"
LOCK_FILE="$TX_ROOT/tx.lock"
LOCK_PID_FILE="$TX_ROOT/tx.lock.pid"
ACTIVE_FILE="$TX_ROOT/active"
CMD_TIMEOUT="${DISPLAY_TX_CMD_TIMEOUT:-5}"
LOCK_WAIT="${DISPLAY_TX_LOCK_WAIT:-5}"
READBACK_SETTLE_MS="${DISPLAY_TX_READBACK_SETTLE_MS:-3000}"
READBACK_POLL_MS="${DISPLAY_TX_READBACK_POLL_MS:-100}"
[[ $READBACK_SETTLE_MS =~ ^[0-9]+$ ]] || READBACK_SETTLE_MS=3000
[[ $READBACK_POLL_MS =~ ^[0-9]+$ && $READBACK_POLL_MS -ge 10 ]] || READBACK_POLL_MS=100

die_json() {
  local code="$1"
  local msg="$2"
  local extra="${3:-}"
  if [[ -n $extra ]]; then
    jq -cn --arg code "$code" --arg message "$msg" --arg recovery "$extra" \
      '{ok:false, code:$code, message:$message, recovery:$recovery}'
  else
    jq -cn --arg code "$code" --arg message "$msg" '{ok:false, code:$code, message:$message}'
  fi
  exit 1
}

dir_safe() {
  [[ -d $1 && ! -L $1 && -O $1 && $(stat -c %a "$1") == 700 ]]
}

ensure_safe_root() {
  if [[ -L $TX_ROOT ]]; then
    die_json "unsafe-storage" "Transaction root $TX_ROOT is a symlink; refusing to proceed"
  fi
  if [[ ! -e $TX_ROOT ]]; then
    (umask 077 && mkdir -p "$TX_ROOT") || die_json "storage-error" "Could not create $TX_ROOT"
  fi
  dir_safe "$TX_ROOT" || die_json "unsafe-storage" "Transaction root $TX_ROOT is not a private owner-only (700) directory"
  [[ ! -L $LOCK_FILE ]] || die_json "unsafe-storage" "Lock file $LOCK_FILE is a symlink"
  [[ ! -L $LOCK_PID_FILE ]] || die_json "unsafe-storage" "Lock owner file $LOCK_PID_FILE is a symlink"
  [[ ! -L $ACTIVE_FILE ]] || die_json "unsafe-storage" "Active marker $ACTIVE_FILE is a symlink"
}

valid_tx_id() {
  [[ ${1:-} =~ ^[A-Za-z0-9._-]{4,64}$ && ${1:-} != *..* ]]
}

valid_connector() {
  [[ ${1:-} =~ ^[A-Za-z0-9._-]+$ ]]
}

is_internal_connector() {
  [[ ${1:-} =~ ^(eDP|LVDS|DSI)- ]]
}

watchdog_unit_for() {
  printf 'floating-islands-display-revert-%s' "$1"
}

# Run an external command with lock fd 9 CLOSED and bounded wall-clock timeout
# (killing its entire process group on hang so descendants cannot hold anything).
run_cmd() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout -k 2 "$secs" "$@" 9>&-
  else
    "$@" 9>&-
  fi
}

# Run hyprctl bound to the captured instance signature when present.
run_hyprctl() {
  local sig="${CAPTURED_HYPR_SIG:-${HYPRLAND_INSTANCE_SIGNATURE:-}}"
  local rdir="${CAPTURED_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-}}"
  if [[ -n $sig && -n $rdir ]]; then
    XDG_RUNTIME_DIR="$rdir" HYPRLAND_INSTANCE_SIGNATURE="$sig" run_cmd "$CMD_TIMEOUT" hyprctl "$@"
  else
    run_cmd "$CMD_TIMEOUT" hyprctl "$@"
  fi
}

# Run hyprctl with a caller-provided timeout bounded by CMD_TIMEOUT.
run_hyprctl_budget() {
  local budget_secs="$1"
  shift
  (( budget_secs < 1 )) && budget_secs=1
  (( budget_secs > CMD_TIMEOUT )) && budget_secs="$CMD_TIMEOUT"
  local sig="${CAPTURED_HYPR_SIG:-${HYPRLAND_INSTANCE_SIGNATURE:-}}"
  local rdir="${CAPTURED_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-}}"
  if [[ -n $sig && -n $rdir ]]; then
    XDG_RUNTIME_DIR="$rdir" HYPRLAND_INSTANCE_SIGNATURE="$sig" run_cmd "$budget_secs" hyprctl "$@"
  else
    run_cmd "$budget_secs" hyprctl "$@"
  fi
}

now_ms() {
  date +%s%3N
}

sleep_ms() {
  local ms="$1"
  (( ms <= 0 )) && return 0
  local secs=$(( ms / 1000 ))
  local rem=$(( ms % 1000 ))
  sleep "$(printf '%d.%03d' "$secs" "$rem")"
}

proc_starttime() {
  local pid="$1"
  [[ -r /proc/$pid/stat ]] || return 1
  local stat_line rest
  stat_line=$(<"/proc/$pid/stat") || return 1
  # Field 2 (comm) is in parentheses and may contain spaces or ')'.
  rest="${stat_line##*) }"
  local -a fields
  read -r -a fields <<<"$rest"
  # Field 22 (starttime) is index 19 (0-based) starting from field 3 (state).
  local st="${fields[19]:-}"
  [[ $st =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$st"
}

proc_uid() {
  local pid="$1"
  [[ -r /proc/$pid/status ]] || return 1
  awk '/^Uid:/ { print $2; exit }' "/proc/$pid/status" 2>/dev/null
}

proc_holds_lock_file() {
  local pid="$1"
  local want_lock="$2"
  local fd target
  for fd in "/proc/$pid/fd"/*; do
    [[ -L $fd ]] || continue
    target=$(readlink -f "$fd" 2>/dev/null || true)
    if [[ $target == "$want_lock" ]]; then
      return 0
    fi
  done
  return 1
}

proc_matches_cmdline() {
  local pid="$1"
  local want_script="$2"
  [[ -r /proc/$pid/cmdline ]] || return 1
  local proc_cwd arg resolved
  proc_cwd=$(readlink -f "/proc/$pid/cwd" 2>/dev/null || true)
  while IFS= read -r -d '' arg; do
    [[ -z $arg ]] && continue
    if [[ $arg == "$want_script" ]]; then
      return 0
    fi
    if [[ $arg == /* ]]; then
      resolved=$(readlink -f "$arg" 2>/dev/null || true)
      [[ $resolved == "$want_script" ]] && return 0
    elif [[ -n $proc_cwd ]]; then
      resolved=$(readlink -f "$proc_cwd/$arg" 2>/dev/null || true)
      [[ $resolved == "$want_script" ]] && return 0
    fi
  done <"/proc/$pid/cmdline"
  return 1
}

write_lock_owner() {
  local my_start my_uid
  my_start=$(proc_starttime "$$" 2>/dev/null || echo 0)
  my_uid=$(id -u)
  printf '%s\t%s\t%s\t%s\n' "$$" "$my_start" "$my_uid" "$SELF_REAL" >"$LOCK_PID_FILE"
}

verify_lock_holder() {
  local holder_pid="$1"
  local holder_start="$2"
  local holder_uid="$3"
  local holder_self="$4"
  local lock_real="$5"
  local my_uid
  my_uid=$(id -u)

  [[ $holder_pid =~ ^[0-9]+$ && $holder_pid != "$$" ]] || return 1
  [[ $holder_start =~ ^[0-9]+$ && $holder_start != "0" ]] || return 1
  [[ $holder_uid =~ ^[0-9]+$ && $holder_uid == "$my_uid" ]] || return 1
  [[ -n $holder_self ]] || return 1

  local live_start live_uid
  live_start=$(proc_starttime "$holder_pid" 2>/dev/null || true)
  [[ $live_start == "$holder_start" ]] || return 1
  live_uid=$(proc_uid "$holder_pid" 2>/dev/null || true)
  [[ $live_uid == "$my_uid" ]] || return 1
  proc_matches_cmdline "$holder_pid" "$holder_self" || return 1
  proc_holds_lock_file "$holder_pid" "$lock_real" || return 1
  return 0
}

acquire_lock() {
  local mode="${1:-normal}"
  ensure_safe_root
  exec 9>"$LOCK_FILE"
  if flock -w "$LOCK_WAIT" 9; then
    write_lock_owner
    return 0
  fi

  if [[ $mode == "recovery" ]]; then
    # Recovery must not give up because a hung apply/confirm holds the lock,
    # but must prove exact process ownership (PID + starttime + UID + script +
    # open lock fd) before sending any signal so PID reuse or unrelated
    # processes are never targeted.
    local holder_pid="" holder_start="" holder_uid="" holder_self=""
    if [[ -f $LOCK_PID_FILE && ! -L $LOCK_PID_FILE ]]; then
      IFS=$'\t' read -r holder_pid holder_start holder_uid holder_self <"$LOCK_PID_FILE" || true
    fi
    local lock_real
    lock_real=$(readlink -f "$LOCK_FILE" 2>/dev/null || printf '%s' "$LOCK_FILE")

    if verify_lock_holder "$holder_pid" "$holder_start" "$holder_uid" "$holder_self" "$lock_real"; then
      kill -TERM "$holder_pid" 2>/dev/null || true
      if ! flock -w 1 9; then
        # Re-verify starttime before escalating to SIGKILL in case of rapid exit/reuse.
        if verify_lock_holder "$holder_pid" "$holder_start" "$holder_uid" "$holder_self" "$lock_real"; then
          kill -KILL "$holder_pid" 2>/dev/null || true
        fi
        flock -w 2 9 || die_json "lock-busy" "Display transaction lock remained busy after terminating hung holder"
      fi
      write_lock_owner
      return 0
    fi

    # Holder did not match verified ownership (stale PID file or unrelated process).
    # Never signal it; retry lock briefly in case the genuine holder just exited.
    if flock -w 1 9; then
      write_lock_owner
      return 0
    fi
    die_json "lock-busy" "Display transaction lock is held by an unverified process; refusing to signal unrelated PID"
  fi

  die_json "lock-busy" "Display transaction lock is busy"
}

arm_watchdog() {
  local tx_id="$1"
  local deadline_epoch="$2"
  local tx_helper="$3"
  local unit
  unit=$(watchdog_unit_for "$tx_id")

  if [[ -n ${DISPLAY_TX_WATCHDOG_CMD:-} ]]; then
    run_cmd "$CMD_TIMEOUT" "$DISPLAY_TX_WATCHDOG_CMD" arm "$tx_id" "$deadline_epoch" "$tx_helper"
    return $?
  fi

  command -v systemd-run >/dev/null 2>&1 || return 1
  command -v systemctl >/dev/null 2>&1 || return 1

  local cal_time
  cal_time=$(date -d "@$deadline_epoch" '+%Y-%m-%d %H:%M:%S') || return 1

  local env_args=()
  [[ -n ${CAPTURED_HYPR_SIG:-} ]] && env_args+=(--setenv="HYPRLAND_INSTANCE_SIGNATURE=$CAPTURED_HYPR_SIG")
  [[ -n ${CAPTURED_RUNTIME_DIR:-} ]] && env_args+=(--setenv="XDG_RUNTIME_DIR=$CAPTURED_RUNTIME_DIR")
  [[ -n ${STATE_HOME:-} ]] && env_args+=(--setenv="XDG_STATE_HOME=$STATE_HOME")
  env_args+=(--setenv="DISPLAY_TX_DIR=$TX_ROOT")

  run_cmd "$CMD_TIMEOUT" systemd-run --user \
    --unit="$unit" \
    --on-calendar="$cal_time" \
    --timer-property=AccuracySec=100ms \
    --collect \
    "${env_args[@]}" \
    -- /bin/bash "$tx_helper" revert "$tx_id" --watchdog >/dev/null 2>&1 || return 1

  run_cmd "$CMD_TIMEOUT" systemctl --user is-active "${unit}.timer" >/dev/null 2>&1 || return 1
}

disarm_watchdog() {
  local tx_id="$1"
  local unit
  unit=$(watchdog_unit_for "$tx_id")

  if [[ -n ${DISPLAY_TX_WATCHDOG_CMD:-} ]]; then
    run_cmd "$CMD_TIMEOUT" "$DISPLAY_TX_WATCHDOG_CMD" disarm "$tx_id" || true
    return 0
  fi

  run_cmd "$CMD_TIMEOUT" systemctl --user stop "${unit}.timer" >/dev/null 2>&1 || true
  run_cmd "$CMD_TIMEOUT" systemctl --user reset-failed "${unit}.timer" "${unit}.service" >/dev/null 2>&1 || true
}

apply_monitors_json() {
  local targets_json="$1"
  local live_json="$2"
  local count i name mode pos scale transform expr

  count=$(jq 'length' <<<"$targets_json")
  for (( i = 0; i < count; i++ )); do
    name=$(jq -r ".[$i].name" <<<"$targets_json")
    mode=$(jq -r ".[$i].mode // \"\"" <<<"$targets_json")
    pos=$(jq -r ".[$i].position // \"\"" <<<"$targets_json")
    scale=$(jq -r ".[$i].scale // \"\"" <<<"$targets_json")
    transform=$(jq -r ".[$i].transform // 0" <<<"$targets_json")

    valid_connector "$name" || return 1
    [[ $mode =~ ^[0-9]+x[0-9]+(@[0-9.]+)?$ ]] || return 1
    [[ $pos =~ ^-?[0-9]+x-?[0-9]+$ ]] || return 1
    [[ $scale =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 1
    [[ $transform =~ ^[0-7]$ ]] || return 1

    # Skip outputs that are no longer connected in live_json (safe topology drift).
    if [[ -n $live_json ]] && ! jq -e --arg n "$name" 'any(.[]; .name == $n and .disabled != true)' <<<"$live_json" >/dev/null 2>&1; then
      continue
    fi

    expr="hl.monitor({ output = \"$name\", mode = \"$mode\", position = \"$pos\", scale = $scale, transform = $transform })"
    run_hyprctl eval "$expr" >/dev/null 2>&1 || return 1
  done
  return 0
}

verify_readback_json() {
  local targets_json="$1"
  local live_json="$2"

  jq -e --argjson targets "$targets_json" '
    . as $live
    | all($targets[]; . as $t
        | ($live | map(select(.name == $t.name and .disabled != true and ((.mirrorOf // "none") == "none"))) | .[0]) as $m
        | ($m != null)
        and ($m.width == $t.width)
        and ($m.height == $t.height)
        and (((($m.refreshRate // 0) - ($t.refreshRate // 0)) | fabs) < 1.0)
        and (((($m.scale // 0) - ($t.scale | tonumber)) | fabs) < 0.01)
        and (($m.transform // 0) == ($t.transform // 0))
        and ($m.x == $t.x)
        and ($m.y == $t.y)
      )
  ' <<<"$live_json" >/dev/null 2>&1
}

verify_readback() {
  local targets_json="$1"
  local live_json
  live_json=$(run_hyprctl monitors all -j 2>/dev/null) || return 1
  verify_readback_json "$targets_json" "$live_json"
}

# Bounded settling readback for asynchronous Hyprland/Aquamarine mode commits.
# Uses one overall time budget (capped by deadline_epoch when > 0), preserves
# strict readback predicates, and aborts immediately on command failure, session
# mismatch, or topology changes (missing/disabled target or mirrored output).
# Returns: 0 = verified, 1 = mismatch/settle budget exhausted,
#          2 = authoritative deadline exhausted, 3 = command/session failure,
#          4 = topology change.
verify_readback_settled() {
  local targets_json="$1"
  local budget_ms="${2:-$READBACK_SETTLE_MS}"
  local deadline_epoch="${3:-0}"

  local start_ms end_ms tx_end_ms cur_ms rem_ms rem_s sleep_for live_json
  local attempts=0
  start_ms=$(now_ms)
  end_ms=$(( start_ms + budget_ms ))
  if [[ $deadline_epoch =~ ^[0-9]+$ ]] && (( deadline_epoch > 0 )); then
    tx_end_ms=$(( deadline_epoch * 1000 ))
    (( tx_end_ms < end_ms )) && end_ms=$tx_end_ms
  fi

  while true; do
    if [[ -n ${CAPTURED_HYPR_SIG:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && $CAPTURED_HYPR_SIG != "$HYPRLAND_INSTANCE_SIGNATURE" ]]; then
      return 3
    fi

    cur_ms=$(now_ms)
    if [[ $deadline_epoch =~ ^[0-9]+$ ]] && (( deadline_epoch > 0 && cur_ms >= deadline_epoch * 1000 )); then
      return 2
    fi

    rem_ms=$(( end_ms - cur_ms ))
    if (( attempts > 0 && rem_ms <= 0 )); then
      return 1
    fi

    rem_s=$(( (rem_ms > 0 ? rem_ms : 1000) ))
    rem_s=$(( (rem_s + 999) / 1000 ))
    live_json=$(run_hyprctl_budget "$rem_s" monitors all -j 2>/dev/null) || return 3
    jq -e 'type == "array"' <<<"$live_json" >/dev/null 2>&1 || return 3

    # Distinguish topology drift (disconnected/disabled target or mirrored output)
    # from transient pre-commit state: abort immediately rather than waiting.
    if ! jq -e --argjson targets "$targets_json" '
      . as $live
      | (any($live[]; .disabled != true and ((.mirrorOf // "none") != "none")) | not)
      and all($targets[]; . as $t
        | any($live[]; .name == $t.name and .disabled != true and ((.mirrorOf // "none") == "none"))
      )
    ' <<<"$live_json" >/dev/null 2>&1; then
      return 4
    fi

    if verify_readback_json "$targets_json" "$live_json"; then
      return 0
    fi

    attempts=$(( attempts + 1 ))
    cur_ms=$(now_ms)
    if [[ $deadline_epoch =~ ^[0-9]+$ ]] && (( deadline_epoch > 0 && cur_ms >= deadline_epoch * 1000 )); then
      return 2
    fi
    rem_ms=$(( end_ms - cur_ms ))
    if (( rem_ms <= 0 )); then
      return 1
    fi

    sleep_for=$READBACK_POLL_MS
    (( rem_ms < sleep_for )) && sleep_for=$rem_ms
    sleep_ms "$sleep_for"
  done
}

build_pre_targets_from_live() {
  local live_json="$1"
  jq -c '
    [.[] | select(.disabled != true and ((.mirrorOf // "none") == "none")) | {
      name: .name,
      mode: "\(.width)x\(.height)@\((.refreshRate // 60) * 100 | round / 100)",
      position: "\(.x)x\(.y)",
      scale: (.scale | tostring),
      transform: (.transform // 0),
      width: .width,
      height: .height,
      refreshRate: ((.refreshRate // 60) * 100 | round / 100),
      x: .x,
      y: .y
    }]
  ' <<<"$live_json"
}

restore_settings_backup() {
  local backup_file="$1"
  local existed="$2"
  if [[ $existed == "true" && -f $backup_file ]]; then
    mkdir -p "${SETTINGS_FILE%/*}"
    local tmp
    tmp=$(mktemp "${SETTINGS_FILE}.restore.XXXXXX")
    cp "$backup_file" "$tmp"
    mv "$tmp" "$SETTINGS_FILE"
  elif [[ $existed == "false" && -f $SETTINGS_FILE ]]; then
    rm -f "$SETTINGS_FILE"
  fi
  # Keep GDK_SCALE in sync with the restored monitor settings, matching
  # omarchy-hyprland-monitor-persist's native side effect.
  run_hyprctl eval 'if o.monitor_settings and o.monitor_settings.update_gdk_scale then o.monitor_settings.update_gdk_scale() end' >/dev/null 2>&1 || true
}

# Verify that $SETTINGS_FILE contains exact persisted rows for every target
# keyed by physical monitor identity AND preserves all unrelated monitor lines.
verify_persisted_settings() {
  local expected_json="$1"
  local backup_file="$2"
  local backup_existed="$3"

  [[ -f $SETTINGS_FILE && -s $SETTINGS_FILE ]] || return 1

  local count i id exp_w exp_h exp_rate exp_pos exp_scale exp_transform
  count=$(jq 'length' <<<"$expected_json")
  for (( i = 0; i < count; i++ )); do
    id=$(jq -r ".[$i].identity" <<<"$expected_json")
    exp_w=$(jq -r ".[$i].width" <<<"$expected_json")
    exp_h=$(jq -r ".[$i].height" <<<"$expected_json")
    exp_rate=$(jq -r ".[$i].refreshRate" <<<"$expected_json")
    exp_pos=$(jq -r ".[$i].position" <<<"$expected_json")
    exp_scale=$(jq -r ".[$i].scale" <<<"$expected_json")
    exp_transform=$(jq -r ".[$i].transform" <<<"$expected_json")

    awk -F'\t' -v id="$id" -v ew="$exp_w" -v eh="$exp_h" -v er="$exp_rate" \
        -v ep="$exp_pos" -v es="$exp_scale" -v et="$exp_transform" '
      $NF == id {
        found = 1
        mode = $1; pos = $2; scale = $3; tr = (NF > 4 ? $4 : 0)
        if (pos != ep) exit 1
        if ((scale - es) > 0.001 || (es - scale) > 0.001) exit 1
        if ((tr + 0) != (et + 0)) exit 1
        split(mode, mp, "@")
        split(mp[1], wh, "x")
        if ((wh[1] + 0) != (ew + 0) || (wh[2] + 0) != (eh + 0)) exit 1
        if (mp[2] != "" && ((mp[2] - er) > 0.75 || (er - mp[2]) > 0.75)) exit 1
        ok = 1
      }
      END { exit (found && ok ? 0 : 1) }
    ' "$SETTINGS_FILE" || return 1
  done

  # Verify every unrelated monitor line from pre-existing backup survived intact.
  if [[ $backup_existed == "true" && -f $backup_file ]]; then
    local managed_ids
    managed_ids=$(jq -r '.[].identity' <<<"$expected_json")
    while IFS= read -r line; do
      [[ -z $line ]] && continue
      local line_id="${line##*$'\t'}"
      if ! grep -Fxq "$line_id" <<<"$managed_ids"; then
        grep -Fxq "$line" "$SETTINGS_FILE" || return 1
      fi
    done <"$backup_file"
  fi
  return 0
}

verify_session_match() {
  local state_file="$1"
  local saved_sig
  saved_sig=$(jq -r '.env.hyprlandInstance // ""' "$state_file")
  if [[ -n $saved_sig && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && $saved_sig != "$HYPRLAND_INSTANCE_SIGNATURE" ]]; then
    return 1
  fi
  return 0
}

do_revert_locked() {
  local tx_id="$1"
  local reason="${2:-manual}"
  local tx_dir="$TX_ROOT/$tx_id"
  local state_file="$tx_dir/state.json"

  if [[ ! -f $ACTIVE_FILE ]]; then
    die_json "no-active-tx" "No active transaction to revert"
  fi
  local active_id
  active_id=$(<"$ACTIVE_FILE")
  if [[ $active_id != "$tx_id" ]] || ! dir_safe "$tx_dir" || [[ ! -f $state_file || -L $state_file ]]; then
    die_json "stale-tx" "Transaction $tx_id is stale or inactive"
  fi

  local state_tx_id
  state_tx_id=$(jq -r '.txId // ""' "$state_file" 2>/dev/null || true)
  if [[ $state_tx_id != "$tx_id" ]]; then
    die_json "corrupt-tx" "Transaction state identity mismatch for $tx_id"
  fi

  verify_session_match "$state_file" || die_json "session-mismatch" "Transaction $tx_id belongs to a different Hyprland session"

  local status
  status=$(jq -r '.status // ""' "$state_file")
  if [[ $status != "armed" && $status != "pending_confirm" && $status != "persist_failed" && $status != "expired" && $status != "revert_failed" ]]; then
    die_json "invalid-state" "Transaction $tx_id cannot be reverted from state '$status'"
  fi

  # Verify recovery evidence before attempting restoration (including retries from revert_failed).
  if ! jq -e '(.preTargets | type == "array") and (.preTargets | length > 0)' "$state_file" >/dev/null 2>&1; then
    die_json "missing-recovery-evidence" "Transaction $tx_id is missing pre-transaction monitor targets"
  fi
  local backup_existed
  backup_existed=$(jq -r '.settingsExisted // false' "$state_file")
  if [[ $backup_existed == "true" && ( ! -f $tx_dir/settings.bak || -L $tx_dir/settings.bak ) ]]; then
    die_json "missing-recovery-evidence" "Transaction $tx_id is missing settings backup $tx_dir/settings.bak"
  fi

  # Bind to the captured Hyprland instance environment for recovery.
  CAPTURED_HYPR_SIG=$(jq -r '.env.hyprlandInstance // ""' "$state_file")
  CAPTURED_RUNTIME_DIR=$(jq -r '.env.xdgRuntimeDir // ""' "$state_file")

  local pre_targets live_now revert_ok=1
  pre_targets=$(jq -c '.preTargets' "$state_file")
  live_now=$(run_hyprctl monitors all -j 2>/dev/null || echo "")

  if [[ -z $live_now ]] || ! apply_monitors_json "$pre_targets" "$live_now"; then
    revert_ok=0
  else
    # Verify readback for still-connected pre-targets using bounded settling.
    local connected_pre
    connected_pre=$(jq -c --argjson live "$live_now" '[.[] | select(.name as $n | any($live[]; .name == $n and .disabled != true))]' <<<"$pre_targets")
    if (( $(jq 'length' <<<"$connected_pre") > 0 )) && ! verify_readback_settled "$connected_pre" "$READBACK_SETTLE_MS" 0; then
      revert_ok=0
    fi
  fi

  restore_settings_backup "$tx_dir/settings.bak" "$backup_existed"

  if [[ $reason != "watchdog" ]]; then
    disarm_watchdog "$tx_id"
  fi

  local tmp_state
  tmp_state=$(mktemp "$tx_dir/state.XXXXXX")
  if (( revert_ok == 1 )); then
    jq --arg reason "$reason" '.status = "reverted" | .revertReason = $reason | .revertOk = true' \
      "$state_file" >"$tmp_state"
    mv "$tmp_state" "$state_file"
    rm -f "$ACTIVE_FILE"
    jq -cn --arg txId "$tx_id" --arg reason "$reason" '{ok:true, action:"reverted", txId:$txId, reason:$reason}'
    return 0
  else
    # Failed rollback: preserve recovery evidence & active marker, never report success.
    jq --arg reason "$reason" '.status = "revert_failed" | .revertReason = $reason | .revertOk = false' \
      "$state_file" >"$tmp_state"
    mv "$tmp_state" "$state_file"
    die_json "revert-failed" "Rollback failed for $tx_id; recovery evidence preserved" \
      "bash $tx_dir/display-tx.sh revert $tx_id"
  fi
}

cmd_apply() {
  local payload_json=""
  if [[ ${1:-} == "--json" ]]; then
    payload_json="${2:-}"
    [[ -n $payload_json ]] || die_json "invalid-args" "Missing JSON payload"
  else
    local payload_file="${1:-}"
    [[ -n $payload_file && -f $payload_file ]] || die_json "invalid-args" "Missing transaction payload file"
    payload_json=$(<"$payload_file")
  fi

  local tx_id timeout_sec targets_json
  tx_id=$(jq -r '.txId // ""' <<<"$payload_json" 2>/dev/null || true)
  timeout_sec=$(jq -r '.timeoutSeconds // 15' <<<"$payload_json" 2>/dev/null || echo 15)
  targets_json=$(jq -c '.targets // []' <<<"$payload_json" 2>/dev/null || echo "[]")

  valid_tx_id "$tx_id" || die_json "invalid-tx-id" "Unsafe or missing txId"
  [[ $timeout_sec =~ ^[0-9]+$ ]] && (( timeout_sec >= 5 && timeout_sec <= 60 )) || die_json "invalid-timeout" "Timeout must be 5..60s"
  (( $(jq 'length' <<<"$targets_json") > 0 )) || die_json "empty-targets" "No monitor targets in transaction"

  # Reject Mirror/Single/disabled mutations (Finding #2: delegated to native panel).
  if jq -e 'any(.[]; (.disabled // false) == true or ((.mirror // "") != ""))' <<<"$targets_json" >/dev/null 2>&1; then
    die_json "unsupported-mode-mutation" "Mirror and Single display modes must be changed through native Display settings"
  fi

  # Confirmation persists through Omarchy's identity-keyed helpers, which
  # Omarchy 4.5 does not ship. Without them a confirm could only fail and
  # revert, so refuse before arming the watchdog or touching any monitor.
  if ! command -v omarchy-hyprland-monitor-identity >/dev/null 2>&1 || ! command -v omarchy-hyprland-monitor-persist >/dev/null 2>&1; then
    die_json "persist-unsupported" "This Omarchy version cannot save display changes; use native Display settings"
  fi

  acquire_lock normal

  if [[ -f $ACTIVE_FILE ]]; then
    local existing
    existing=$(<"$ACTIVE_FILE")
    die_json "tx-already-active" "Another display transaction ($existing) is already pending"
  fi

  local tx_dir="$TX_ROOT/$tx_id"
  # Reject reused transaction IDs.
  if [[ -e $tx_dir ]]; then
    die_json "tx-id-reused" "Transaction ID $tx_id was already used"
  fi

  CAPTURED_HYPR_SIG="${HYPRLAND_INSTANCE_SIGNATURE:-}"
  CAPTURED_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}"

  local live_pre pre_targets
  live_pre=$(run_hyprctl monitors all -j 2>/dev/null) || die_json "hyprctl-failed" "Could not read live monitors"

  # Reject if any live monitor is currently mirrored (Finding #2: delegate to native panel).
  if jq -e 'any(.[]; .disabled != true and ((.mirrorOf // "none") != "none"))' <<<"$live_pre" >/dev/null 2>&1; then
    die_json "mirrored-native-handover" "Active mirrored display configuration is managed by native Display settings"
  fi

  pre_targets=$(build_pre_targets_from_live "$live_pre")
  (( $(jq 'length' <<<"$pre_targets") > 0 )) || die_json "no-live-monitors" "No active monitors reported by Hyprland"

  # Verify every target connector exists, is enabled, and its mode is advertised when availableModes is present.
  if ! jq -e --argjson targets "$targets_json" '
    . as $live
    | all($targets[]; . as $t
        | ($live | map(select(.name == $t.name and .disabled != true)) | .[0]) as $m
        | ($m != null)
        and (
          (($m.availableModes // []) | length == 0)
          or any(($m.availableModes // [])[];
               capture("^(?<w>[0-9]+)x(?<h>[0-9]+)@(?<r>[0-9.]+)Hz$") as $cap
               | ($cap.w | tonumber) == $t.width
               and ($cap.h | tonumber) == $t.height
               and (((($cap.r | tonumber) - ($t.refreshRate // 0)) | fabs) < 0.75)
             )
        )
      )
  ' <<<"$live_pre" >/dev/null 2>&1; then
    die_json "invalid-target-or-mode" "Target display is disconnected, disabled, or requested mode is not advertised"
  fi

  # Finding #5: Detect native monitor-watch / clamshell 2s sync_internal_scale conflict.
  # When a laptop internal display is active alongside an external active display,
  # changing the internal display's scale in a temporary unpersisted transaction
  # conflicts with omarchy-hyprland-monitor-clamshell.
  local has_external_live
  has_external_live=$(jq '[.[] | select(.disabled != true and (.name | test("^(eDP|LVDS|DSI)-") | not))] | length' <<<"$live_pre")
  if (( has_external_live > 0 )); then
    if jq -e --argjson pre "$pre_targets" '
      any(.[]; . as $t
        | ($t.name | test("^(eDP|LVDS|DSI)-"))
        and (($pre | map(select(.name == $t.name)) | .[0]) as $p
             | $p != null and (((($p.scale | tonumber) - ($t.scale | tonumber)) | fabs) > 0.001))
      )
    ' <<<"$targets_json" >/dev/null 2>&1; then
      die_json "native-clamshell-conflict" "Changing built-in display scale while docked conflicts with native clamshell sync; use native Display settings"
    fi
  fi

  (umask 077 && mkdir -p "$tx_dir")
  # Preserve a transaction-scoped copy of this helper independent of the installed plugin.
  cp "$SELF" "$tx_dir/display-tx.sh"
  chmod 700 "$tx_dir/display-tx.sh"

  local settings_existed="false"
  if [[ -f $SETTINGS_FILE ]]; then
    cp "$SETTINGS_FILE" "$tx_dir/settings.bak"
    settings_existed="true"
  fi

  local now deadline
  now=$(date +%s)
  deadline=$(( now + timeout_sec ))

  jq -n \
    --arg txId "$tx_id" \
    --arg status "armed" \
    --arg hyprSig "$CAPTURED_HYPR_SIG" \
    --arg runtimeDir "$CAPTURED_RUNTIME_DIR" \
    --argjson timeoutSeconds "$timeout_sec" \
    --argjson deadlineEpoch "$deadline" \
    --argjson settingsExisted "$settings_existed" \
    --argjson preTargets "$pre_targets" \
    --argjson targets "$targets_json" \
    '{
      txId:$txId,
      status:$status,
      timeoutSeconds:$timeoutSeconds,
      deadlineEpoch:$deadlineEpoch,
      settingsExisted:$settingsExisted,
      env:{hyprlandInstance:$hyprSig, xdgRuntimeDir:$runtimeDir},
      preTargets:$preTargets,
      targets:$targets
    }' >"$tx_dir/state.json"

  printf '%s\n' "$tx_id" >"$ACTIVE_FILE"

  # Arm and verify independent wall-clock watchdog BEFORE any live monitor mutation.
  if ! arm_watchdog "$tx_id" "$deadline" "$tx_dir/display-tx.sh"; then
    rm -f "$ACTIVE_FILE"
    rm -rf "$tx_dir"
    die_json "watchdog-arm-failed" "Failed to arm independent rollback watchdog; aborted without mutating displays"
  fi

  # Apply live changes; immediately revert on apply failure, topology drift,
  # readback mismatch, or deadline exhaustion during settling.
  local apply_ok=1 rb_rc=0
  if ! apply_monitors_json "$targets_json" "$live_pre"; then
    apply_ok=0
  else
    verify_readback_settled "$targets_json" "$READBACK_SETTLE_MS" "$deadline" || rb_rc=$?
    if (( rb_rc != 0 )); then
      apply_ok=0
    fi
  fi

  if (( apply_ok == 0 )); then
    local revert_msg=""
    if (( rb_rc == 2 )) || (( $(date +%s) >= deadline )); then
      local tmp_exp
      tmp_exp=$(mktemp "$tx_dir/state.XXXXXX")
      jq '.status = "expired"' "$tx_dir/state.json" >"$tmp_exp"
      mv "$tmp_exp" "$tx_dir/state.json"
      revert_msg=$(do_revert_locked "$tx_id" "expired") || true
      jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
        '{ok:false, code:"tx-expired", message:"Confirmation deadline expired during display apply; reverted displays", txId:$txId, revert:$revert}'
      exit 1
    fi
    revert_msg=$(do_revert_locked "$tx_id" "apply-failed") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"apply-failed-reverted", message:"Live apply or readback verification failed; previous layout restored", txId:$txId, revert:$revert}'
    exit 1
  fi

  # Final authoritative deadline check before advertising pending_confirm.
  if (( $(date +%s) >= deadline )); then
    local tmp_exp revert_msg=""
    tmp_exp=$(mktemp "$tx_dir/state.XXXXXX")
    jq '.status = "expired"' "$tx_dir/state.json" >"$tmp_exp"
    mv "$tmp_exp" "$tx_dir/state.json"
    revert_msg=$(do_revert_locked "$tx_id" "expired") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"tx-expired", message:"Confirmation deadline expired; reverted displays", txId:$txId, revert:$revert}'
    exit 1
  fi

  local tmp_state
  tmp_state=$(mktemp "$tx_dir/state.XXXXXX")
  jq '.status = "pending_confirm"' "$tx_dir/state.json" >"$tmp_state"
  mv "$tmp_state" "$tx_dir/state.json"

  jq -cn --arg txId "$tx_id" --argjson deadlineEpoch "$deadline" --argjson timeoutSeconds "$timeout_sec" \
    '{ok:true, action:"applied", txId:$txId, deadlineEpoch:$deadlineEpoch, timeoutSeconds:$timeoutSeconds}'
}

cmd_confirm() {
  local tx_id="${1:-}"
  valid_tx_id "$tx_id" || die_json "invalid-tx-id" "Unsafe or missing txId"

  acquire_lock normal

  if [[ ! -f $ACTIVE_FILE ]]; then
    die_json "no-active-tx" "No active transaction to confirm"
  fi
  local active_id
  active_id=$(<"$ACTIVE_FILE")
  local tx_dir="$TX_ROOT/$tx_id"
  local state_file="$tx_dir/state.json"
  if [[ $active_id != "$tx_id" || ! -f $state_file ]]; then
    die_json "stale-tx" "Transaction $tx_id is stale or already settled"
  fi

  verify_session_match "$state_file" || die_json "session-mismatch" "Transaction $tx_id belongs to a different Hyprland session"

  local status deadline now
  status=$(jq -r '.status // ""' "$state_file")
  if [[ $status != "pending_confirm" ]]; then
    die_json "invalid-state" "Transaction $tx_id is in state '$status', not pending_confirm"
  fi

  # Authoritative wall-clock deadline check BEFORE persisting.
  deadline=$(jq -r '.deadlineEpoch // 0' "$state_file")
  now=$(date +%s)
  if (( now >= deadline )); then
    local tmp_exp
    tmp_exp=$(mktemp "$tx_dir/state.XXXXXX")
    jq '.status = "expired"' "$state_file" >"$tmp_exp"
    mv "$tmp_exp" "$state_file"
    local revert_msg=""
    revert_msg=$(do_revert_locked "$tx_id" "expired") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"tx-expired", message:"Confirmation deadline expired; reverted displays", txId:$txId, revert:$revert}'
    exit 1
  fi

  CAPTURED_HYPR_SIG=$(jq -r '.env.hyprlandInstance // ""' "$state_file")
  CAPTURED_RUNTIME_DIR=$(jq -r '.env.xdgRuntimeDir // ""' "$state_file")

  local targets_json
  targets_json=$(jq -c '.targets' "$state_file")

  # Verify live topology still matches before persisting.
  if ! verify_readback "$targets_json"; then
    local revert_msg=""
    revert_msg=$(do_revert_locked "$tx_id" "topology-changed") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"topology-changed", message:"Live monitor state drifted before confirmation; reverted", txId:$txId, revert:$revert}'
    exit 1
  fi

  local count i name scale mode pos transform ident persist_failed=0 expired_during_persist=0
  local expected_json="[]"
  count=$(jq 'length' <<<"$targets_json")
  for (( i = 0; i < count; i++ )); do
    if (( $(date +%s) >= deadline )); then
      expired_during_persist=1
      break
    fi

    name=$(jq -r ".[$i].name" <<<"$targets_json")
    scale=$(jq -r ".[$i].scale" <<<"$targets_json")
    mode=$(jq -r ".[$i].mode" <<<"$targets_json")
    pos=$(jq -r ".[$i].position" <<<"$targets_json")
    transform=$(jq -r ".[$i].transform // 0" <<<"$targets_json")

    ident=$(run_cmd "$CMD_TIMEOUT" omarchy-hyprland-monitor-identity "$name" 2>/dev/null | head -n 1 || true)
    if [[ -z $ident ]]; then
      persist_failed=1
      break
    fi

    if ! run_cmd "$CMD_TIMEOUT" omarchy-hyprland-monitor-persist "$name" "$scale" "$mode" "$pos" "$transform" >/dev/null 2>&1; then
      persist_failed=1
      break
    fi

    expected_json=$(jq -c --argjson idx "$i" --arg id "$ident" --argjson t "$targets_json" \
      '. + [($t[$idx] + {identity:$id})]' <<<"$expected_json")
  done

  # Re-check authoritative wall-clock deadline AFTER persistence completes.
  if (( expired_during_persist == 1 || $(date +%s) >= deadline )); then
    local tmp_exp
    tmp_exp=$(mktemp "$tx_dir/state.XXXXXX")
    jq '.status = "expired"' "$state_file" >"$tmp_exp"
    mv "$tmp_exp" "$state_file"
    local revert_msg=""
    revert_msg=$(do_revert_locked "$tx_id" "expired") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"tx-expired", message:"Confirmation deadline expired during persistence; restored previous settings and reverted displays", txId:$txId, revert:$revert}'
    exit 1
  fi

  local backup_existed
  backup_existed=$(jq -r '.settingsExisted // false' "$state_file")

  # Finding #4: Verify persisted values by physical monitor identity and unrelated preservation.
  if (( persist_failed == 0 )) && ! verify_persisted_settings "$expected_json" "$tx_dir/settings.bak" "$backup_existed"; then
    persist_failed=1
  fi

  if (( persist_failed == 1 )); then
    local tmp_state
    tmp_state=$(mktemp "$tx_dir/state.XXXXXX")
    jq '.status = "persist_failed"' "$state_file" >"$tmp_state"
    mv "$tmp_state" "$state_file"
    local revert_msg=""
    revert_msg=$(do_revert_locked "$tx_id" "persist-failed") || true
    jq -cn --arg txId "$tx_id" --arg revert "$revert_msg" \
      '{ok:false, code:"persist-failed-reverted", message:"Persistence verification failed; restored previous settings and reverted displays", txId:$txId, revert:$revert}'
    exit 1
  fi

  # Disarm watchdog ONLY after persistence is verified.
  disarm_watchdog "$tx_id"
  local tmp_state
  tmp_state=$(mktemp "$tx_dir/state.XXXXXX")
  jq '.status = "confirmed"' "$state_file" >"$tmp_state"
  mv "$tmp_state" "$state_file"
  rm -f "$ACTIVE_FILE"

  jq -cn --arg txId "$tx_id" '{ok:true, action:"confirmed", txId:$txId}'
}

cmd_revert() {
  local tx_id="${1:-}"
  local mode="${2:-}"
  valid_tx_id "$tx_id" || die_json "invalid-tx-id" "Unsafe or missing txId"
  local reason="manual"
  [[ $mode == "--watchdog" ]] && reason="watchdog"

  acquire_lock recovery
  do_revert_locked "$tx_id" "$reason"
}

cmd_status() {
  acquire_lock normal
  if [[ ! -f $ACTIVE_FILE ]]; then
    jq -cn '{ok:true, active:false}'
    return 0
  fi
  local active_id
  active_id=$(<"$ACTIVE_FILE")
  local state_file="$TX_ROOT/$active_id/state.json"
  if [[ ! -f $state_file ]]; then
    rm -f "$ACTIVE_FILE"
    jq -cn '{ok:true, active:false}'
    return 0
  fi
  jq -c '{ok:true, active:true, txId:.txId, status:.status, deadlineEpoch:.deadlineEpoch, timeoutSeconds:.timeoutSeconds}' "$state_file"
}

case "${1:-}" in
  apply)
    shift
    cmd_apply "$@"
    ;;
  confirm)
    shift
    cmd_confirm "$@"
    ;;
  revert)
    shift
    cmd_revert "$@"
    ;;
  status)
    shift
    cmd_status "$@"
    ;;
  *)
    die_json "usage" "Usage: display-tx.sh {apply <--json JSON|FILE>|confirm <tx-id>|revert <tx-id> [--watchdog]|status}"
    ;;
esac
