import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// The default audio input, as Pipewire reports it: `source` follows
// Pipewire.defaultAudioSource, so plugging in a headset or switching inputs
// moves the control to the new device. The tracker binds the node so its mute
// state stays live. Nothing is tracked while inactive.
Scope {
  id: root

  property bool active: false
  readonly property var source: root.active ? Pipewire.defaultAudioSource : null
  readonly property bool available: !!source && source.ready === true && !!source.audio
  readonly property bool enabled: available && source.audio.muted !== true

  function setMicrophoneEnabled(on) {
    if (!available) return false
    source.audio.muted = !on
    return true
  }

  PwObjectTracker { objects: root.source ? [root.source] : [] }
}
