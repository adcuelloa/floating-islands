import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../logic/ControlCenter.js" as Model

// Full audio adapter for the Control Center Audio detail page.
// Binds Pipewire sinks, sources (including untyped virtual sources via wpctl),
// and per-application playback streams only while active (when the panel/page
// is open). Never confuses microphone mute with active capture.
Scope {
  id: root

  property bool active: false

  readonly property var defaultSink: root.active ? Pipewire.defaultAudioSink : null
  readonly property var defaultSource: root.active ? Pipewire.defaultAudioSource : null
  readonly property var nodes: root.active && Pipewire.nodes ? Pipewire.nodes.values : []

  readonly property bool outputAvailable: Model.outputAvailable(defaultSink)
  readonly property real outputVolume: outputAvailable ? defaultSink.audio.volume : 0
  readonly property bool outputMuted: outputAvailable ? defaultSink.audio.muted === true : false
  readonly property string outputName: Model.audioNodeLabel(defaultSink)

  // Virtual sources (e.g. Audio/Source/Virtual) may have no PwNode.audio in
  // Quickshell; fall back to serialized wpctl reads/writes by node id.
  readonly property bool inputViaWpctl: !!defaultSource && !defaultSource.audio
  readonly property int wpctlNodeId: inputViaWpctl && defaultSource.id !== undefined ? defaultSource.id : -1
  property bool wpctlKnown: false
  property real wpctlVolume: 0
  property bool wpctlMuted: false
  property int wpctlGeneration: 0
  property int wpctlReadGen: -1
  property bool wpctlReadAgain: false
  property var wpctlPendingVolume: null
  property var wpctlPendingMute: null

  readonly property bool inputAvailable: (!!defaultSource && defaultSource.ready !== false && !!defaultSource.audio)
    || (inputViaWpctl && wpctlKnown)
  readonly property real inputVolume: inputViaWpctl ? wpctlVolume : (defaultSource && defaultSource.audio ? defaultSource.audio.volume : 0)
  readonly property bool inputMuted: inputViaWpctl ? wpctlMuted : (defaultSource && defaultSource.audio ? defaultSource.audio.muted === true : false)
  readonly property string inputName: Model.audioNodeLabel(defaultSource)

  readonly property var sinks: {
    if (!root.active) return []
    var out = []
    var defName = root.defaultSink ? String(root.defaultSink.name || "") : ""
    for (var i = 0; i < root.nodes.length; i++) {
      var n = root.nodes[i]
      if (!n || !n.isSink || n.isStream) continue
      var name = String(n.name || "")
      if (Model.isShellAudioMeter(name)) continue
      out.push({
        id: n.id,
        name: name,
        label: Model.audioNodeLabel(n) || name,
        selected: root.defaultSink === n || (defName !== "" && name === defName),
        available: n.ready !== false,
        node: n
      })
    }
    return out
  }

  readonly property var sources: {
    if (!root.active) return []
    var out = []
    var defName = root.defaultSource ? String(root.defaultSource.name || "") : ""
    for (var i = 0; i < root.nodes.length; i++) {
      var n = root.nodes[i]
      if (!n || n.isSink || n.isStream) continue
      if (!Model.isAudioSource(n)) continue
      var name = String(n.name || "")
      if (Model.isShellAudioMeter(name)) continue
      out.push({
        id: n.id,
        name: name,
        label: Model.audioNodeLabel(n) || name,
        selected: root.defaultSource === n || (defName !== "" && name === defName),
        available: n.ready !== false,
        virtual: !n.audio,
        node: n
      })
    }
    return out
  }

  readonly property var streams: {
    if (!root.active) return []
    var out = []
    for (var i = 0; i < root.nodes.length; i++) {
      var n = root.nodes[i]
      if (!n || !n.isStream || !Model.isPlaybackStream(n) || !n.audio) continue
      var name = String(n.name || "")
      if (name.indexOf("omarchy_speaker_tuning") === 0 || Model.isShellAudioMeter(name)) continue
      out.push({
        id: n.id,
        name: name,
        label: Model.audioStreamLabel(n) || name,
        volume: n.audio.volume,
        muted: n.audio.muted === true,
        available: n.ready !== false,
        node: n
      })
    }
    return out
  }

  readonly property var trackedNodes: {
    if (!root.active) return []
    var list = []
    var i
    if (root.defaultSink) list.push(root.defaultSink)
    if (root.defaultSource && list.indexOf(root.defaultSource) === -1) list.push(root.defaultSource)
    for (i = 0; i < root.nodes.length; i++) {
      var n = root.nodes[i]
      if (n && list.indexOf(n) === -1) list.push(n)
    }
    return list
  }

  function setOutputVolume(value) {
    if (!root.outputAvailable) return false
    root.defaultSink.audio.volume = Model.clampVolume(value)
    return true
  }

  function toggleOutputMute() {
    if (!root.outputAvailable) return false
    root.defaultSink.audio.muted = !root.outputMuted
    return true
  }

  function setInputVolume(value) {
    var clamped = Model.clampVolume(value)
    if (root.inputViaWpctl) {
      if (root.wpctlNodeId < 0) return false
      root.wpctlVolume = clamped
      root.wpctlPendingVolume = [String(root.wpctlNodeId), clamped.toFixed(2)]
      flushWpctl()
      return true
    }
    if (!root.defaultSource || !root.defaultSource.audio) return false
    root.defaultSource.audio.volume = clamped
    return true
  }

  function setInputMuted(muted) {
    var next = !!muted
    if (root.inputViaWpctl) {
      if (root.wpctlNodeId < 0 || !root.wpctlKnown) return false
      root.wpctlMuted = next
      root.wpctlPendingMute = [String(root.wpctlNodeId), next ? "1" : "0"]
      flushWpctl()
      return true
    }
    if (!root.defaultSource || !root.defaultSource.audio) return false
    root.defaultSource.audio.muted = next
    return true
  }

  function toggleInputMute() {
    return setInputMuted(!root.inputMuted)
  }

  function setDefaultSink(node) {
    if (!node) return false
    Pipewire.preferredDefaultAudioSink = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached(["omarchy-audio-output-set-default", String(node.id), String(node.name)])
    }
    return true
  }

  function setDefaultSource(node) {
    if (!node) return false
    if (node.audio) Pipewire.preferredDefaultAudioSource = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached(["omarchy-audio-input-set-default", String(node.id), String(node.name)])
    }
    return true
  }

  function setStreamVolume(node, value) {
    if (!node || !node.audio) return false
    node.audio.volume = Model.clampVolume(value)
    return true
  }

  function toggleStreamMute(node) {
    if (!node || !node.audio) return false
    node.audio.muted = !node.audio.muted
    return true
  }

  function resetWpctl() {
    wpctlGeneration++
    wpctlKnown = false
    wpctlReadAgain = false
    wpctlPendingVolume = null
    wpctlPendingMute = null
    if (wpctlNodeId >= 0) refreshWpctl()
  }

  function refreshWpctl() {
    if (wpctlNodeId < 0) return
    if (wpctlReader.running || wpctlWriter.running) {
      wpctlReadAgain = true
      return
    }
    wpctlReadGen = wpctlGeneration
    wpctlReader.command = ["wpctl", "get-volume", String(wpctlNodeId)]
    wpctlReader.running = true
  }

  function flushWpctl() {
    if (wpctlReader.running || wpctlWriter.running) return true
    var args = null
    if (wpctlPendingMute !== null) {
      args = ["wpctl", "set-mute"].concat(wpctlPendingMute)
      wpctlPendingMute = null
    } else if (wpctlPendingVolume !== null) {
      args = ["wpctl", "set-volume"].concat(wpctlPendingVolume)
      wpctlPendingVolume = null
    }
    if (!args) return false
    wpctlWriter.command = args
    wpctlWriter.running = true
    return true
  }

  function settleWpctl() {
    if (flushWpctl()) return
    if (wpctlReadAgain) {
      wpctlReadAgain = false
      refreshWpctl()
    }
  }

  onWpctlNodeIdChanged: resetWpctl()

  Process {
    id: wpctlReader
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseWpctlVolume(text)
        if (!parsed || root.wpctlNodeId < 0 || root.wpctlReadGen !== root.wpctlGeneration) return
        if (root.wpctlPendingVolume !== null || root.wpctlPendingMute !== null || wpctlWriter.running) return
        root.wpctlVolume = parsed.volume
        root.wpctlMuted = parsed.muted
        root.wpctlKnown = true
      }
    }
    onExited: root.settleWpctl()
  }

  Process {
    id: wpctlWriter
    onExited: root.settleWpctl()
  }

  PwObjectTracker { objects: root.trackedNodes }
}
