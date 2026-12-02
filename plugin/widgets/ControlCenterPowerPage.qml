pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../logic/ControlCenter.js" as Model

// Internal Battery & Power detail page for the Control Center and direct
// BatteryPanel. Reuses PowerProfileAdapter (batteryInfo + omarchy-battery-status
// + power-profiles-daemon) and ControlCenterProfiles with full native parity
// (redundant native fallback button eliminated; omarchy.power remains hosted
// and summonable via shortcuts/IPC/All panels).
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
    : ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0, rateWatts: 0 })
  readonly property var details: provider && provider.batteryDetails ? provider.batteryDetails : null
  readonly property var visual: Model.batteryVisualState(battery)
  readonly property bool batteryPresent: visual.visible
  readonly property int percent: batteryPresent ? visual.percent : 0
  readonly property bool charging: visual.charging
  readonly property bool lowBattery: visual.low
  readonly property bool chargeRateFresh: !provider || provider.chargeRateFresh !== false
  readonly property bool holding: batteryPresent && !usingBattery && (visual.holding || (chargeRateFresh && !!details && details.holding === true))
  // Authoritative power-source model: never shadows `battery` and always agrees
  // with battery state + provider.source across AC disconnect/reconnect transitions.
  readonly property bool usingBattery: batteryPresent
    ? (battery.status === "discharging" || (battery.status !== "charging" && battery.status !== "full" && battery.status !== "holding" && !!provider && provider.source === "battery"))
    : (!!provider && provider.source === "battery")
  readonly property string durationText: {
    if (!batteryPresent || holding || visual.full) return ""
    if (details && details.time) {
      if ((charging && details.state === "charging") || (usingBattery && details.state === "discharging")) {
        return details.time
      }
    }
    return Model.formatDuration(battery.timeSeconds)
  }
  readonly property string stateLabel: {
    if (!batteryPresent) return strings.t("controlCenter.acPower")
    if (holding) return strings.t("controlCenter.batteryHolding")
    if (battery.status === "charging") return strings.t("controlCenter.charging")
    if (battery.status === "discharging") return lowBattery ? strings.t("controlCenter.batteryLow") : strings.t("controlCenter.discharging")
    if (battery.status === "full") return strings.t("controlCenter.batteryFull")
    return strings.t("controlCenter.pluggedIn")
  }
  readonly property string detailText: durationText !== "" ? (stateLabel + " · " + durationText) : stateLabel
  readonly property int limitPercent: details && details.limitPercent > 0 && details.limitPercent < 100 ? details.limitPercent : -1
  readonly property string capacitySummary: {
    if (!details) return ""
    let parts = []
    if (details.size) parts.push(details.size)
    if (details.cycles) parts.push(strings.t("controlCenter.power.cycles").arg(details.cycles))
    return parts.join(" · ")
  }

  function controls() {
    return profiles.controls()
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

          BatteryGlyph {
            visible: root.batteryPresent
            anchors.centerIn: parent
            visual: root.visual
            size: Math.round(19 * root.s)
            strokeWidth: 1.75
            color: root.charging ? root.theme.accentForeground : (root.lowBattery ? root.theme.dangerText : root.theme.foreground)
            colorDuration: root.theme.colorChange
          }

          StrokeIcon {
            visible: !root.batteryPresent
            anchors.centerIn: parent
            icon: Icons.power
            size: Math.round(18 * root.s)
            color: root.theme.foreground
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
          color: root.lowBattery ? root.theme.dangerText : root.theme.accent
        }

        // Subtle charge-limit tick marker when firmware reports an active charge threshold.
        Rectangle {
          objectName: "powerPageLimitMarker"
          visible: root.limitPercent > 0
          x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * root.limitPercent / 100) - Math.round(width / 2)))
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(2, Math.round(2 * root.s))
          height: Math.round(11 * root.s)
          radius: 1
          color: root.theme.foreground
          opacity: 0.7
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
            text: root.usingBattery ? root.strings.t("controlCenter.discharging") : root.strings.t("controlCenter.acPower")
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
            text: root.holding && root.details && root.details.threshold
              ? root.strings.t("controlCenter.power.chargeLimit")
              : (root.battery.rateWatts > 0
                ? root.strings.t("controlCenter.power.rate")
                : (root.charging ? root.strings.t("controlCenter.power.timeToFull") : root.strings.t("controlCenter.power.timeRemaining")))
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            objectName: "powerPageMetricValue"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.holding && root.details && root.details.threshold
              ? root.details.threshold
              : (root.battery.rateWatts > 0
                ? (root.battery.rateWatts.toFixed(1) + " W")
                : (root.durationText !== "" ? root.durationText : "—"))
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }
      }

      // Compact native capacity / cycle metadata when available from omarchy-battery-status.
      Row {
        objectName: "powerPageMetaRow"
        visible: root.batteryPresent && root.capacitySummary !== ""
        width: parent.width
        spacing: Math.round(8 * root.s)

        Text {
          textFormat: Text.PlainText
          text: root.strings.t("controlCenter.power.capacity")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
        }

        Text {
          objectName: "powerPageMetaValue"
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.spacing)
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.capacitySummary
          color: root.theme.secondaryText
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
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
}
