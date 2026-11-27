import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../logic/ControlCenter.js" as Model

// Battery & Power card for the Control Center dashboard.
// Reads native UPower.displayDevice state from PowerProfileAdapter without
// polling; clicking anywhere on the card opens the Battery & Power detail page.
Rectangle {
  id: root

  required property var theme
  required property var strings
  // adapters/PowerProfileAdapter.qml (or stub with .batteryInfo), or null.
  property var provider: null
  property string panelId: ""
  property bool hasDetail: true
  property bool keyboardShown: false
  // "card" (full top-row card) | "compact" (slim pill/badge with Battery & Power access).
  property string variant: "card"
  readonly property bool isCompact: variant === "compact"

  signal detailRequested()
  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property var battery: provider && provider.batteryInfo ? provider.batteryInfo : ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0 })
  readonly property bool available: battery.present === true
  readonly property int percent: available ? battery.percent : 0
  readonly property bool charging: available && battery.charging === true
  readonly property string durationText: available ? Model.formatDuration(battery.timeSeconds) : ""
  readonly property string stateLabel: {
    if (!available) return strings.t("controlCenter.unavailable")
    if (battery.status === "charging") return strings.t("controlCenter.charging")
    if (battery.status === "discharging") return strings.t("controlCenter.discharging")
    if (battery.status === "full") return strings.t("controlCenter.batteryFull")
    return strings.t("controlCenter.pluggedIn")
  }
  readonly property string detailText: durationText !== "" ? (stateLabel + " · " + durationText) : stateLabel
  readonly property real cardPadding: Math.round(10 * s)

  function openDetail() {
    if (!root.hasDetail) return
    root.detailRequested()
    if (root.panelId !== "") root.panelRequested(root.panelId)
  }

  function controls() {
    return root.hasDetail ? [root] : []
  }

  implicitWidth: Math.round((isCompact ? 110 : 140) * s)
  implicitHeight: isCompact
    ? Math.ceil(compactRow.implicitHeight + 2 * Math.round(6 * s))
    : Math.ceil(contentCol.naturalHeight + 2 * cardPadding)
  radius: Math.round((isCompact ? 12 : 16) * s)
  color: pointer.pressed && root.hasDetail ? theme.pressed
    : (pointer.containsMouse && root.hasDetail ? theme.hover : theme.surface)
  border.width: activeFocus && root.keyboardShown ? Math.max(1, Math.round(1.5 * s)) : 0
  border.color: activeFocus && root.keyboardShown ? theme.accent : "transparent"
  activeFocusOnTab: root.hasDetail

  Accessible.role: Accessible.Button
  Accessible.name: strings.t("controlCenter.more.power")
  Accessible.description: available ? (percent + "%, " + detailText) : stateLabel
  Accessible.onPressAction: root.openDetail()

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.openDetail()
      event.accepted = true
    }
  }

  Item {
    id: contentCol

    visible: !root.isCompact
    anchors.fill: parent
    anchors.margins: root.cardPadding

    Row {
      id: topHeader
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      spacing: Math.round(6 * root.s)

      StrokeIcon {
        anchors.verticalCenter: parent.verticalCenter
        icon: root.charging ? Icons.batteryCharging : Icons.battery
        size: Math.round(15 * root.s)
        color: root.charging ? root.theme.accent : root.theme.secondaryText
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - Math.round(15 * root.s) - parent.spacing)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.strings.t("controlCenter.battery")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
        font.weight: Font.Medium
      }
    }

    Column {
      id: readoutCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.verticalCenterOffset: Math.round(2 * root.s)
      spacing: Math.round(2 * root.s)

      Text {
        objectName: "batteryPercent"
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.available ? (root.percent + "%") : "--"
        color: root.theme.foreground
        font.family: root.theme.monoFamily
        font.pixelSize: Math.round(20 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }

      Text {
        objectName: "batteryStatus"
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.detailText
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
      }
    }

    Rectangle {
      id: chargeTrack
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: Math.round(6 * root.s)
      radius: height / 2
      color: root.theme.raised

      Rectangle {
        width: root.available ? Math.max(root.percent > 0 ? parent.height : 0, Math.round(parent.width * Math.max(0, Math.min(100, root.percent)) / 100)) : 0
        height: parent.height
        radius: parent.radius
        color: root.theme.accent
      }
    }

    // Provide naturalHeight for layout matching when not stretched.
    readonly property real naturalHeight: topHeader.implicitHeight + readoutCol.implicitHeight + chargeTrack.height + 2 * Math.round(10 * root.s)
  }

  Row {
    id: compactRow

    objectName: "batteryCompact"
    visible: root.isCompact
    anchors.centerIn: parent
    spacing: Math.round(6 * root.s)

    StrokeIcon {
      anchors.verticalCenter: parent.verticalCenter
      icon: root.charging ? Icons.batteryCharging : Icons.battery
      size: Math.round(14 * root.s)
      color: root.charging ? root.theme.accent : root.theme.secondaryText
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.available ? (root.percent + "%") : "--"
      color: root.theme.foreground
      font.family: root.theme.monoFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: Font.DemiBold
    }

    StrokeIcon {
      visible: root.hasDetail
      anchors.verticalCenter: parent.verticalCenter
      icon: Icons.chevron
      size: Math.round(12 * root.s)
      color: root.theme.secondaryText
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    enabled: root.hasDetail
    hoverEnabled: true
    cursorShape: root.hasDetail ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.openDetail()
  }
}
