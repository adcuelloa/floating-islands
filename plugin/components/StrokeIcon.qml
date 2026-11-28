import QtQuick
import QtQuick.Shapes
import qs.Commons as Commons

// A 24 x 24 stroke icon from theme/Icons.js, drawn natively and scaled to
// `size` (stroke included, as the design's SVGs scale). An icon with a
// `glyph` is one of Omarchy's own indicator glyphs, drawn in the shell's font
// as the native button draws it.
Item {
  id: root

  property var icon: null
  property color color: "white"
  property real size: 18
  property real strokeWidth: icon && icon.strokeWidth ? icon.strokeWidth : 1.8

  implicitWidth: size
  implicitHeight: size

  readonly property string glyph: icon && typeof icon.glyph === "string" ? icon.glyph : ""
  // The shell's font, as native indicator buttons use (Style.font).
  readonly property var shellFont: Commons.Style.font

  Text {
    objectName: "strokeIconGlyph"
    anchors.centerIn: parent
    visible: root.glyph !== ""
    text: root.glyph
    color: root.color
    font.family: root.shellFont ? root.shellFont.family : ""
    font.pixelSize: Math.round(root.size)
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }

  Shape {
    visible: root.glyph === ""
    width: 24
    height: 24
    anchors.centerIn: parent
    scale: root.size / 24
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeColor: root.color
      strokeWidth: root.strokeWidth
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin

      PathSvg { path: root.icon ? root.icon.stroke : "" }
    }

    ShapePath {
      strokeWidth: -1
      strokeColor: "transparent"
      fillColor: root.icon && root.icon.fill ? root.color : "transparent"

      PathSvg { path: root.icon && root.icon.fill ? root.icon.fill : "M0 0" }
    }
  }
}
