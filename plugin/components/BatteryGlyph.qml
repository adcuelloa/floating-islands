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
  // The usable inner cavity of Lucide's body, inside the stroke.
  readonly property real cavityWidth: Math.max(0, 16 - strokeWidth) * unit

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

    // Lucide's body is the rounded rectangle (2,7)-(18,17), radius 2, drawn
    // as a stroke centred on that contour. Its usable cavity starts half a
    // stroke inside. The fill is that same contour, drawn beneath the opaque
    // stroke, so the stroke's own inner edge is the only visible boundary:
    // the cavity is filled to it on every side, whatever the scale or pixel
    // phase, with no antialiasing seam between two edges that meet. Nothing
    // reaches past the stroke's centre line, so the outline and terminal
    // keep their silhouette.
    //
    // The charge level crops the fill from the right with a straight edge
    // at its share of the cavity's width. The crop spans the glyph's full
    // height and starts at its left edge: an axis-aligned clip is a scissor
    // snapped to device pixels, so only the level edge is ever cut, never the
    // cavity's top, bottom or left. At 100% nothing is cut.
    Item {
      id: fillBar

      objectName: "batteryLevelFill"
      readonly property real cavityLeft: parent.width / 2 + (-10 + root.halfStroke) * root.unit
      readonly property real levelEdge: cavityLeft + root.cavityWidth * root.level

      width: root.level >= 1 ? parent.width : levelEdge
      height: parent.height
      clip: root.level < 1
      visible: root.level > 0

      Rectangle {
        objectName: "batteryLevelBody"
        x: fillBar.parent.width / 2 - 10 * root.unit
        y: fillBar.parent.height / 2 - 5 * root.unit
        width: 16 * root.unit
        height: 10 * root.unit
        radius: 2 * root.unit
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
