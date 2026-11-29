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

  // A glyph is centred on its ink, as Omarchy's OpticalGlyph centres the
  // native buttons' glyphs, not on its text box: a Nerd Font icon overhangs
  // its advance (the box Qt reports is the overhang, the alignment centres
  // the advance), and the line box adds the font's descent. The ink is the
  // glyph's tight outline from the font's own metrics, measured a hundred
  // times larger so whole-pixel rounding does not move its centre. The
  // glyph keeps its font size: only its position changes.
  readonly property int glyphPixelSize: Math.max(1, Math.round(root.size))
  readonly property int metricsScale: 100
  readonly property rect glyphInk: Qt.rect(glyphMetrics.tightBoundingRect.x / metricsScale,
    glyphMetrics.tightBoundingRect.y / metricsScale,
    glyphMetrics.tightBoundingRect.width / metricsScale,
    glyphMetrics.tightBoundingRect.height / metricsScale)

  TextMetrics {
    id: glyphMetrics
    font.family: glyphText.font.family
    font.pixelSize: root.glyphPixelSize * root.metricsScale
    text: root.glyph
  }

  // The same 24 x 24 frame the stroke icons are drawn in, centred the same
  // way, so a glyph and a stroke icon share one centre in any container.
  Item {
    width: 24
    height: 24
    anchors.centerIn: parent
    visible: root.glyph !== ""

    Text {
      id: glyphText
      objectName: "strokeIconGlyph"
      textFormat: Text.PlainText
      x: 12 - (root.glyphInk.x + root.glyphInk.width / 2)
      y: 12 - (baselineOffset + root.glyphInk.y + root.glyphInk.height / 2)
      text: root.glyph
      color: root.color
      font.family: root.shellFont ? root.shellFont.family : ""
      font.pixelSize: root.glyphPixelSize
    }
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
