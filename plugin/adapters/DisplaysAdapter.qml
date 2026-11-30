pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons as Commons
import "../logic/Displays.mjs" as Displays

// Native display state and safe transaction adapter (CC7.1 + CC7.2).
//
// - Observes Quickshell's reactive `Hyprland.monitors` and enriches via
//   `omarchy-monitor-state` on open / topology change (no polling timer).
// - Preserves native non-transactional interaction semantics for per-display
//   brightness (`omarchy-brightness-display --no-osd --monitor <name> <N>%`)
//   and global desktop text size (`omarchy-display-text-size <px>`).
// - Executes risky topology/mode/scale/rotation changes exclusively through
//   the bundled, QML-independent `plugin/scripts/display-tx.sh` helper, which
//   arms and verifies an independent systemd rollback timer before mutating
//   any monitor and persists via `omarchy-hyprland-monitor-persist` only on
//   explicit confirmation.
Scope {
  id: root

  property bool active: false
  property string builtInLabel: "Built-in Display"
  property int commandLimit: 10000
  property int txObservationLimit: 20000
  // Resolved path to the bundled transaction helper (can be overridden in tests).
  property string txHelperPath: {
    let url = String(Qt.resolvedUrl("../scripts/display-tx.sh"))
    return url.indexOf("file://") === 0 ? url.slice(7) : url
  }

  // Read-only observed state.
  property var rawDisplays: []
  property bool available: false
  property bool loading: false
  property string error: ""
  property string source: "none"
  property string focusedMonitor: ""
  property string internalMonitor: ""
  property string externalMonitor: ""
  property bool internalEnabled: false
  property bool mirrorManaged: false
  property bool brightnessAvailable: false
  property int brightnessPercent: 0
  property string monitorScale: ""

  // Global desktop text size (non-transactional native setting).
  property int textSizePreview: -1
  readonly property int textSizePx: textSizePreview > 0
    ? textSizePreview
    : (Commons.Style.fontBaseSize > 0 ? Math.round(Commons.Style.fontBaseSize) : 12)

  // Transactional apply/confirm/revert state.
  // "idle" | "reconciling" | "applying" | "pendingConfirm" | "confirming" | "reverting" | "failed" | "unknown"
  property string txState: "idle"
  property bool txActive: false
  property bool txObservationTimedOut: false
  property string txId: ""
  property int txDeadlineEpoch: 0
  property int txCountdown: 0
  property string txError: ""
  // The helper's machine-readable code for the failure txError reports, so
  // the page can show a translated message (persist-unsupported); any other
  // change of txError clears it.
  property string txErrorCode: ""
  onTxErrorChanged: txErrorCode = ""
  property bool txReconciling: false

  readonly property var snapshot: Displays.buildSnapshot(root.rawDisplays, root.builtInLabel)
  readonly property var displays: snapshot.displays
  readonly property var enabledDisplays: snapshot.enabledDisplays
  readonly property var disabledDisplays: snapshot.disabledDisplays
  readonly property var layoutRects: snapshot.layoutRects
  readonly property var mirroredBy: snapshot.mirroredBy
  readonly property bool mirrored: snapshot.mirrored
  readonly property bool mirrorAvailable: snapshot.mirrorAvailable

  property int _generation: 0
  property int _txGeneration: 0
  property bool _exited: false
  property string _txAction: ""
  property bool _txExited: false

  // Non-transactional per-display brightness queue.
  property string _pendingBrightName: ""
  property int _pendingBrightPercent: -1
  property bool _brightQueued: false

  // Non-transactional text-size queue.
  property int _pendingTextSize: -1

  function syncFromHyprland() {
    if (!root.active) return
    let monitors = Hyprland.monitors && Hyprland.monitors.values ? Hyprland.monitors.values : []
    let extracted = Displays.fromHyprlandMonitors(monitors)
    if (extracted.length === 0) return
    if (root.source !== "omarchy-monitor-state" || root.rawDisplays.length !== extracted.length) {
      root.rawDisplays = extracted
      root.available = true
      root.source = "hyprland"
      root.error = ""
    }
    let focused = Hyprland.focusedMonitor ? String(Hyprland.focusedMonitor.name || "") : ""
    if (focused) root.focusedMonitor = focused
  }

  function refresh() {
    if (!root.active) return
    root.syncFromHyprland()
    if (!stateProc.running) {
      root._exited = false
      root.loading = true
      stateProc.sentGeneration = root._generation
      stateProc.running = true
      limit.restart()
    }
    root.reconcileStatus()
  }

  function reconcileStatus() {
    if (!root.active || txProc.running) return
    root.txReconciling = true
    root._runTx("status", ["/bin/bash", root.txHelperPath, "status"])
  }

  function setDisplayBrightness(name, percent) {
    if (!root.active || !Displays.isSafeConnectorName(name)) return false
    let clamped = Math.max(1, Math.min(100, Math.round(Number(percent))))
    if (!Number.isFinite(clamped)) return false
    // Reflect optimistic level in local rawDisplays so the slider tracks smoothly
    // without waiting for a full omarchy-monitor-state round-trip.
    let updated = Displays.cloneRawDisplays(root.rawDisplays)
    for (let i = 0; i < updated.length; i++) {
      if (updated[i] && updated[i].name === name) updated[i].brightness = clamped
    }
    root.rawDisplays = updated
    root._pendingBrightName = name
    root._pendingBrightPercent = clamped
    if (brightProc.running) {
      root._brightQueued = true
      return true
    }
    root._brightQueued = false
    brightProc.command = ["omarchy-brightness-display", "--no-osd", "--monitor", name, clamped + "%"]
    brightProc.running = true
    return true
  }

  function setTextSize(px) {
    if (!root.active) return false
    let value = Math.round(Number(px))
    if (!Number.isFinite(value) || value < 9 || value > 20) return false
    root.textSizePreview = value
    if (textSizeProc.running) {
      root._pendingTextSize = value
      return true
    }
    root._pendingTextSize = -1
    textSizeProc.command = ["omarchy-display-text-size", String(value)]
    textSizeProc.running = true
    return true
  }

  function applyTransaction(payload) {
    if (!root.active || !payload || !payload.txId) return false
    if (txProc.running || root.txReconciling || root.txActive
      || root.txState === "applying" || root.txState === "confirming"
      || root.txState === "reverting" || root.txState === "unknown") return false
    root.txState = "applying"
    root.txActive = true
    root.txObservationTimedOut = false
    root.txId = String(payload.txId)
    root.txError = ""
    root._runTx("apply", ["/bin/bash", root.txHelperPath, "apply", "--json", JSON.stringify(payload)])
    return true
  }

  function confirmTransaction() {
    if (!root.active || root.txState !== "pendingConfirm" || !root.txId || txProc.running) return false
    root.txState = "confirming"
    root.txActive = true
    root.txObservationTimedOut = false
    root.txError = ""
    root._runTx("confirm", ["/bin/bash", root.txHelperPath, "confirm", root.txId])
    return true
  }

  function revertTransaction() {
    if (!root.active || !root.txId || txProc.running) return false
    if (root.txState !== "pendingConfirm" && root.txState !== "applying") return false
    root.txState = "reverting"
    root.txActive = true
    root.txObservationTimedOut = false
    root.txError = ""
    root._runTx("revert", ["/bin/bash", root.txHelperPath, "revert", root.txId])
    return true
  }

  function _runTx(action, argv) {
    root._txGeneration++
    root._txAction = action
    root._txExited = false
    root.txObservationTimedOut = false
    txProc.sentGeneration = root._txGeneration
    txProc.command = argv
    txProc.running = true
    txLimit.restart()
  }

  function _updateCountdown() {
    if (root.txState !== "pendingConfirm" || root.txDeadlineEpoch <= 0) {
      root.txCountdown = 0
      return
    }
    let now = Math.floor(Date.now() / 1000)
    let rem = Math.max(0, root.txDeadlineEpoch - now)
    root.txCountdown = rem
    if (rem === 0) {
      // Independent systemd watchdog handles actual rollback; re-sync status.
      Qt.callLater(root.refresh)
    }
  }

  function reset() {
    root._generation++
    limit.stop()
    countdownTimer.stop()
    root._exited = true
    if (stateProc.running) stateProc.running = false
    if (brightProc.running) brightProc.running = false
    if (textSizeProc.running) textSizeProc.running = false
    // Never terminate an in-flight display-tx.sh process on panel dismissal or
    // deactivation: let the transaction helper finish cleanly under its own
    // bounded command timeouts so rollback/confirmation cannot be cut mid-flight.
    root.loading = false
    root.available = false
    root.error = ""
    root.source = "none"
    root.rawDisplays = []
    root.focusedMonitor = ""
    root.internalMonitor = ""
    root.externalMonitor = ""
    root.internalEnabled = false
    root.mirrorManaged = false
    root.brightnessAvailable = false
    root.brightnessPercent = 0
    root.monitorScale = ""
    root.textSizePreview = -1
    if (!txProc.running) {
      txLimit.stop()
      root.txReconciling = false
      root.txObservationTimedOut = false
      root.txState = "idle"
      root.txActive = false
      root.txId = ""
      root.txDeadlineEpoch = 0
      root.txCountdown = 0
      root.txError = ""
    }
  }

  onActiveChanged: {
    if (root.active) {
      root.syncFromHyprland()
      Qt.callLater(root.refresh)
    } else {
      root.reset()
    }
  }

  Connections {
    target: Commons.Style
    enabled: root.active
    function onFontBaseSizeChanged() {
      if (root.textSizePreview > 0 && Math.round(Commons.Style.fontBaseSize) === root.textSizePreview) {
        root.textSizePreview = -1
      }
    }
  }

  Connections {
    target: Hyprland
    enabled: root.active
    function onFocusedMonitorChanged() {
      let focused = Hyprland.focusedMonitor ? String(Hyprland.focusedMonitor.name || "") : ""
      if (focused) root.focusedMonitor = focused
    }
  }

  Connections {
    target: Hyprland.monitors
    enabled: root.active
    function onValuesChanged() {
      root.syncFromHyprland()
      Qt.callLater(root.refresh)
    }
  }

  // UI-only countdown ticker while awaiting confirmation; rollback itself is
  // enforced independently by the systemd user timer armed in display-tx.sh.
  Timer {
    id: countdownTimer
    interval: 500
    repeat: true
    running: root.active && root.txState === "pendingConfirm"
    onTriggered: root._updateCountdown()
  }

  Process {
    id: stateProc
    property int sentGeneration: -1
    command: ["omarchy-monitor-state"]
    stdout: StdioCollector { id: stateOut; waitForEnd: true }

    onExited: function(exitCode, exitStatus) {
      root._exited = true
      limit.stop()
      root.loading = false
      if (stateProc.sentGeneration !== root._generation || !root.active) return
      if (exitStatus !== 0 || exitCode !== 0) {
        if (root.rawDisplays.length === 0) {
          root.available = false
          root.source = "none"
          root.error = "unavailable"
        }
        return
      }
      let parsed = Displays.parseMonitorStateOutput(stateOut.text)
      if (!parsed.available) {
        if (root.rawDisplays.length === 0) {
          root.available = false
          root.source = "none"
          root.error = "empty"
        }
        return
      }
      root.rawDisplays = parsed.displays
      root.available = true
      root.source = "omarchy-monitor-state"
      root.error = ""
      root.brightnessAvailable = parsed.brightnessAvailable
      root.brightnessPercent = parsed.brightnessPercent
      root.internalMonitor = parsed.internalMonitor
      root.externalMonitor = parsed.externalMonitor
      root.internalEnabled = parsed.internalEnabled
      root.focusedMonitor = parsed.focusedMonitor
      root.monitorScale = parsed.monitorScale
      root.mirrorManaged = parsed.mirrorManaged
    }

    onRunningChanged: {
      if (!running && !root._exited && stateProc.sentGeneration === root._generation) {
        limit.stop()
        root.loading = false
        if (root.rawDisplays.length === 0) {
          root.available = false
          root.source = "none"
          root.error = "unavailable"
        }
      }
    }
  }

  Process {
    id: txProc
    property int sentGeneration: -1
    stdout: StdioCollector { id: txOut; waitForEnd: true }

    onExited: function(exitCode, exitStatus) {
      if (txProc.sentGeneration !== root._txGeneration) return
      root._txExited = true
      txLimit.stop()
      let action = root._txAction
      root._txAction = ""
      let wasTimedOut = root.txObservationTimedOut
      root.txObservationTimedOut = false
      let data = null
      try {
        data = JSON.parse(String(txOut.text || "").trim() || "{}")
      } catch (_e) {
        data = null
      }

      if (action === "status") {
        root.txReconciling = false
        if (exitStatus !== 0 || exitCode !== 0 || !data || data.ok !== true) {
          root.txState = "unknown"
          root.txError = (data && data.message) ? String(data.message) : "Unable to verify display transaction status"
          return
        }
        if (data.active === true) {
          root.txActive = true
          root.txId = String(data.txId || "")
          if (data.status === "pending_confirm") {
            root.txDeadlineEpoch = Number(data.deadlineEpoch || 0)
            root.txState = "pendingConfirm"
            root.txError = ""
            if (root.active) root._updateCountdown()
          } else if (data.status === "revert_failed") {
            root.txState = "failed"
            root.txError = "Previous rollback failed; recovery evidence preserved"
          } else {
            root.txState = "unknown"
            root.txError = "Display transaction is active (" + String(data.status || "in progress") + ")"
          }
        } else {
          root.txActive = false
          if (root.txState !== "failed" || root.txId !== "" || wasTimedOut) {
            root.txState = "idle"
            root.txId = ""
            root.txDeadlineEpoch = 0
            root.txCountdown = 0
            root.txError = ""
          }
        }
        return
      }

      if (exitStatus === 0 && exitCode === 0 && data && data.ok === true) {
        if (action === "apply") {
          root.txId = String(data.txId || root.txId)
          root.txDeadlineEpoch = Number(data.deadlineEpoch || 0)
          root.txState = "pendingConfirm"
          root.txActive = true
          root.txError = ""
          if (root.active) {
            root._updateCountdown()
            Qt.callLater(root.refresh)
          }
        } else if (action === "confirm" || action === "revert") {
          root.txState = "idle"
          root.txActive = false
          root.txId = ""
          root.txDeadlineEpoch = 0
          root.txCountdown = 0
          root.txError = ""
          if (root.active) Qt.callLater(root.refresh)
        }
      } else {
        root.txState = "failed"
        root.txError = (data && data.message) ? String(data.message) : "Display transaction failed"
        root.txErrorCode = (data && data.code) ? String(data.code) : ""
        let stillActive = !!(data && (data.code === "revert-failed" || data.code === "lock-busy"))
        root.txActive = stillActive
        if (!stillActive) {
          root.txId = ""
          root.txDeadlineEpoch = 0
          root.txCountdown = 0
        }
        if (root.active) Qt.callLater(root.refresh)
      }
    }

    onRunningChanged: {
      if (!running && !root._txExited && txProc.sentGeneration === root._txGeneration) {
        txLimit.stop()
        root.txObservationTimedOut = false
        if (root._txAction === "status") {
          root.txReconciling = false
          root.txState = "unknown"
          root.txError = "Display status helper could not start"
        } else {
          root.txState = "failed"
          root.txActive = false
          root.txError = "Display helper could not start"
        }
        root._txAction = ""
      }
    }
  }

  Process {
    id: brightProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (running) return
      if (root._brightQueued && root._pendingBrightName !== "" && root._pendingBrightPercent > 0) {
        root._brightQueued = false
        root.setDisplayBrightness(root._pendingBrightName, root._pendingBrightPercent)
      }
    }
  }

  Process {
    id: textSizeProc
    stdout: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root._pendingTextSize < 0) root.textSizePreview = -1
    }
    onRunningChanged: {
      if (running) return
      if (root._pendingTextSize > 0) {
        let next = root._pendingTextSize
        root._pendingTextSize = -1
        root.setTextSize(next)
      }
    }
  }

  Timer {
    id: limit
    interval: root.commandLimit
    onTriggered: {
      if (stateProc.running) {
        root._exited = true
        stateProc.running = false
        root.loading = false
        if (root.rawDisplays.length === 0) {
          root.available = false
          root.source = "none"
          root.error = "timeout"
        }
      }
    }
  }

  Timer {
    id: txLimit
    interval: root._txAction === "status" ? root.commandLimit : root.txObservationLimit
    onTriggered: {
      if (!txProc.running) return
      if (root._txAction === "status") {
        // Read-only status probe may be stopped safely; keep editing locked
        // until authoritative status is known.
        root._txExited = true
        txProc.running = false
        root._txAction = ""
        root.txReconciling = false
        root.txState = "unknown"
        root.txError = "Display status check timed out"
      } else {
        // Never terminate an in-flight mutating helper merely because the UI
        // observation budget expired; display-tx.sh enforces its own bounded
        // command timeouts and independent watchdog. Keep editing locked until
        // the helper exits or backend status reconciles.
        root.txObservationTimedOut = true
        root.txState = "unknown"
        root.txActive = true
        root.txError = "Display operation is taking longer than expected; waiting for backend status"
      }
    }
  }
}
