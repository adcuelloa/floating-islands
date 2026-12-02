pragma Singleton
import QtQuick

// Stands in for Quickshell's Pipewire singleton: tests set the default sink/source/nodes.
QtObject {
  property var defaultAudioSink: null
  property var defaultAudioSource: null
  property var preferredDefaultAudioSink: null
  property var preferredDefaultAudioSource: null
  property var nodes: ({ values: [] })
  property var linkGroups: ({ values: [] })
}
