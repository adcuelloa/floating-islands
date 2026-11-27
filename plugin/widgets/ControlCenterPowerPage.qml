pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../logic/ControlCenter.js" as Model

// Internal Battery & Power detail page for the Control Center.
// Reuses PowerProfileAdapter (batteryInfo + power-profiles-daemon) and
// ControlCenterProfiles, with a clean AC-power fallback on desktops without
// a battery and optional handover to the full native omarchy.power panel.
Column {
  id: root

  required property var theme
  required property var strings
  property var provider: null
  property string panelId: ""
  property bool keyboardShown: false

  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property real cardPadding: Math.round(12 * s)
  readonly property real preferredWidth: Math.ceil(profiles.naturalWidth + 2 * cardPadding)
  readonly property var battery: provider && provider.batteryInfo
    ? provider.batteryInfo
    : ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0 })
  readonly property bool batteryPresent: battery.present === true
  readonly property int percent: batteryPresent ? battery.percent : 0
  readonly property bool charging: batteryPresent && battery.charging === true
  readonly property bool onBattery: !!provider && provider.onBattery === true
  readonly property string durationText: batteryPresent ? Model.formatDuration(battery.timeSeconds) : ""
  readonly property string stateLabel: {
    if (!batteryPresent) return strings.t("controlCenter.acPower")
    if (battery.status === "charging") return strings.t("controlCenter.charging")
    if (battery.status === "discharging") return strings.t("controlCenter.discharging")
    if (battery.status === "full") return strings.t("controlCenter.batteryFull")
    return strings.t("controlCenter.pluggedIn")
  }
  readonly property string detailText: durationText !== "" ? (stateLabel + " · " + durationText) : stateLabel

  function controls() {
    var out = profiles.controls()
    if (moreButton.visible && moreButton.enabled) out.push(moreButton)
    return out
  }

  function selectedProfileControl() {
    return profiles.selectedControl()
  }

  spacing: Math.round(8 * s)

  // Battery / Power status hero card.
  Rectangle {
    id: statusCard

    width: parent.width
    implicitHeight: statusCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: statusCol

      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Row {
        width: parent.width
        spacing: Math.round(10 * root.s)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.round(36 * root.s)
          height: width
          radius: width / 2
          color: root.charging ? root.theme.accent : root.theme.raised

          StrokeIcon {
            anchors.centerIn: parent
            icon: root.batteryPresent ? (root.charging ? Icons.batteryCharging : Icons.battery) : Icons.power
            size: Math.round(18 * root.s)
            color: root.charging ? root.theme.accentForeground : root.theme.foreground
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - Math.round(36 * root.s) - parent.spacing)
          spacing: Math.round(2 * root.s)

          Text {
            objectName: "powerPageHeadline"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.batteryPresent ? (root.percent + "%") : root.strings.t("controlCenter.power")
            color: root.theme.foreground
            font.family: root.batteryPresent ? root.theme.monoFamily : root.theme.textFamily
            font.pixelSize: Math.round((root.batteryPresent ? 20 : 15) * root.theme.fontScale)
            font.weight: Font.DemiBold
          }

          Text {
            objectName: "powerPageStatus"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.batteryPresent
              ? root.detailText
              : (root.strings.t("controlCenter.powerSource") + ": " + root.strings.t("controlCenter.acPower"))
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
          }
        }
      }

      Rectangle {
        visible: root.batteryPresent
        width: parent.width
        height: Math.round(7 * root.s)
        radius: height / 2
        color: root.theme.raised

        Rectangle {
          width: root.batteryPresent
            ? Math.max(root.percent > 0 ? parent.height : 0, Math.round(parent.width * Math.max(0, Math.min(100, root.percent)) / 100))
            : 0
          height: parent.height
          radius: parent.radius
          color: root.theme.accent
        }
      }

      Row {
        objectName: "powerPageStats"
        visible: root.batteryPresent
        width: parent.width
        spacing: Math.round(12 * root.s)

        Column {
          width: (parent.width - parent.spacing) / 2
          spacing: Math.round(2 * root.s)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.strings.t("controlCenter.powerSource")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            objectName: "powerPageSourceValue"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.onBattery ? root.strings.t("controlCenter.discharging") : root.strings.t("controlCenter.acPower")
            color: root.theme.foreground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        Column {
          width: (parent.width - parent.spacing) / 2
          spacing: Math.round(2 * root.s)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.battery.rateWatts > 0
              ? root.strings.t("controlCenter.power.rate")
              : (root.charging ? root.strings.t("controlCenter.power.timeToFull") : root.strings.t("controlCenter.power.timeRemaining"))
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            objectName: "powerPageMetricValue"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.battery.rateWatts > 0
              ? (root.battery.rateWatts.toFixed(1) + " W")
              : (root.durationText !== "" ? root.durationText : "—")
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }
      }
    }
  }

  // Power Profile selector card.
  Rectangle {
    id: profilesCard

    objectName: "powerProfilesCard"
    width: parent.width
    implicitHeight: profiles.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    ControlCenterProfiles {
      id: profiles

      objectName: "profilesControl"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      theme: root.theme
      strings: root.strings
      provider: root.provider
      keyboardShown: root.keyboardShown
    }
  }

  // Native omarchy.power handover when hosted.
  Rectangle {
    visible: root.panelId !== ""
    width: parent.width
    implicitHeight: moreButton.implicitHeight
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    IslandButton {
      id: moreButton

      objectName: "powerOpenNative"
      width: parent.width
      visible: root.panelId !== ""
      theme: root.theme
      restColor: "transparent"
      radius: Math.round(16 * root.s)
      horizontalPadding: root.cardPadding
      contentSpacing: Math.round(10 * root.s)
      implicitHeight: Math.round(38 * root.s)
      active: activeFocus && root.keyboardShown
      activeFocusOnTab: visible
      accessibleName: root.strings.t("controlCenter.power.openPanel")
      onClicked: function(button) { if (button === Qt.LeftButton) root.panelRequested(root.panelId) }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.panelRequested(root.panelId)
          event.accepted = true
        }
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: moreButton.width - 2 * moreButton.horizontalPadding - Math.round(16 * root.s) - moreButton.contentSpacing
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.strings.t("controlCenter.power.openPanel")
        color: root.theme.foreground
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(13 * root.theme.fontScale)
        font.weight: Font.Medium
      }

      StrokeIcon {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: Icons.chevron
        size: Math.round(15 * root.s)
        color: root.theme.secondaryText
      }
    }
  }
}
