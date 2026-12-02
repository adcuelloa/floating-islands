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
  // Ordering (see docs/COMPATIBILITY.md, Screen Recording):
  //  - An observation is a change in whether the native indicator reports
  //    active, whichever way and across hosting changes (an indicator that
  //    becomes hosted already active counts; its first inactive value does
  //    not). `_observation` counts them.
  //  - Active is authoritative. Not reported active after active (a stop, a
  //    failed native read, or no longer hosted) is ambiguous: the tile is
  //    unknown and needs a read started after it (`_confirmPending`).
  //  - A read records the count when it starts; one that ends after a newer
  //    observation is superseded: it establishes nothing and authorises
  //    nothing, however it ends (result, failure, timeout, failure to
  //    start; `abandonRecording`), and the command it authorised too.
  //  - A click records the count (`_intentObservation`). Any later
  //    observation voids that intent, queued or reading; a fresh read never
  //    revives it. A click during an informational read waits for it, then
  //    a read started after the click decides.
  //  - Pending confirmation runs once the adapter is free, coalesced with
  //    any read already running; a current (not superseded) failed or
  //    timed-out read drops it (no retry). A late exit after a timeout is
  //    ignored.
  property int _observation: 0
  property int _readObservation: 0
  property int _intentObservation: 0
  property bool _actionQueued: false
  property bool _confirmPending: false
  // Passive consumption: the native indicator changes only on its own
  // probe's result (`recording = exitCode === 0`). While an action is
  // pending observations still update the tile; only reads wait.
  onNativeRecordingChanged: {
    const previous = root._lastNativeRecording
    root._lastNativeRecording = root.nativeRecording
    const wasActive = previous === true
    const isActive = root.nativeRecording === true
    if (wasActive !== isActive) root._observation++
    if (!root.active) return
    if (isActive) {
      root.statusRecording = true
      root.recordingKnown = true
      root.recordingError = false
      root._confirmPending = false
    } else if (wasActive && root.statusRecording) {
      root.statusRecording = false
      root.recordingKnown = false
      root._confirmPending = true
      Qt.callLater(root.confirmRecording)
    }
  }

  onActiveChanged: {
    if (!root.active) {
      recordingTimeout.stop()
      root._recordingExited = true
      if (recordingStatusProc.running) recordingStatusProc.running = false
      if (recordingCommandProc.running) recordingCommandProc.running = false
      root.recordingBusy = false
      root._actionQueued = false
      root._confirmPending = false
      root.recordingKnown = false
      root.reminderKnown = false
      root._recordingPhase = "idle"
    }
  }

  function startRecordingRead(phase) {
    root._recordingPhase = phase
    root._recordingExited = false
    root._readObservation = root._observation
    recordingStatusProc.running = true
    recordingTimeout.restart()
  }

  // A queued click's own read, unless an observation since the click has
  // voided it (then the tile shows that and waits for a new click).
  function startQueuedCheck() {
    if (root._recordingPhase !== "awaitingCheck") return
    if (!root.active || !root.recordingBusy || recordingStatusProc.running || root._intentObservation !== root._observation) {
      root.recordingBusy = false
      root._recordingPhase = "idle"
      Qt.callLater(root.confirmRecording)
      return
    }
    root.startRecordingRead("checkForAction")
  }

  // An observation arrived since the running operation's read started
  // (the read itself, or the command it authorised).
  function recordingSuperseded() { return root._readObservation !== root._observation }

  // How a recorder operation ends without a result to act on: superseded
  // (whatever it reported), failed, timed out or failed to start. Ordering
  // first: a superseded outcome is older than what the tile shows and
  // changes nothing the newer observation set; a newer active report stays,
  // otherwise the state is unknown until a read started after the
  // observation confirms it, once nothing else runs. A current failure is
  // failed and unknown, with no retry. Authorises nothing either way.
  function abandonRecording() {
    root._recordingExited = true
    recordingTimeout.stop()
    root._actionQueued = false
    root.recordingBusy = false
    root._recordingPhase = "idle"
    if (root.recordingSuperseded()) {
      if (root.nativeRecording !== true) {
        root.statusRecording = false
        root.recordingKnown = false
        root._confirmPending = true
      }
      root.recordingError = false
      Qt.callLater(root.confirmRecording)
      return
    }
    root.recordingError = true
    root.recordingKnown = false
    root._confirmPending = false
  }

  // How the authorised command ends: it exited (`ran`), successfully or
  // not, or failed to start. (A timeout is abandonRecording.) Superseded,
  // the read rule releases it: its outcome, failure included, is older than
  // the state shown and is not reported over it. Current, its failure shows;
  // its exit is not the recorder's state, which stays as read. A stop that
  // ran is read back once this process has finished (coalesced with any
  // pending confirmation); otherwise pending confirmation runs.
  function finishRecordingCommand(ok, ran) {
    const stopRan = root._recordingPhase === "stop" && ran
    if (root.recordingSuperseded()) {
      root.abandonRecording()
    } else {
      root._recordingExited = true
      recordingTimeout.stop()
      root.recordingError = !ok
      root.recordingBusy = false
      root._recordingPhase = "idle"
      if (!stopRan) Qt.callLater(root.confirmRecording)
    }
    if (stopRan) Qt.callLater(root.readRecording)
  }

  // An ambiguous observation's confirmation, once nothing else runs.
  function confirmRecording() {
    if (root._confirmPending) root.readRecording()
  }

  // After an ended operation's process has finally exited: a click that
  // queued behind it gets its own read (its intent is checked there);
  // otherwise pending confirmation runs.
  function resumeRecording() {
    if (root._actionQueued) {
      root._actionQueued = false
      root._recordingPhase = "awaitingCheck"
      Qt.callLater(root.startQueuedCheck)
    } else {
      Qt.callLater(root.confirmRecording)
    }
  }

  function readRecording() {
    if (!root.active || root.recordingBusy || recordingStatusProc.running || recordingCommandProc.running) return
    root.startRecordingRead("refresh")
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
  // recording, the native start menu while not. A click is authorised only
  // by a read started after it (an informational read already running is
  // let finish, then a fresh one starts), not superseded by a newer native
  // observation, that still matches what the tile showed (a stop that
  // already happened elsewhere does not open the start menu). Anything
  // else shows the new state and waits for a new click; unknown only reads
  // again. A fresh read narrows the window, but the recorder can still
  // change between that read and the native command.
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
      root._intentObservation = root._observation
      root.recordingBusy = true
      root.recordingError = false
      if (recordingStatusProc.running) {
        root._actionQueued = true
        return true
      }
      root.startRecordingRead("checkForAction")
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
      // Already ended (timed out, or the adapter was deactivated): Quickshell
      // only sends SIGTERM and still delivers the exit, late. Its result is
      // not used; the work that waited for the process to end runs now.
      if (root._recordingExited) {
        root.resumeRecording()
        return
      }
      const failed = exitStatus !== 0 || (exitCode !== 0 && exitCode !== 1)
      if (!failed) root.recordingAvailable = true
      // Superseded (an observation arrived while this read ran), whatever it
      // says, or failed: establishes nothing, authorises nothing, no retry.
      if (failed || root.recordingSuperseded()) {
        root.abandonRecording()
        return
      }
      root._recordingExited = true
      recordingTimeout.stop()
      const phase = root._recordingPhase
      const queued = root._actionQueued
      root._actionQueued = false
      const activeNow = exitCode === 0
      root.statusRecording = activeNow
      root.recordingKnown = true
      root._confirmPending = false
      // A click during an informational read: if the state still matches
      // what the tile showed, a fresh read decides; otherwise the tile shows
      // the new state and waits for a new click.
      if (phase === "refresh" && queued) {
        root.recordingError = false
        if (activeNow !== root._expectRecording) {
          root.recordingBusy = false
          root._recordingPhase = "idle"
        } else {
          // After this process has finished (it reports stopping next).
          root._recordingPhase = "awaitingCheck"
          Qt.callLater(root.startQueuedCheck)
        }
        return
      }
      // Changed since the tile was clicked (an observation voided the click,
      // or the state is not the one it showed): show the new state, act on
      // nothing, wait for a new click.
      if (phase === "checkForAction" && (activeNow !== root._expectRecording || root._intentObservation !== root._observation)) {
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
        root.recordingAvailable = false
        root.abandonRecording()
      }
    }
  }

  Process {
    id: recordingCommandProc
    onExited: function(exitCode, exitStatus) {
      if (root._recordingExited) {
        root.resumeRecording()
        return
      }
      root.finishRecordingCommand(exitStatus === 0 && exitCode === 0, true)
    }
    onRunningChanged: {
      if (!running && !root._recordingExited && (root._recordingPhase === "stop" || root._recordingPhase === "menu"))
        root.finishRecordingCommand(false, false)
    }
  }

  // How long a recorder read or command may take before it is abandoned.
  property int recordingTimeoutInterval: 10000

  Timer {
    id: recordingTimeout
    interval: root.recordingTimeoutInterval
    // Quickshell sends SIGTERM only: a process keeps `running` until it
    // exits, so nothing else starts before then (reads stay serialised), and
    // its late exit is ignored (see onExited).
    onTriggered: {
      root._recordingExited = true
      if (recordingStatusProc.running) recordingStatusProc.running = false
      if (recordingCommandProc.running) recordingCommandProc.running = false
      root.abandonRecording()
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
