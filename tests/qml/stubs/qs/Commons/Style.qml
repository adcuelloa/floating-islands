pragma Singleton
import QtQuick

// Test double of Omarchy's Commons.Style: the members the bar reads.
QtObject {
  id: root
  property bool reduceMotion: false
  property real fontScale: 1
  property int fontBaseSize: 12
  // Half of Hyprland gaps_out, as Omarchy derives it.
  property int gapsOut: 5
  readonly property var easeOut: [0.23, 1.0, 0.32, 1.0, 1.0, 1.0]
  readonly property QtObject spacing: QtObject { property real scale: 1 }
  readonly property QtObject font: QtObject {
    property string family: "monospace"
    property int body: 12
  }
  readonly property QtObject bar: QtObject {
    property int sizeHorizontal: 32
    property int iconSlot: 24
    property int statusSlot: 24
    property int iconCanvas: 18
    property int iconSize: 14
    property int iconFont: 16
  }
  function spaceReal(value) { return value * root.spacing.scale }
  function space(value) { return Math.round(spaceReal(value)) }
  function duration(ms) { return root.reduceMotion ? 0 : ms }
}
