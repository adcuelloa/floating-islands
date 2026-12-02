#!/usr/bin/env bash
# Proves the contract check is neither blind nor brittle: against a copy of
# the installed Omarchy tree it must fail when a symbol this bar uses
# disappears, and pass when upstream changes something it does not use.
# A removal case names the row it expects: that row, and only that row, must
# fail, so one symbol cannot hide behind another on a shared line.
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OMARCHY=${OMARCHY_PATH:-/usr/share/omarchy}
work=$(mktemp -d /tmp/islands-contract.XXXXXX)
trap 'rm -rf "$work"' EXIT

QS=${QUICKSHELL_QML_DIR:-/usr/lib/qt6/qml/Quickshell}

fresh_copy() {
  rm -rf "$work/omarchy" "$work/qs"
  mkdir -p "$work/omarchy/default"
  cp -R "$OMARCHY/shell" "$OMARCHY/bin" "$work/omarchy/"
  cp -R "$OMARCHY/default/hypr" "$work/omarchy/default/"
  # The native menu (contract rows for the Setup › Security route).
  if [[ -d $OMARCHY/default/omarchy ]]; then cp -R "$OMARCHY/default/omarchy" "$work/omarchy/default/"; fi
  cp -R "$QS" "$work/qs"
}

# check_copy [flags...]
check_copy() {
  OMARCHY_PATH="$work/omarchy" QUICKSHELL_QML_DIR="$work/qs" "$here/check-contract.sh" --quiet "$@" >"$work/out" 2>&1
}

failed=0
report() { echo "FAIL $1"; sed 's/^/     /' "$work/out" | head -6; failed=$((failed + 1)); }

# expect pass <name>
# expect fail <name> [<text of the one FAIL line expected>]
expect() {
  local outcome=$1 name=$2 row=${3:-}
  if [[ $outcome == pass ]]; then
    check_copy && echo "ok   $name" || report "$name"
  elif check_copy || ! grep -q '^FAIL' "$work/out"; then
    report "$name"
  elif [[ -n $row ]] && { [[ $(grep -c '^FAIL' "$work/out") != 1 ]] || ! grep '^FAIL' "$work/out" | grep -qF -- "$row"; }; then
    report "$name (expected exactly: $row)"
  else
    echo "ok   $name ($(grep -c '^FAIL' "$work/out") reported)"
  fi
}

# drop <file under the copy> <fixed text>: deletes every line containing it
drop() { grep -vF -- "$2" "$work/$1" >"$work/drop.tmp"; cp "$work/drop.tmp" "$work/$1"; }

# Newer-upstream capabilities (F+ rows): the copy is made to lack, or to
# carry, each one, so a case means the same on a baseline (4.5) and a newer
# (4.6) host. Helper files are removed before they are written: the copy's
# bin/ entries may be symlinks into /usr/bin.
cap_absent() {
  drop omarchy/shell/plugins/bar/widgets/Indicators.qml "readonly property real alongStart:"
  drop omarchy/shell/plugins/bar/widgets/Indicators.qml 'objectName: "hiddenBlockZone"'
  rm -f "$work/omarchy/bin/omarchy-hyprland-monitor-persist" "$work/omarchy/bin/omarchy-hyprland-monitor-identity"
}
cap_present() {
  cap_absent
  printf '%s\n' '    objectName: "hiddenBlockZone"' "    readonly property real alongStart: root.fixedAtStart ? 0 : -reach" >>"$work/omarchy/shell/plugins/bar/widgets/Indicators.qml"
  printf '#!/bin/bash\nomarchy-hyprland-monitor-identity "$1"\n' >"$work/omarchy/bin/omarchy-hyprland-monitor-persist"
  printf '#!/bin/bash\nprintf '"'"'%%s\\n'"'"' "${identity//[$'"'"'\\t\\n'"'"']/ }"\n' >"$work/omarchy/bin/omarchy-hyprland-monitor-identity"
}

fresh_copy
expect pass "an unchanged copy passes"

echo "// an unrelated upstream edit" >>"$work/omarchy/shell/shell.qml"
sed -i 's/Status bar with widgets/A different description/' "$work/omarchy/shell/plugins/bar/manifest.json"
echo "unrelated" >>"$work/omarchy/shell/README.md"
expect pass "unrelated upstream changes still pass"

fresh_copy
sed -i 's/bar.barSizeFor(screenName)/bar.size(screenName)/' "$work/omarchy/shell/plugins/notifications/Delivery.js"
expect fail "toasts no longer asking barSizeFor is caught"

fresh_copy
sed -i 's/function duration(ms) {/function animationTime(ms) {/' "$work/omarchy/shell/Commons/Style.qml"
expect fail "a renamed Style.duration is caught"

fresh_copy
sed -i 's/commit "$NORMALIZE | del(.bar.id)"/commit "$NORMALIZE | .bar.id = \\"omarchy.bar\\""/' "$work/omarchy/bin/omarchy-bar"
expect fail "a changed 'omarchy bar reset' is caught"

fresh_copy
sed -i 's/if ("barConfig" in target) target.barConfig = shell.barConfigFor(manifest)//' "$work/omarchy/shell/shell.qml"
expect fail "a bar no longer receiving barConfig is caught"

fresh_copy
sed -i 's/^PluginBarApi 1.0 PluginBarApi.qml$//' "$work/omarchy/shell/Ui/qmldir"
expect fail "PluginBarApi leaving qs.Ui is caught"

# --- one symbol per row: each removal fails its own row only
fresh_copy
drop omarchy/shell/Ui/PluginBarApi.qml "property var _setCenterHoverRevealSuppressed: null"
expect fail "facade callback _setCenterHoverRevealSuppressed removed alone" "facade callback _setCenterHoverRevealSuppressed"

fresh_copy
drop omarchy/shell/Ui/PluginBarApi.qml "property var _showTooltip: null"
expect fail "facade callback _showTooltip removed alone" "facade callback _showTooltip"

fresh_copy
sed -i 's/action === "playPause"/action === "toggle"/' "$work/omarchy/shell/plugins/services/media/Service.qml"
expect fail "media action playPause renamed alone" "media action playPause"

fresh_copy
drop omarchy/shell/Ui/KeyboardPanel.qml "property Item focusTarget"
expect fail "KeyboardPanel.focusTarget removed alone" "KeyboardPanel.focusTarget"

fresh_copy
sed -i 's/function fittedContentHeight(/function fitHeight(/' "$work/omarchy/shell/Ui/KeyboardPanel.qml"
expect fail "KeyboardPanel.fittedContentHeight renamed alone" "KeyboardPanel.fittedContentHeight"

fresh_copy
sed -i -E 's/^([[:blank:]]{0,2})property color muted:/\1property color subdued:/' "$work/omarchy/shell/Commons/Color.qml"
expect fail "root Color.muted renamed (nested groups keep theirs)" "Color.muted palette role"

fresh_copy
sed -i 's/property color border: root.pick("tooltip.border"/property color outline: root.pick("tooltip.border"/; s/property color border: root.composed("tooltip.border"/property color outline: root.composed("tooltip.border"/' "$work/omarchy/shell/Commons/Color.qml"
expect fail "Color.tooltip.border renamed alone" "Color.tooltip.border"

fresh_copy
drop omarchy/shell/Commons/Color.qml 'property color background: root.composed("popups.background"'
expect fail "Color.popups.background removed alone" "Color.popups.background"

fresh_copy
sed -i 's/name: "keyboardFocus"/name: "focusPolicy"/' "$work/qs/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes"
expect fail "Quickshell WlrLayershell.keyboardFocus renamed alone" "WlrLayershell.keyboardFocus"

# --- first-party tagging: the semantic rule, not the spelling
fresh_copy
sed -i 's/manifest.__isFirstParty = (currentKind === "firstparty")/manifest.__isFirstParty = (kind === "firstparty")/' "$work/omarchy/shell/services/PluginRegistry.qml"
expect pass "first-party flag from the scan under a renamed local still passes"

fresh_copy
sed -i 's/manifest.__isFirstParty = (currentKind === "firstparty")/manifest.__isFirstParty = (manifest.firstParty === true)/' "$work/omarchy/shell/services/PluginRegistry.qml"
expect fail "first-party flag taken from the plugin's own manifest is caught" "firstParty comes from the scan"

# --- conditional rows: strict by default, WARN only with --advisory
fresh_copy
cap_present
drop omarchy/shell/services/PluginFirstPartyServiceApi.qml "property bool stayAwake: false"
expect fail "an opt-in Control Center symbol fails the default (strict) check" "Stay awake state"
if check_copy --advisory && grep -q '^WARN .*(conditional) Stay awake state' "$work/out" && grep -q ', 1 conditional warnings$' "$work/out"; then
  echo "ok   --advisory reports it as a conditional WARN and exits 0"
else report "--advisory reports it as a conditional WARN and exits 0"; fi

fresh_copy
drop omarchy/shell/Ui/PluginBarApi.qml "property var _setCenterHoverRevealSuppressed: null"
if ! check_copy --advisory && grep -q '^FAIL .*_setCenterHoverRevealSuppressed' "$work/out"; then
  echo "ok   --advisory still fails a required row"
else report "--advisory still fails a required row"; fi

# --- newer-upstream capability rows (F+): ABSENT by default, required by --capabilities
fresh_copy
cap_absent
if check_copy && [[ $(grep -c '^ABSENT ' "$work/out") == 3 ]] && grep -q ', 3 newer-upstream capabilities absent$' "$work/out"; then
  echo "ok   missing newer-upstream capabilities are reported ABSENT, not failed"
else report "missing newer-upstream capabilities are reported ABSENT, not failed"; fi
if ! check_copy --capabilities && [[ $(grep -c '^FAIL ' "$work/out") == 3 ]]; then
  echo "ok   --capabilities requires every newer-upstream capability"
else report "--capabilities requires every newer-upstream capability"; fi

fresh_copy
cap_present
if check_copy --capabilities && grep -q '^contract capabilities: 3 passed, 0 failed$' "$work/out"; then
  echo "ok   --capabilities passes a tree that carries them"
else report "--capabilities passes a tree that carries them"; fi
expect pass "a tree that carries them passes the default check"

fresh_copy
cap_present
sed -i 's/omarchy-hyprland-monitor-identity "\$1"/omarchy-hyprland-monitor-name "$1"/' "$work/omarchy/bin/omarchy-hyprland-monitor-persist"
if ! check_copy --capabilities && [[ $(grep -c '^FAIL ' "$work/out") == 1 ]] && grep -q '^FAIL \[ccdisplays\] (newer-upstream capability present but incompatible) native physical-identity persistence' "$work/out"; then
  echo "ok   --capabilities catches an incompatible change to a present capability"
else report "--capabilities catches an incompatible change to a present capability"; fi

# Presence is decided apart from compatibility: a capability that is there
# but no longer matches is a break in every mode, never ABSENT.
fresh_copy
cap_absent
printf '#!/bin/bash\nomarchy-hyprland-monitor-name "$1"\n' >"$work/omarchy/bin/omarchy-hyprland-monitor-persist"
expect fail "a present but incompatible persist helper fails the default check (the others stay ABSENT)" "native physical-identity persistence"
if [[ $(grep -c '^ABSENT ' "$work/out") == 2 ]]; then
  echo "ok   the capabilities that are really missing are still ABSENT beside it"
else report "the capabilities that are really missing are still ABSENT beside it"; fi
if ! check_copy --advisory && grep -q '^FAIL \[ccdisplays\] (newer-upstream capability present but incompatible) native physical-identity persistence' "$work/out"; then
  echo "ok   --advisory fails a present but incompatible capability instead of warning"
else report "--advisory fails a present but incompatible capability instead of warning"; fi

fresh_copy
cap_present
sed -i 's/readonly property real alongStart:/readonly property real alongBegin:/' "$work/omarchy/shell/plugins/bar/widgets/Indicators.qml"
expect fail "a present reveal zone whose alongStart changed fails the default check" "the idle reveal zone reaches outside the widget"

fresh_copy
drop omarchy/shell/Ui/PluginBarApi.qml "property var _showTooltip: null"
cap_present
if check_copy --capabilities; then
  echo "ok   --capabilities checks only capability rows"
else report "--capabilities checks only capability rows"; fi

# --- porcelain output: unambiguous line-numbered rows for watcher parsing
fresh_copy
if check_copy --advisory --porcelain && [[ $(grep -c $'^row\t' "$work/out") == $(awk '/^contract: [0-9]+ passed, [0-9]+ failed, [0-9]+ conditional warnings$/ { print $2 + $4 + $6 }' "$work/out") ]]; then
  echo "ok   --porcelain emits one machine-readable row per contract entry"
else report "--porcelain emits one machine-readable row per contract entry"; fi

(( failed == 0 )) && echo "contract self-test: passed" || { echo "contract self-test: $failed failed"; exit 1; }
