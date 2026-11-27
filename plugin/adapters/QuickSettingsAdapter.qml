pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Observed state and safe native actions for non-service Quick Settings tiles:
// - Reminder (omarchy-reminder show --json on open)
// - Screen Recording (authoritative omarchy-capture-screenrecording --status)
// - System Update (omarchy-update-available on open)
// Reads only on explicit refresh() (when the Control Center opens); no polling.
Scope {
  id: root

  property bool active: false

  property int reminderCount: 0
  property string reminderTooltip: ""
  property bool statusRecording: false
  property bool recordingAvailable: true
  property bool recordingBusy: false
  property bool recordingError: false
  property string _recordingPhase: "idle"
  property bool _recordingExited: false
  property bool updateAvailable: false
  property bool updateChecked: false

  readonly property bool recording: statusRecording

  onActiveChanged: {
    if (!root.active) {
      recordingTimeout.stop()
      root._recordingExited = true
      if (recordingStatusProc.running) recordingStatusProc.running = false
      if (recordingCommandProc.running) recordingCommandProc.running = false
      root.recordingBusy = false
      root._recordingPhase = "idle"
    }
  }

  function refresh() {
    if (!root.active) return
    if (!reminderProc.running) reminderProc.running = true
    if (!root.recordingBusy && !recordingStatusProc.running && !recordingCommandProc.running) {
      root._recordingPhase = "refresh"
      root._recordingExited = false
      recordingStatusProc.running = true
      recordingTimeout.restart()
    }
    if (!updateProc.running) updateProc.running = true
  }

  readonly property var reminder: QtObject {
    readonly property bool available: root.active
    readonly property bool enabled: root.reminderCount > 0
    readonly property int count: root.reminderCount
    readonly property string detail: root.reminderTooltip
    function activate() {
      if (!root.active) return false
      if (root.reminderCount > 0) Quickshell.execDetached(["omarchy-reminder", "show"])
      else Quickshell.execDetached(["omarchy-reminder", "-i"])
      return true
    }
  }

  readonly property var screenRecording: QtObject {
    readonly property bool available: root.active && root.recordingAvailable
    readonly property bool enabled: root.recording
    readonly property bool busy: root.recordingBusy
    readonly property bool error: root.recordingError
    function activate() {
      if (!root.active || !root.recordingAvailable || root.recordingBusy) return false
      if (recordingCommandProc.running) return false
      root.recordingBusy = true
      root.recordingError = false
      if (recordingStatusProc.running && root._recordingPhase === "refresh") {
        root._recordingPhase = "checkForAction"
        return true
      }
      if (recordingStatusProc.running) return false
      root._recordingPhase = "checkForAction"
      root._recordingExited = false
      recordingStatusProc.running = true
      recordingTimeout.restart()
      return true
    }
  }

  readonly property var systemUpdate: QtObject {
    readonly property bool available: root.active
    readonly property bool enabled: root.updateAvailable
    readonly property bool checked: root.updateChecked
    function activate() {
      if (!root.active) return false
      Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-update"])
      return true
    }
  }

  Process {
    id: reminderProc
    command: ["omarchy-reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text || "{}")
          root.reminderCount = Number(data.count || 0)
          root.reminderTooltip = String(data.tooltip || "")
        } catch (e) {
          root.reminderCount = 0
          root.reminderTooltip = ""
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.reminderCount = 0
        root.reminderTooltip = ""
      }
    }
  }

  Process {
    id: recordingStatusProc
    command: ["omarchy-capture-screenrecording", "--status"]
    onExited: function(exitCode, exitStatus) {
      root._recordingExited = true
      recordingTimeout.stop()
      var phase = root._recordingPhase
      if (exitStatus !== 0 || (exitCode !== 0 && exitCode !== 1)) {
        root.recordingError = true
        root.recordingBusy = false
        root._recordingPhase = "idle"
        return
      }
      var activeNow = exitCode === 0
      root.statusRecording = activeNow
      root.recordingAvailable = true
      if (phase === "checkForAction") {
        root._recordingExited = false
        if (activeNow) {
          root._recordingPhase = "stop"
          recordingCommandProc.command = ["omarchy-capture-screenrecording", "--stop-recording"]
        } else {
          root._recordingPhase = "menu"
          recordingCommandProc.command = ["omarchy-menu", "toggle", "trigger.capture.screenrecord"]
        }
        recordingCommandProc.running = true
        recordingTimeout.restart()
      } else {
        root.recordingError = false
        root.recordingBusy = false
        root._recordingPhase = "idle"
      }
    }
    onRunningChanged: {
      if (!running && !root._recordingExited && (root._recordingPhase === "refresh" || root._recordingPhase === "checkForAction")) {
        recordingTimeout.stop()
        root.recordingAvailable = false
        root.recordingError = true
        root.recordingBusy = false
        root._recordingPhase = "idle"
      }
    }
  }

  Process {
    id: recordingCommandProc
    onExited: function(exitCode, exitStatus) {
      root._recordingExited = true
      recordingTimeout.stop()
      var phase = root._recordingPhase
      var ok = exitStatus === 0 && exitCode === 0
      if (phase === "stop" && ok) root.statusRecording = false
      root.recordingError = !ok
      root.recordingBusy = false
      root._recordingPhase = "idle"
    }
    onRunningChanged: {
      if (!running && !root._recordingExited && (root._recordingPhase === "stop" || root._recordingPhase === "menu")) {
        recordingTimeout.stop()
        root.recordingError = true
        root.recordingBusy = false
        root._recordingPhase = "idle"
      }
    }
  }

  Timer {
    id: recordingTimeout
    interval: 10000
    onTriggered: {
      root._recordingExited = true
      if (recordingStatusProc.running) recordingStatusProc.running = false
      if (recordingCommandProc.running) recordingCommandProc.running = false
      root.recordingError = true
      root.recordingBusy = false
      root._recordingPhase = "idle"
    }
  }

  Process {
    id: updateProc
    command: ["omarchy-update-available"]
    onExited: function(exitCode, exitStatus) {
      root.updateAvailable = exitCode === 0 && exitStatus === 0
      root.updateChecked = true
    }
  }
}
