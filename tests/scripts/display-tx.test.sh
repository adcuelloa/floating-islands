#!/usr/bin/env bash
# Isolated failure-injection & regression suite for plugin/scripts/display-tx.sh (CC7.4).
# Covers Hydrogen's CC7.3 findings (#1-#9) exclusively using mocked helpers in /tmp.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TX_SCRIPT="$REPO_ROOT/plugin/scripts/display-tx.sh"

TMP=$(mktemp -d /tmp/fi-display-tx-test.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local got="$1" want="$2" label="$3"
  if [[ $got == "$want" ]]; then
    PASS=$((PASS + 1))
    printf '  PASS  %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf '  FAIL  %s (got=%q want=%q)\n' "$label" "$got" "$want" >&2
  fi
}

setup_env() {
  local case_dir="$TMP/$1"
  rm -rf "$case_dir"
  mkdir -p "$case_dir/bin" "$case_dir/state/omarchy/monitors" "$case_dir/plugin_copy"
  (umask 077 && mkdir -p "$case_dir/tx")
  cp "$TX_SCRIPT" "$case_dir/plugin_copy/display-tx.sh"
  chmod 700 "$case_dir/plugin_copy/display-tx.sh"

  export MOCK_DIR="$case_dir"
  export DISPLAY_TX_DIR="$case_dir/tx"
  export XDG_STATE_HOME="$case_dir/state"
  export XDG_RUNTIME_DIR="$case_dir/runtime"
  mkdir -p "$XDG_RUNTIME_DIR"
  export HYPRLAND_INSTANCE_SIGNATURE="sig-session-A"
  export PATH="$case_dir/bin:/usr/bin:/bin"
  export DISPLAY_TX_WATCHDOG_CMD="$case_dir/bin/mock-watchdog"
  export DISPLAY_TX_CMD_TIMEOUT=2
  export DISPLAY_TX_LOCK_WAIT=2

  cat >"$case_dir/live.json" <<'JSON'
[
  {"id":0,"name":"eDP-1","width":1920,"height":1080,"refreshRate":144.0,"x":0,"y":0,"scale":1.25,"transform":0,"disabled":false,"mirrorOf":"none","availableModes":["1920x1080@144.00Hz","1920x1080@60.00Hz"]},
  {"id":1,"name":"DP-1","width":3840,"height":2160,"refreshRate":60.0,"x":1536,"y":0,"scale":1.5,"transform":0,"disabled":false,"mirrorOf":"none","availableModes":["3840x2160@60.00Hz","2560x1440@60.00Hz","1920x1080@60.00Hz"]}
]
JSON
  # Pre-existing settings include an unrelated monitor (HDMI-A-9) that MUST be preserved.
  printf '1920x1080@144\t0x0\t1.25\t0\tID-eDP-1\n2560x1440@60\t0x0\t1\t0\tID-UNRELATED-9\n' >"$case_dir/state/omarchy/monitors/settings"
  : >"$case_dir/eval.log"
  : >"$case_dir/gdk_scale.log"
  : >"$case_dir/persist.log"
  : >"$case_dir/watchdog.log"

  cat >"$case_dir/bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ -f $MOCK_DIR/hang_hyprctl ]]; then
  # Spawn a descendant that would inherit any unclosed fd and sleep.
  sleep 10 >/dev/null 2>&1 &
  sleep 10
fi
if [[ $1 == "monitors" && $2 == "all" && $3 == "-j" ]]; then
  poll_count=0
  [[ -f $MOCK_DIR/monitor_polls ]] && poll_count=$(<"$MOCK_DIR/monitor_polls")
  poll_count=$((poll_count + 1))
  printf '%s' "$poll_count" >"$MOCK_DIR/monitor_polls"
  if [[ -f $MOCK_DIR/fail_monitors_after ]]; then
    fail_after=$(<"$MOCK_DIR/fail_monitors_after")
    if (( poll_count >= fail_after )); then
      exit 1
    fi
  fi
  if [[ -f $MOCK_DIR/mirror_on_poll ]]; then
    m_poll=$(<"$MOCK_DIR/mirror_on_poll")
    if (( poll_count >= m_poll )); then
      jq 'map(if .name == "DP-1" then .mirrorOf = "eDP-1" else . end)' "$MOCK_DIR/live.json"
      exit 0
    fi
  fi
  if [[ -f $MOCK_DIR/pending_live.json && -f $MOCK_DIR/pending_release_at ]]; then
    rel=$(<"$MOCK_DIR/pending_release_at")
    if (( poll_count >= rel )); then
      mv "$MOCK_DIR/pending_live.json" "$MOCK_DIR/live.json"
      rm -f "$MOCK_DIR/pending_release_at"
    fi
  fi
  cat "$MOCK_DIR/live.json"
  exit 0
fi
if [[ $1 == "eval" ]]; then
  expr="$2"
  if [[ $expr == *"update_gdk_scale"* ]]; then
    printf '%s\n' "$expr" >>"$MOCK_DIR/gdk_scale.log"
    exit 0
  fi
  printf '%s\n' "$expr" >>"$MOCK_DIR/eval.log"
  if [[ -f $MOCK_DIR/fail_eval_on ]]; then
    pat=$(<"$MOCK_DIR/fail_eval_on")
    if [[ $expr == *"$pat"* ]]; then
      exit 1
    fi
  fi
  if [[ -f $MOCK_DIR/never_commit ]]; then
    exit 0
  fi
  name=$(sed -nE 's/.*output = "([^"]+)".*/\1/p' <<<"$expr")
  mode=$(sed -nE 's/.*mode = "([^"]+)".*/\1/p' <<<"$expr")
  pos=$(sed -nE 's/.*position = "([^"]+)".*/\1/p' <<<"$expr")
  scale=$(sed -nE 's/.*scale = ([0-9.]+).*/\1/p' <<<"$expr")
  transform=$(sed -nE 's/.*transform = ([0-7]).*/\1/p' <<<"$expr")
  w="${mode%%x*}"
  rest="${mode#*x}"
  h="${rest%%@*}"
  rate="${rest#*@}"
  x="${pos%%x*}"
  y="${pos#*x}"
  src="$MOCK_DIR/live.json"
  [[ -f $MOCK_DIR/pending_live.json ]] && src="$MOCK_DIR/pending_live.json"
  tmp=$(mktemp "$MOCK_DIR/live.XXXXXX")
  jq --arg n "$name" --argjson w "$w" --argjson h "$h" --argjson r "$rate" \
     --argjson x "$x" --argjson y "$y" --argjson s "$scale" --argjson t "$transform" \
     'map(if .name == $n then .width=$w | .height=$h | .refreshRate=$r | .x=$x | .y=$y | .scale=$s | .transform=$t else . end)' \
     "$src" >"$tmp"
  if [[ -f $MOCK_DIR/delay_polls ]]; then
    delay_n=$(<"$MOCK_DIR/delay_polls")
    cur_p=0
    [[ -f $MOCK_DIR/monitor_polls ]] && cur_p=$(<"$MOCK_DIR/monitor_polls")
    mv "$tmp" "$MOCK_DIR/pending_live.json"
    printf '%s' "$((cur_p + delay_n))" >"$MOCK_DIR/pending_release_at"
  else
    mv "$tmp" "$MOCK_DIR/live.json"
  fi
  exit 0
fi
exit 1
EOF

  cat >"$case_dir/bin/omarchy-hyprland-monitor-identity" <<'EOF'
#!/usr/bin/env bash
printf 'ID-%s\n' "$1"
EOF

  cat >"$case_dir/bin/omarchy-hyprland-monitor-persist" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$MOCK_DIR/persist.log"
if [[ -f $MOCK_DIR/slow_persist_sec ]]; then
  sleep "$(<"$MOCK_DIR/slow_persist_sec")"
fi
if [[ -f $MOCK_DIR/noop_persist ]]; then
  # Simulate silent no-op (exit 0 without writing settings).
  exit 0
fi
if [[ -f $MOCK_DIR/fail_persist_on ]]; then
  pat=$(<"$MOCK_DIR/fail_persist_on")
  if [[ $1 == "$pat" ]]; then
    exit 1
  fi
fi
settings="$XDG_STATE_HOME/omarchy/monitors/settings"
mkdir -p "${settings%/*}"
touch "$settings"
id="ID-$1"
tmp=$(mktemp "$settings.XXXXXX")
awk -F'\t' -v OFS='\t' -v id="$id" -v mode="$3" -v pos="$4" -v scale="$2" -v tr="$5" '
  $NF == id { next }
  { print }
  END { print mode, pos, scale, tr, id }
' "$settings" >"$tmp"
mv "$tmp" "$settings"
EOF

  cat >"$case_dir/bin/mock-watchdog" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$MOCK_DIR/watchdog.log"
if [[ $1 == "arm" && -f $MOCK_DIR/fail_watchdog ]]; then
  exit 1
fi
exit 0
EOF

  chmod +x "$case_dir/bin/hyprctl" "$case_dir/bin/omarchy-hyprland-monitor-identity" \
    "$case_dir/bin/omarchy-hyprland-monitor-persist" "$case_dir/bin/mock-watchdog"
}

PAYLOAD_EXTERNAL='{"txId":"tx-case-1","timeoutSeconds":15,"targets":[{"name":"eDP-1","mode":"1920x1080@144","position":"0x0","scale":"1.25","transform":0,"changed":false,"width":1920,"height":1080,"refreshRate":144,"x":0,"y":0},{"name":"DP-1","mode":"2560x1440@60","position":"1536x0","scale":"1.6","transform":1,"changed":true,"width":2560,"height":1440,"refreshRate":60,"x":1536,"y":0}]}'

echo "=== 1. Successful apply + identity-verified confirm + unrelated line preserved (and initially absent file) ==="
setup_env case1
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "apply succeeds"
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "confirm succeeds with physical-identity verification"
assert_eq "$(grep -c 'ID-UNRELATED-9' "$XDG_STATE_HOME/omarchy/monitors/settings")" "1" "unrelated monitor line preserved"

# Also test initially absent settings file:
setup_env case1b
rm -f "$XDG_STATE_HOME/omarchy/monitors/settings"
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "confirm succeeds when settings file was initially absent"

echo "=== 2. Recovery helper removal/replacement -> transaction-scoped helper still rolls back ==="
setup_env case2
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
rm -rf "$MOCK_DIR/plugin_copy"
tx_helper=$(awk '$1 == "arm" { print $4 }' "$MOCK_DIR/watchdog.log")
out=$(bash "$tx_helper" revert tx-case-1 --watchdog)
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "transaction-scoped recovery helper succeeds after plugin removal"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "DP-1 scale restored"

echo "=== 3. Persistence silent no-op (exit 0 without writing) caught and reverted ==="
setup_env case3
pre_settings=$(<"$XDG_STATE_HOME/omarchy/monitors/settings")
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
touch "$MOCK_DIR/noop_persist"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
rc=$?
set -e
assert_eq "$rc" "1" "silent no-op persist fails confirm"
assert_eq "$(jq -r '.code' <<<"$out")" "persist-failed-reverted" "reports persist-failed-reverted"
assert_eq "$(<"$XDG_STATE_HOME/omarchy/monitors/settings")" "$pre_settings" "settings file unchanged"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "live display reverted on no-op persist"

echo "=== 4. Hung helper & descendant lock fd closure (timeout bounds hang, recovery unblocked) ==="
setup_env case4
touch "$MOCK_DIR/hang_hyprctl"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "hung hyprctl bounded by timeout"
assert_eq "$(jq -r '.code' <<<"$out")" "hyprctl-failed" "reports hyprctl-failed cleanly"
rm -f "$MOCK_DIR/hang_hyprctl"
# Verify lock is NOT held by any descendant sleeper!
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" status)
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "status acquires lock immediately (descendant did not inherit lock fd)"

echo "=== 5. Expired confirmation rejected and reverted ==="
setup_env case5
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
# Backdate deadlineEpoch to simulate wall-clock expiry before confirm.
tmp_s=$(mktemp "$DISPLAY_TX_DIR/tx-case-1/s.XXXXXX")
jq '.deadlineEpoch = 1000' "$DISPLAY_TX_DIR/tx-case-1/state.json" >"$tmp_s"
mv "$tmp_s" "$DISPLAY_TX_DIR/tx-case-1/state.json"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
rc=$?
set -e
assert_eq "$rc" "1" "expired confirmation rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "tx-expired" "reports tx-expired"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "expired confirm triggers live revert"

echo "=== 6. Native monitor-watch / clamshell docked internal scale conflict rejected ==="
setup_env case6
PAYLOAD_DOCKED_INTERNAL='{"txId":"tx-docked-1","timeoutSeconds":15,"targets":[{"name":"eDP-1","mode":"1920x1080@144","position":"0x0","scale":"1.6","transform":0,"changed":true,"width":1920,"height":1080,"refreshRate":144,"x":0,"y":0},{"name":"DP-1","mode":"3840x2160@60","position":"1200x0","scale":"1.5","transform":0,"changed":true,"width":3840,"height":2160,"refreshRate":60,"x":1200,"y":0}]}'
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_DOCKED_INTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "docked internal scale conflict rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "native-clamshell-conflict" "reports native-clamshell-conflict"
assert_eq "$(wc -l <"$MOCK_DIR/eval.log")" "0" "zero hyprctl eval calls on clamshell conflict"

echo "=== 7. Unsupported Mirror/Single mutations & unadvertised modes rejected ==="
setup_env case7
PAYLOAD_MIRROR='{"txId":"tx-mirror-1","timeoutSeconds":15,"targets":[{"name":"DP-1","mirror":"eDP-1","disabled":false}]}'
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_MIRROR")
rc=$?
set -e
assert_eq "$rc" "1" "mirror mutation rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "unsupported-mode-mutation" "reports unsupported-mode-mutation"

PAYLOAD_BADMODE='{"txId":"tx-badmode-1","timeoutSeconds":15,"targets":[{"name":"DP-1","mode":"1366x768@60","position":"1536x0","scale":"1","transform":0,"changed":true,"width":1366,"height":768,"refreshRate":60,"x":1536,"y":0}]}'
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_BADMODE")
rc=$?
set -e
assert_eq "$rc" "1" "unadvertised mode rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "invalid-target-or-mode" "reports invalid-target-or-mode"

echo "=== 8. Session mismatch, reused txId, and unsafe symlink storage rejected ==="
setup_env case8
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
set +e
out=$(HYPRLAND_INSTANCE_SIGNATURE="sig-session-OTHER" bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
rc=$?
set -e
assert_eq "$rc" "1" "cross-session confirm rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "session-mismatch" "reports session-mismatch"
bash "$MOCK_DIR/plugin_copy/display-tx.sh" revert tx-case-1 >/dev/null
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "reused txId rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "tx-id-reused" "reports tx-id-reused"

ln -s "$DISPLAY_TX_DIR" "$MOCK_DIR/tx-link"
set +e
out=$(DISPLAY_TX_DIR="$MOCK_DIR/tx-link" bash "$MOCK_DIR/plugin_copy/display-tx.sh" status)
rc=$?
set -e
assert_eq "$rc" "1" "symlink tx root rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "unsafe-storage" "reports unsafe-storage"

echo "=== 9. Failed rollback preserves evidence, supports safe retry via emitted command, and unblocks subsequent tx ==="
setup_env case9
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
printf 'DP-1' >"$MOCK_DIR/fail_eval_on"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" revert tx-case-1 --watchdog)
rc=$?
set -e
assert_eq "$rc" "1" "failed rollback exits non-zero"
assert_eq "$(jq -r '.ok' <<<"$out")" "false" "failed rollback reports ok:false"
assert_eq "$(jq -r '.code' <<<"$out")" "revert-failed" "reports revert-failed"
assert_eq "$(test -f "$DISPLAY_TX_DIR/tx-case-1/state.json" && echo yes || echo no)" "yes" "recovery evidence preserved"
assert_eq "$(test -f "$DISPLAY_TX_DIR/tx-case-1/display-tx.sh" && echo yes || echo no)" "yes" "recovery helper preserved"

# Cross-session retry from revert_failed must be rejected while preserving evidence.
set +e
bad_retry=$(HYPRLAND_INSTANCE_SIGNATURE="sig-session-OTHER" bash "$DISPLAY_TX_DIR/tx-case-1/display-tx.sh" revert tx-case-1)
bad_rc=$?
set -e
assert_eq "$bad_rc" "1" "cross-session retry from revert_failed rejected"
assert_eq "$(jq -r '.code' <<<"$bad_retry")" "session-mismatch" "cross-session retry reports session-mismatch"
assert_eq "$(test -f "$DISPLAY_TX_DIR/active" && echo yes || echo no)" "yes" "active marker preserved after rejected retry"

# Restore helper availability and execute the exact emitted recovery command.
rm -f "$MOCK_DIR/fail_eval_on"
: >"$MOCK_DIR/gdk_scale.log"
recovery_cmd=$(jq -r '.recovery // ""' <<<"$out")
assert_eq "$([[ -n $recovery_cmd ]] && echo yes || echo no)" "yes" "failed rollback emits recovery command"
read -r -a recovery_argv <<<"$recovery_cmd"
retry_out=$("${recovery_argv[@]}")
assert_eq "$(jq -r '.ok' <<<"$retry_out")" "true" "emitted recovery command succeeds from revert_failed"
assert_eq "$(jq -r '.action' <<<"$retry_out")" "reverted" "emitted recovery command reports reverted"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "DP-1 scale restored on retry"
assert_eq "$(test -f "$DISPLAY_TX_DIR/active" && echo yes || echo no)" "no" "active marker cleared without manual deletion"
assert_eq "$(test -s "$MOCK_DIR/gdk_scale.log" && echo yes || echo no)" "yes" "GDK_SCALE refreshed on settings restore"

# Subsequent transaction with a new txId succeeds cleanly after verified recovery.
PAYLOAD_NEXT=$(jq -c '.txId = "tx-case-9-next"' <<<"$PAYLOAD_EXTERNAL")
next_out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_NEXT")
assert_eq "$(jq -r '.ok' <<<"$next_out")" "true" "subsequent transaction permitted after successful recovery"

echo "=== 10. Watchdog arming failure aborts cleanly without mutating displays ==="
setup_env case10
touch "$MOCK_DIR/fail_watchdog"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "watchdog arm failure exits non-zero"
assert_eq "$(jq -r '.code' <<<"$out")" "watchdog-arm-failed" "reports watchdog-arm-failed"
assert_eq "$(wc -l <"$MOCK_DIR/eval.log")" "0" "zero hyprctl eval calls on watchdog arm failure"
assert_eq "$(test -f "$DISPLAY_TX_DIR/active" && echo yes || echo no)" "no" "no active marker left after watchdog arm failure"
assert_eq "$(test -e "$DISPLAY_TX_DIR/tx-case-1" && echo yes || echo no)" "no" "transaction dir cleaned up on watchdog arm failure"

echo "=== 11. Disabled-output mutation and existing mirrored-topology rejected ==="
setup_env case11
PAYLOAD_DISABLED='{"txId":"tx-disabled-1","timeoutSeconds":15,"targets":[{"name":"eDP-1","disabled":true}]}'
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_DISABLED")
rc=$?
set -e
assert_eq "$rc" "1" "disabled-output mutation rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "unsupported-mode-mutation" "disabled-output reports unsupported-mode-mutation"
assert_eq "$(wc -l <"$MOCK_DIR/eval.log")" "0" "zero hyprctl eval calls on disabled-output rejection"

# Inject an existing live mirrored topology.
tmp_live=$(mktemp "$MOCK_DIR/live.XXXXXX")
jq 'map(if .name == "DP-1" then .mirrorOf = "eDP-1" else . end)' "$MOCK_DIR/live.json" >"$tmp_live"
mv "$tmp_live" "$MOCK_DIR/live.json"
set +e
out=$(bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "existing mirrored topology rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "mirrored-native-handover" "mirrored topology reports mirrored-native-handover"
assert_eq "$(wc -l <"$MOCK_DIR/eval.log")" "0" "zero hyprctl eval calls on mirrored-topology rejection"

echo "=== 12. Confirmation near deadline with slow persistence completing beyond expiry reverts cleanly ==="
setup_env case12
pre_settings=$(<"$XDG_STATE_HOME/omarchy/monitors/settings")
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
# Set deadline 1s from now and make persistence sleep 2s so it crosses deadlineEpoch.
near_deadline=$(( $(date +%s) + 1 ))
tmp_s=$(mktemp "$DISPLAY_TX_DIR/tx-case-1/s.XXXXXX")
jq --argjson dl "$near_deadline" '.deadlineEpoch = $dl' "$DISPLAY_TX_DIR/tx-case-1/state.json" >"$tmp_s"
mv "$tmp_s" "$DISPLAY_TX_DIR/tx-case-1/state.json"
printf '2' >"$MOCK_DIR/slow_persist_sec"
: >"$MOCK_DIR/gdk_scale.log"
set +e
out=$(DISPLAY_TX_CMD_TIMEOUT=5 bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1)
rc=$?
set -e
assert_eq "$rc" "1" "slow persistence past deadline fails confirm"
assert_eq "$(jq -r '.code' <<<"$out")" "tx-expired" "slow persistence past deadline reports tx-expired"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "live display reverted after late persistence"
assert_eq "$(<"$XDG_STATE_HOME/omarchy/monitors/settings")" "$pre_settings" "settings backup restored after late persistence"
assert_eq "$(test -s "$MOCK_DIR/gdk_scale.log" && echo yes || echo no)" "yes" "GDK_SCALE refreshed after late-persistence rollback"

echo "=== 13. Recovery lock contention: unrelated/stale PID spared, verified hung display-tx.sh terminated ==="
setup_env case13a
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
# Spawn an unrelated process whose argv even contains "display-tx.sh" as a dummy argument,
# and hold tx.lock from a separate subshell to simulate PID reuse / stale owner record.
bash -c 'sleep 30' display-tx.sh &
unrelated_pid=$!
(
  exec 9>"$DISPLAY_TX_DIR/tx.lock"
  flock 9
  sleep 10
) &
locker_pid=$!
sleep 0.2
# Write a stale/mismatched owner record pointing at unrelated_pid.
printf '%s\t%s\t%s\t%s\n' "$unrelated_pid" "1" "$(id -u)" "$MOCK_DIR/plugin_copy/display-tx.sh" >"$DISPLAY_TX_DIR/tx.lock.pid"
set +e
out=$(DISPLAY_TX_LOCK_WAIT=1 bash "$DISPLAY_TX_DIR/tx-case-1/display-tx.sh" revert tx-case-1 --watchdog)
rc=$?
set -e
unrelated_alive="no"
kill -0 "$unrelated_pid" 2>/dev/null && unrelated_alive="yes"
kill "$unrelated_pid" "$locker_pid" 2>/dev/null || true
wait "$unrelated_pid" "$locker_pid" 2>/dev/null || true
assert_eq "$rc" "1" "recovery refuses to proceed unlocked on unverified lock holder"
assert_eq "$(jq -r '.code' <<<"$out")" "lock-busy" "unverified lock holder reports lock-busy"
assert_eq "$unrelated_alive" "yes" "unrelated/PID-reused process is NOT killed"

setup_env case13b
bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL" >/dev/null
printf '10' >"$MOCK_DIR/slow_persist_sec"
# Start a genuine hung display-tx.sh confirm holding tx.lock.
DISPLAY_TX_CMD_TIMEOUT=15 bash "$MOCK_DIR/plugin_copy/display-tx.sh" confirm tx-case-1 >/dev/null 2>&1 &
hung_pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if [[ -f $DISPLAY_TX_DIR/tx.lock.pid ]] && grep -q "^${hung_pid}"$'\t' "$DISPLAY_TX_DIR/tx.lock.pid"; then
    break
  fi
  sleep 0.1
done
rm -f "$MOCK_DIR/slow_persist_sec"
rec_out=$(DISPLAY_TX_LOCK_WAIT=1 bash "$DISPLAY_TX_DIR/tx-case-1/display-tx.sh" revert tx-case-1 --watchdog)
wait "$hung_pid" 2>/dev/null || true
assert_eq "$(jq -r '.ok' <<<"$rec_out")" "true" "watchdog recovery terminates verified hung holder and reverts"
assert_eq "$(jq -r '.[] | select(.name=="DP-1") | .scale' "$MOCK_DIR/live.json")" "1.5" "DP-1 restored after verified lock takeover"

echo "=== 14. CC7.9 async readback settling: delayed apply + delayed rollback ==="
setup_env case14a
PAYLOAD_EDP_60='{"txId":"tx-case-14a","timeoutSeconds":15,"targets":[{"name":"eDP-1","mode":"1920x1080@60","position":"0x0","scale":"1.25","transform":0,"changed":true,"width":1920,"height":1080,"refreshRate":60,"x":0,"y":0}]}'
printf '3' >"$MOCK_DIR/delay_polls"
out=$(DISPLAY_TX_READBACK_SETTLE_MS=1500 DISPLAY_TX_READBACK_POLL_MS=40 bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EDP_60")
assert_eq "$(jq -r '.ok' <<<"$out")" "true" "delayed async apply succeeds once compositor settles"
assert_eq "$(jq -r '.[] | select(.name=="eDP-1") | .refreshRate' "$MOCK_DIR/live.json")" "60" "eDP-1 settled at 60Hz"
# Delayed rollback also settles cleanly.
printf '3' >"$MOCK_DIR/delay_polls"
rev=$(DISPLAY_TX_READBACK_SETTLE_MS=1500 DISPLAY_TX_READBACK_POLL_MS=40 bash "$MOCK_DIR/plugin_copy/display-tx.sh" revert tx-case-14a)
assert_eq "$(jq -r '.ok' <<<"$rev")" "true" "delayed async rollback succeeds once compositor settles"
assert_eq "$(jq -r '.[] | select(.name=="eDP-1") | .refreshRate' "$MOCK_DIR/live.json")" "144" "eDP-1 restored to 144Hz"

echo "=== 15. CC7.9 permanent readback mismatch fails within bounded budget and reverts ==="
setup_env case15
: >"$MOCK_DIR/never_commit"
t0=$(date +%s%3N)
set +e
out=$(DISPLAY_TX_READBACK_SETTLE_MS=350 DISPLAY_TX_READBACK_POLL_MS=40 bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EDP_60")
rc=$?
set -e
t1=$(date +%s%3N)
elapsed=$((t1 - t0))
assert_eq "$rc" "1" "permanent mismatch fails"
assert_eq "$(jq -r '.code' <<<"$out")" "apply-failed-reverted" "permanent mismatch reverts cleanly"
assert_eq "$(( elapsed < 2000 ))" "1" "permanent mismatch respects bounded overall time budget"

echo "=== 16. CC7.9 command failure & topology change abort settling immediately ==="
setup_env case16a
printf '2' >"$MOCK_DIR/fail_monitors_after"
set +e
out=$(DISPLAY_TX_READBACK_SETTLE_MS=2000 DISPLAY_TX_READBACK_POLL_MS=50 bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EDP_60")
rc=$?
set -e
assert_eq "$rc" "1" "hyprctl failure during settling aborts"
assert_eq "$(jq -r '.code' <<<"$out")" "apply-failed-reverted" "command failure triggers revert path"
assert_eq "$(cat "$MOCK_DIR/monitor_polls")" "3" "command failure does not spin out settle loop (1 pre + 1 failed readback + 1 revert pre)"

setup_env case16b
printf '2' >"$MOCK_DIR/mirror_on_poll"
t0=$(date +%s%3N)
set +e
out=$(DISPLAY_TX_READBACK_SETTLE_MS=2000 DISPLAY_TX_READBACK_POLL_MS=50 bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EDP_60")
rc=$?
set -e
t1=$(date +%s%3N)
assert_eq "$rc" "1" "topology mirror drift during settling aborts immediately"
assert_eq "$(( (t1 - t0) < 1200 ))" "1" "topology drift does not wait out 2000ms settle budget"

echo "=== 17. CC7.9 deadline exhaustion during settling never extends deadline ==="
setup_env case17
: >"$MOCK_DIR/never_commit"
PAYLOAD_SHORT='{"txId":"tx-case-17","timeoutSeconds":5,"targets":[{"name":"eDP-1","mode":"1920x1080@60","position":"0x0","scale":"1.25","transform":0,"changed":true,"width":1920,"height":1080,"refreshRate":60,"x":0,"y":0}]}'
# Settle budget (7000ms) exceeds 5s watchdog deadline: must abort at authoritative 5s deadline as tx-expired.
set +e
out=$(DISPLAY_TX_READBACK_SETTLE_MS=7000 DISPLAY_TX_READBACK_POLL_MS=100 bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_SHORT")
rc=$?
set -e
assert_eq "$rc" "1" "deadline exhaustion during settling aborts"
assert_eq "$(jq -r '.code' <<<"$out")" "tx-expired" "deadline exhaustion reports tx-expired without extending deadline"
assert_eq "$(jq -r '.revertReason' "$DISPLAY_TX_DIR/tx-case-17/state.json")" "expired" "state records expired revertReason"

echo "=== 18. Without Omarchy's persist helpers (4.5) apply refuses before mutating ==="
setup_env case18
rm -f "$MOCK_DIR/bin/omarchy-hyprland-monitor-identity" "$MOCK_DIR/bin/omarchy-hyprland-monitor-persist"
# Hide a host's own helpers too: every /usr/bin tool except those two.
mkdir -p "$MOCK_DIR/sysbin"
find /usr/bin -mindepth 1 -maxdepth 1 ! -name omarchy-hyprland-monitor-identity ! -name omarchy-hyprland-monitor-persist \
  -exec ln -s {} "$MOCK_DIR/sysbin/" \;
set +e
out=$(PATH="$MOCK_DIR/bin:$MOCK_DIR/sysbin" bash "$MOCK_DIR/plugin_copy/display-tx.sh" apply --json "$PAYLOAD_EXTERNAL")
rc=$?
set -e
assert_eq "$rc" "1" "apply without persist helpers rejected"
assert_eq "$(jq -r '.code' <<<"$out")" "persist-unsupported" "reports persist-unsupported"
assert_eq "$(wc -l <"$MOCK_DIR/eval.log")" "0" "zero hyprctl eval calls without persist helpers"
assert_eq "$(wc -l <"$MOCK_DIR/watchdog.log")" "0" "no watchdog armed without persist helpers"
assert_eq "$(ls -A "$DISPLAY_TX_DIR")" "" "no lock, active marker or transaction state written without persist helpers"

echo "=== Summary: $PASS passed, $FAIL failed ==="
(( FAIL == 0 ))
