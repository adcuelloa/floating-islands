import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette
import "../logic/ControlCenter.js" as Model

// One Samsung One UI-inspired icon-only Quick Settings circular toggle.
// Reads only what its Omarchy service reports: a press asks the service and
// the control reads "pending" until the service's state changes; if it has not
// changed after confirmTimeout, it reads "failed". No proxy reads "unavailable".
// Geometry stays strictly invariant across all state transitions; names and
// states are exposed via Accessible properties and hover/focus tooltip text.
Item {
  id: root

  required property var theme
  required property var strings
  required property string key
  property string kind: "toggle"
  // The service's first-party proxy, or null.
  property var proxy: null
  property int confirmTimeout: 3000
  property bool keyboardShown: false

  readonly property bool isToggle: kind === "toggle"
  readonly property bool available: proxy !== null && proxy !== undefined && proxy.available !== false
  readonly property bool on: Model.isOn(key, proxy)
  readonly property bool statusBusy: !isToggle && !!proxy && proxy.busy === true
  readonly property bool statusError: !isToggle && !!proxy && proxy.error === true
  readonly property bool lit: isToggle ? status === "on" : (available && on)
  // The state asked for and not yet reported (null when nothing is asked).
  property var pending: null
  property bool failed: false
  readonly property string status: isToggle ? Model.status(available, on, pending !== null, failed) : Model.status(available, on, statusBusy, statusError)
  readonly property string label: strings.t("controlCenter." + key)
  readonly property string statusText: {
    if (!available) return strings.t("controlCenter.unavailable")
    if (kind === "action") return strings.t("controlCenter.action.open")
    if (kind === "statusAction") {
      if (key === "reminder") {
        if (proxy && proxy.detail) return proxy.detail
        return on ? strings.t("controlCenter.reminder.active") : strings.t("controlCenter.reminder.none")
      }
      if (key === "screenRecording") {
        if (statusBusy) return strings.t("controlCenter.pending")
        if (statusError) return strings.t("controlCenter.failed")
        return on ? strings.t("controlCenter.screenRecording.active") : strings.t("controlCenter.screenRecording.idle")
      }
      if (key === "systemUpdate") {
        if (on) return strings.t("controlCenter.systemUpdate.available")
        return proxy && proxy.checked ? strings.t("controlCenter.systemUpdate.upToDate") : strings.t("controlCenter.systemUpdate.check")
      }
    }
    return strings.t("controlCenter." + status)
  }
  readonly property string tooltipText: label + " · " + statusText
  readonly property bool hovered: pointer.containsMouse
  readonly property bool tipActive: pointer.containsMouse || (root.activeFocus && root.keyboardShown)
  readonly property real s: theme.m.scale

  function activate() {
    if (!root.available) return
    if (!root.isToggle) {
      if (root.statusBusy) return
      if (root.proxy && typeof root.proxy.activate === "function") root.proxy.activate()
      return
    }
    if (root.pending !== null) return
    var target = !root.on
    root.failed = false
    if (!Model.request(root.key, root.proxy, target)) {
      root.failed = true
      return
    }
    // A service that applies the change at once has already reported it.
    if (root.on === target) return
    root.pending = target
    confirm.restart()
  }

  onOnChanged: {
    if (root.pending !== null && root.on === root.pending) {
      root.pending = null
      confirm.stop()
    }
    root.failed = false
  }

  Timer {
    id: confirm
    interval: root.confirmTimeout
    onTriggered: if (root.pending !== null) { root.pending = null; root.failed = true }
  }

  implicitWidth: Math.round(52 * s)
  implicitHeight: Math.round(52 * s)
  opacity: root.available ? 1 : 0.45
  activeFocusOnTab: root.available

  readonly property color iconInk: root.lit ? root.theme.accentForeground : (root.available ? root.theme.foreground : root.theme.muted)

  Accessible.role: root.isToggle ? Accessible.CheckBox : Accessible.Button
  Accessible.checkable: root.isToggle && root.available
  Accessible.checked: root.isToggle ? root.on : false
  Accessible.name: root.label
  Accessible.description: root.statusText
  Accessible.onPressAction: root.activate()
  Accessible.onToggleAction: root.activate()

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.activate()
      event.accepted = true
    }
  }

  // Compact circular stateful control disc.
  Rectangle {
    id: disc

    objectName: "tileCircle"
    anchors.centerIn: parent
    width: Math.round(44 * root.s)
    height: width
    radius: width / 2
    color: root.lit
      ? (pointer.pressed && root.available ? Palette.mix(root.theme.accent, root.theme.foreground, 0.16) : root.theme.accent)
      : (pointer.pressed && root.available ? root.theme.pressed
      : (pointer.containsMouse && root.available ? root.theme.hover : root.theme.raised))
    border.width: root.status === "failed" ? Math.max(1, Math.round(1.5 * root.s))
      : (root.status === "pending" ? Math.max(1, Math.round(1.5 * root.s))
      : (root.activeFocus && root.keyboardShown && !root.lit ? Math.max(1, Math.round(1.5 * root.s)) : 0))
    border.color: root.status === "failed" ? root.theme.dangerText
      : (root.status === "pending" ? (root.lit ? root.theme.accentForeground : root.theme.accent)
      : (root.activeFocus && root.keyboardShown && !root.lit ? root.theme.accent : "transparent"))
    scale: pointer.pressed && root.available ? 0.94 : 1

    Behavior on scale { NumberAnimation { duration: root.theme.fast; easing.type: Easing.OutCubic } }

    StrokeIcon {
      objectName: "tileIcon"
      anchors.centerIn: parent
      icon: (root.key === "microphone" && !root.on && root.available) ? Icons.microphoneOff : (Icons[root.key] || Icons.controlCenter)
      size: Math.round(19 * root.s)
      color: root.iconInk
    }

    // Inset focus ring when the circular disc is lit and keyboard-focused.
    Rectangle {
      objectName: "litFocusRing"
      anchors.fill: parent
      anchors.margins: Math.round(3 * root.s)
      radius: width / 2
      color: "transparent"
      border.width: Math.max(1, Math.round(1.5 * root.s))
      border.color: root.theme.accentForeground
      visible: root.activeFocus && root.keyboardShown && root.lit
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.activate()
  }
}
