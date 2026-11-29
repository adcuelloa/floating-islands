pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Observed state and safe native actions for non-service Quick Settings tiles:
// - Reminder (omarchy-reminder show --json on open)
// - Screen Recording (authoritative omarchy-capture-screenrecording --status)
// - Passwordless Sudo (the hosted native indicators' own state; no probe here)
// - System Update (omarchy-update-available on open)
// Reads only on explicit refresh() (when the Control Center opens); no polling.
// Between reads, Screen Recording and Passwordless Sudo follow the hosted
// native omarchy.indicators instances (`nativeIndicators`), which re-probe
// whenever Omarchy's recorder or sudo helper broadcasts a change. A state not
// read from its authority is `known: false`: shown as unknown, never as off,
// and given no action chosen from a guess.
Scope {
  id: root

  property bool active: false

  property int reminderCount: 0
  property string reminderTooltip: ""
  property bool reminderKnown: false
  // { hosted: { id: true }, active: { id: true } } from the hosted native
  // indicator instances (Bar.qml). An id is hosted when some instance shows
  // that indicator; active while one reports it active.
  property var nativeIndicators: ({ hosted: ({}), active: ({}) })
  property bool recordingKnown: false
  property bool sudoBusy: false
  property bool sudoError: false
  property bool statusRecording: false
  property bool recordingAvailable: true
  property bool recordingBusy: false
  property bool recordingError: false
  property string _recordingPhase: "idle"
  property bool _recordingExited: false
  property bool updateAvailable: false
  property bool updateChecked: false

  readonly property bool recording: statusRecording
  // The recording state the hosted native indicator reports, or null when
  // none hosts it.
  readonly property var nativeRecording: nativeIndicators && nativeIndicators.hosted && nativeIndicators.hosted.ScreenRecording === true
    ? nativeIndicators.active.ScreenRecording === true : null
  property var _lastNativeRecording: null
  // Passive consumption. The native indicator changes only on its own
  // probe's result, and sets `recording = exitCode === 0`: a change to active
  // confirms a recording, but a change from active is either a stop or a
  // failed read, which its contract does not tell apart. So it makes the
  // tile unknown and asks the recorder once (readRecording, which joins a
  // read already pending and starts none while an action runs), unless an
  // explicit read here already established that nothing is recording. A
  // failed read leaves it unknown; nothing retries. Its first value (before
  // any probe) proves nothing.
  onNativeRecordingChanged: {
    const previous = root._lastNativeRecording
    root._lastNativeRecording = root.nativeRecording
    if (!root.active || root.recordingBusy || root.nativeRecording === null) return
    if (root.nativeRecording === true) {
      root.statusRecording = true
      root.recordingKnown = true
      root.recordingError = false
    } else if (previous === true && root.statusRecording) {
      root.statusRecording = false
      root.recordingKnown = false
      Qt.callLater(root.readRecording)
    }
  }

  onActiveChanged: {
    if (!root.active) {
      recordingTimeout.stop()
      root._recordingExited = true
      if (recordingStatusProc.running) recordingStatusProc.running = false
      if (recordingCommandProc.running) recordingCommandProc.running = false
      root.recordingBusy = false
      root.recordingKnown = false
      root.reminderKnown = false
      root._recordingPhase = "idle"
    }
  }

  function readRecording() {
    if (!root.active || root.recordingBusy || recordingStatusProc.running || recordingCommandProc.running) return
    root._recordingPhase = "refresh"
    root._recordingExited = false
    recordingStatusProc.running = true
    recordingTimeout.restart()
  }

  function refresh() {
    if (!root.active) return
    if (!reminderProc.running) reminderProc.running = true
    root.readRecording()
    if (!updateProc.running) updateProc.running = true
  }

  readonly property var reminder: QtObject {
    readonly property bool available: root.active
    readonly property bool known: root.reminderKnown
    readonly property bool enabled: root.reminderKnown && root.reminderCount > 0
    readonly property int count: root.reminderCount
    readonly property string detail: root.reminderKnown ? root.reminderTooltip : ""
    function activate() {
      if (!root.active) return false
      // A failed read is not an empty queue: read again, open nothing.
      if (!root.reminderKnown) {
        if (!reminderProc.running) reminderProc.running = true
        return true
      }
      if (root.reminderCount > 0) Quickshell.execDetached(["omarchy-reminder", "show"])
      else Quickshell.execDetached(["omarchy-reminder", "-i"])
      return true
    }
  }

  // The action the tile offers follows the state it shows: Stop while
  // recording, the native start menu while not. A click re-reads the status
  // first and acts only if it still matches what the tile showed (a stop
  // that already happened elsewhere does not open the start menu); unknown
  // only reads again.
  property bool _expectRecording: false
  readonly property var screenRecording: QtObject {
    readonly property bool available: root.active && root.recordingAvailable
    readonly property bool known: root.recordingKnown
    readonly property bool enabled: root.recordingKnown && root.recording
    readonly property bool busy: root.recordingBusy
    readonly property bool error: root.recordingError
    function activate() {
      if (!root.active || !root.recordingAvailable || root.recordingBusy) return false
      if (recordingCommandProc.running) return false
      if (!root.recordingKnown) {
        root.readRecording()
        return true
      }
      root._expectRecording = root.recording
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

  // Passwordless Sudo, from the hosted native indicators: active while one
  // reports it. Revoking runs the native indicator's own command. Granting is
  // never done here: while not reported active the tile opens Omarchy's
  // Setup › Security menu, whose Passwordless Sudo entry confirms and
  // authenticates in Omarchy's own terminal. Not hosted, the state is unknown
  // and the tile offers nothing.
  readonly property var passwordlessSudo: QtObject {
    readonly property bool available: root.active
    readonly property bool known: !!root.nativeIndicators && !!root.nativeIndicators.hosted
      && root.nativeIndicators.hosted.PasswordlessSudo === true
    readonly property bool enabled: known && root.nativeIndicators.active.PasswordlessSudo === true
    readonly property bool busy: root.sudoBusy
    readonly property bool error: root.sudoError
    function activate() {
      if (!root.active || !known || root.sudoBusy || disableSudoProc.running) return false
      if (!enabled) {
        Quickshell.execDetached(["omarchy-menu", "summon", "setup.security"])
        return true
      }
      root.sudoBusy = true
      root.sudoError = false
      disableSudoProc.running = true
      sudoTimeout.restart()
      return true
    }
  }
  // The helper broadcasts the change; the native indicators re-probe, and
  // the tile reads granted until they report otherwise.
  readonly property bool sudoGranted: passwordlessSudo.enabled
  onSudoGrantedChanged: if (!root.sudoGranted && root.sudoBusy) { sudoTimeout.stop(); root.sudoBusy = false }

  Process {
    id: disableSudoProc
    command: ["omarchy-sudo-passwordless", "--disable"]
    onExited: function(exitCode, exitStatus) {
      if (exitStatus !== 0 || exitCode !== 0) {
        sudoTimeout.stop()
        root.sudoError = true
        root.sudoBusy = false
      }
    }
  }

  Timer {
    id: sudoTimeout
    interval: 15000
    onTriggered: {
      if (disableSudoProc.running) disableSudoProc.running = false
      // Still granted by the native indicators' account: the revoke failed.
      root.sudoError = root.sudoGranted
      root.sudoBusy = false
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
          const data = JSON.parse(text || "{}")
          const count = Number(data.count)
          root.reminderCount = isFinite(count) && count >= 0 ? count : 0
          root.reminderTooltip = String(data.tooltip || "")
          root.reminderKnown = isFinite(count) && count >= 0
        } catch (e) {
          root.reminderKnown = false
          root.reminderCount = 0
          root.reminderTooltip = ""
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.reminderKnown = false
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
        root.recordingKnown = false
        root.recordingBusy = false
        root._recordingPhase = "idle"
        return
      }
      var activeNow = exitCode === 0
      root.statusRecording = activeNow
      root.recordingKnown = true
      root.recordingAvailable = true
      // Changed since the tile was clicked: show the new state, act on nothing.
      if (phase === "checkForAction" && activeNow !== root._expectRecording) {
        root.recordingError = false
        root.recordingBusy = false
        root._recordingPhase = "idle"
        return
      }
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
        root.recordingKnown = false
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
      root.recordingError = !ok
      root.recordingBusy = false
      root._recordingPhase = "idle"
      // A stop's exit code is not the recorder's state: read it, once this
      // process has finished.
      if (phase === "stop") Qt.callLater(root.readRecording)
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
      root.recordingKnown = false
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
