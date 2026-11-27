import QtQuick
import "../components"
import "../theme/Icons.js" as Icons

// The built-in display's brightness: a full-width thick capsule slider with
// an integrated sun icon and its label + percentage readout above the track.
// Without a supported output or device it is disabled and reads "unavailable".
Column {
  id: root

  required property var theme
  required property var strings
  // adapters/BrightnessAdapter.qml, or an object shaped like it; null reads
  // as unavailable.
  property var provider: null
  property bool keyboardShown: false

  readonly property real s: theme.m.scale
  readonly property bool available: !!provider && provider.available === true && provider.percent >= 0
  readonly property bool pending: available && provider.pending === true && provider.desired >= 0
  readonly property int observed: available ? provider.percent : -1
  readonly property int shown: pending ? provider.desired : observed
  readonly property string outcome: available ? String(provider.outcome || "") : ""

  readonly property string statusText: !available ? strings.t("controlCenter.unavailable")
    : (pending ? shown + "%"
    : (outcome === "failed" ? strings.t("controlCenter.failed")
    : (outcome === "unconfirmed" ? strings.t("controlCenter.unconfirmed")
    : observed + "%")))

  // The focusable controls, in order, for the view's arrow keys.
  function controls() { return root.available ? [slider] : [] }

  function ask(value) {
    if (root.available) root.provider.setPercent(Math.round(100 * value))
  }

  spacing: Math.round(6 * s)

  Item {
    width: parent.width
    height: Math.max(titleLabel.implicitHeight, label.implicitHeight)

    Text {
      id: titleLabel
      anchors.left: parent.left
      anchors.right: label.left
      anchors.rightMargin: Math.round(8 * root.s)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.strings.t("controlCenter.brightness")
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
    }

    Text {
      id: label

      objectName: "brightnessStatus"
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: root.statusText
      // As the audio level: foreground for ordinary text, muted only when unavailable.
      color: root.outcome === "failed" ? root.theme.dangerText : (root.available ? root.theme.foreground : root.theme.muted)
      font.family: root.theme.monoFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
    }
  }

  ControlCenterSlider {
    id: slider

    objectName: "brightnessSlider"
    width: parent.width
    theme: root.theme
    icon: Icons.brightness
    value: root.shown >= 0 ? root.shown / 100 : 0
    enabled: root.available
    keyboardShown: root.keyboardShown
    accessibleName: root.strings.t("controlCenter.brightness")
    valueText: root.pending ? root.statusText + ", " + root.strings.t("controlCenter.applying") : root.statusText
    onMoved: function(value) { root.ask(value) }
  }
}
