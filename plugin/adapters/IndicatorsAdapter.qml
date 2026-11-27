pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire

// Native critical indicators adapter for the Control Center:
// - Microphone activity (Pipewire.nodes + defaultAudioSource, event-driven)
// - Remote session (omarchy.remote-session first-party proxy)
// - Screen recording (Pipewire recorder streams + omarchy-capture-screenrecording --status on open)
// - Passwordless sudo (omarchy-sudo-passwordless --active on open; no polling)
Item {
  id: root

  property bool active: false
  property var remoteSessionService: null

  readonly property var micSource: root.active ? Pipewire.defaultAudioSource : null
  readonly property bool micMuted: micSource && micSource.audio ? micSource.audio.muted === true : false
  readonly property var nodes: root.active && Pipewire.nodes ? Pipewire.nodes.values : []

  readonly property bool micInUse: {
    if (!root.active || root.micMuted) return false
    var i
    for (i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (!n || !n.isStream || n.isSink !== false) continue
      if (n.audio && n.audio.muted) continue
      var name = String(n.name || "")
      if (/^(quickshell|omarchy-shell)/i.test(name)) continue
      return true
    }
    return false
  }

  readonly property bool pipewireRecording: {
    if (!root.active) return false
    var i
    for (i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (!n || !n.isStream || n.isSink) continue
      var bin = n.properties ? String(n.properties["application.process.binary"] || "") : ""
      if (bin === "gpu-screen-recorder" || bin === "wf-recorder") return true
    }
    return false
  }

  property bool statusRecording: false
  readonly property bool recording: pipewireRecording || statusRecording
  property bool sudoGranted: false
  readonly property bool remoteActive: root.active && !!remoteSessionService && remoteSessionService.active === true
  readonly property var remotePeers: remoteSessionService && Array.isArray(remoteSessionService.peers) ? remoteSessionService.peers : []

  PwObjectTracker {
    objects: root.micSource ? [root.micSource] : []
  }

  function refresh() {
    if (!root.active) return
    if (remoteSessionService && typeof remoteSessionService.refresh === "function") remoteSessionService.refresh()
    if (!recordingProc.running) recordingProc.running = true
    if (!sudoProc.running) sudoProc.running = true
  }

  function toggleMicMute() {
    if (root.micSource && root.micSource.audio) {
      root.micSource.audio.muted = !root.micSource.audio.muted
    }
  }

  function stopRecording() {
    if (!stopRecordingProc.running) stopRecordingProc.running = true
  }

  function disableSudo() {
    if (!disableSudoProc.running) disableSudoProc.running = true
  }

  Process {
    id: recordingProc
    command: ["omarchy-capture-screenrecording", "--status"]
    onExited: function(exitCode, exitStatus) {
      root.statusRecording = exitCode === 0 && exitStatus === 0
    }
  }

  Process {
    id: stopRecordingProc
    command: ["omarchy-capture-screenrecording", "--stop-recording"]
    onExited: function() {
      if (!recordingProc.running) recordingProc.running = true
    }
  }

  Process {
    id: sudoProc
    command: ["omarchy-sudo-passwordless", "--active"]
    onExited: function(exitCode, exitStatus) {
      root.sudoGranted = exitCode === 0 && exitStatus === 0
    }
  }

  Process {
    id: disableSudoProc
    command: ["omarchy-sudo-passwordless", "--disable"]
    onExited: function() {
      if (!sudoProc.running) sudoProc.running = true
    }
  }
}
