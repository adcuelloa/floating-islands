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

    StrokeIcon {
      anchors.centerIn: parent
      icon: Icons.battery
      size: root.size
      strokeWidth: root.strokeWidth
      color: root.color
    }

    Rectangle {
      id: fillBar

      objectName: "batteryLevelFill"
      readonly property real maxFillWidth: Math.max(2, Math.round(11.6 * root.unit))
      readonly property real minFillWidth: Math.max(2, Math.round(1.8 * root.unit))
      x: Math.round(4.0 * root.unit)
      y: Math.round(9.0 * root.unit)
      height: Math.max(2, Math.round(6.0 * root.unit))
      width: root.level > 0
        ? Math.min(maxFillWidth, Math.max(minFillWidth, Math.round(maxFillWidth * root.level)))
        : 0
      radius: Math.max(1, Math.round(1.0 * root.unit))
      color: root.color

      Behavior on color {
        enabled: root.colorDuration > 0
        ColorAnimation { duration: root.colorDuration }
      }
    }
  }
}
