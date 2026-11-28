import QtQuick
import "../theme/Icons.js" as Icons

// Shared theme-aware battery icon for both the bar (BatteryButton) and the
// Battery & Power panel hero card (ControlCenterPowerPage).
// Uses Lucide `battery-charging` while charging and Lucide `battery` + a
// proportional inner fill bar for all other states so stroke thickness,
// silhouette, and optical weight stay identical across every battery state.
Item {
  id: root

  // Output of ControlCenter.js batteryVisualState(...).
  property var visual: ({ visible: false, state: "unavailable", percent: 0, level: 0, charging: false, full: false, low: false, holding: false })
  property real size: 17
  property real strokeWidth: 1.75
  property color color: "white"
  property int colorDuration: 0

  readonly property bool charging: !!visual && visual.charging === true
  readonly property real level: visual ? Math.max(0, Math.min(1, Number(visual.level) || 0)) : 0
  readonly property real unit: size / 24
  readonly property real halfStroke: strokeWidth / 2
  readonly property real cavityWidth: Math.max(0, 16 - strokeWidth) * unit
  readonly property real cavityHeight: Math.max(0, 10 - strokeWidth) * unit

  implicitWidth: size
  implicitHeight: size

  StrokeIcon {
    id: chargingIcon

    objectName: "batteryChargingIcon"
    anchors.centerIn: parent
    visible: root.charging
    icon: Icons.batteryCharging
    size: root.size
    strokeWidth: root.strokeWidth
    color: root.color
  }

  Item {
    id: levelGlyph

    objectName: "batteryLevelGlyph"
    anchors.fill: parent
    visible: !root.charging

    // Lucide's body spans (2,7) to (18,17) with 2-unit corner arcs.
    // The inner edge is half a stroke inward. Crop the contour from the
    // right so partial charge retains the left corners and a straight edge.
    Item {
      id: fillBar

      objectName: "batteryLevelFill"
      x: parent.width / 2 + (-10 + root.halfStroke) * root.unit
      y: parent.height / 2 + (-5 + root.halfStroke) * root.unit
      width: root.cavityWidth * root.level
      height: root.cavityHeight
      clip: true
      visible: width > 0

      Rectangle {
        width: root.cavityWidth
        height: root.cavityHeight
        radius: Math.max(0, 2 - root.halfStroke) * root.unit
        color: root.color

        Behavior on color {
          enabled: root.colorDuration > 0
          ColorAnimation { duration: root.colorDuration }
        }
      }
    }

    StrokeIcon {
      anchors.centerIn: parent
      icon: Icons.battery
      size: root.size
      strokeWidth: root.strokeWidth
      color: root.color
    }
  }
}
