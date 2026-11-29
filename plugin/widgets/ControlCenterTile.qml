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
  // Activated a native surface that takes over (Setup › Security): the
  // Control Center closes for it.
  signal handedOver()

  readonly property bool isToggle: kind === "toggle"
  readonly property bool available: proxy !== null && proxy !== undefined && proxy.available !== false
  readonly property bool on: Model.isOn(key, proxy)
  readonly property bool statusBusy: !isToggle && !!proxy && proxy.busy === true
  readonly property bool statusError: !isToggle && !!proxy && proxy.error === true
  // A status tile whose state was not read from its native authority.
  readonly property bool unknown: !isToggle && kind !== "action" && available && !Model.known(proxy)
  // What a click does now (logic/ControlCenter.js tileAction); "none" makes
  // an informative tile: no pointing hand, no press, a static text role.
  readonly property string action: Model.tileAction(key, proxy)
  readonly property bool actionable: available && action !== "none"
  // Active remote access and passwordless sudo use the dashboard's warning
  // presentation (the urgent tint and text), not the accent of an option.
  readonly property bool warning: (key === "remoteSession" || key === "passwordlessSudo") && available && on
  readonly property bool lit: isToggle ? status === "on" : (available && on && !warning)
  // The state asked for and not yet reported (null when nothing is asked).
  property var pending: null
  property bool failed: false
  readonly property string status: isToggle ? Model.status(available, on, pending !== null, failed) : Model.status(available, on, statusBusy, statusError, unknown)
  readonly property string label: strings.t("controlCenter." + key)
  // The control's name says the action where the action is the point:
  // Stop recording while recording, Disable passwordless sudo while granted.
  readonly property string accessibleLabel: action === "stop" ? strings.t("controlCenter.screenRecording.stop")
    : (action === "revoke" ? strings.t("controlCenter.passwordlessSudo.revoke") : label)
  readonly property string statusText: {
    if (!available) return strings.t("controlCenter.unavailable")
    if (kind === "action") return strings.t("controlCenter.action.open")
    if (statusBusy) return strings.t("controlCenter.pending")
    if (statusError) return strings.t("controlCenter.failed")
    if (unknown) return strings.t("controlCenter.unknown")
    if (key === "remoteSession") {
      const peers = proxy && Array.isArray(proxy.peers) ? proxy.peers : []
      if (!on) return strings.t("controlCenter.remoteSession.none")
      return peers.length > 0 ? strings.t("controlCenter.remoteSession.peers").arg(peers.join(", ")) : strings.t("controlCenter.remoteSession.active")
    }
    if (key === "passwordlessSudo") {
      return on ? strings.t("controlCenter.passwordlessSudo.active") : strings.t("controlCenter.passwordlessSudo.inactive")
    }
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
  readonly property string tooltipText: accessibleLabel + " · " + statusText
  readonly property bool hovered: pointer.containsMouse
  readonly property bool tipActive: pointer.containsMouse || (root.activeFocus && root.keyboardShown)
  readonly property real s: theme.m.scale

  function activate() {
    if (!root.actionable) return
    if (!root.isToggle) {
      if (root.statusBusy) return
      const action = root.action
      if (root.proxy && typeof root.proxy.activate === "function" && root.proxy.activate() && action === "setup") root.handedOver()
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
  // Informative tiles stay in the keyboard order so their state can be read.
  activeFocusOnTab: root.available

  readonly property color iconInk: root.lit ? root.theme.accentForeground
    : (root.warning ? root.theme.dangerText : (root.available && !root.unknown ? root.theme.foreground : root.theme.muted))

  Accessible.role: root.isToggle ? Accessible.CheckBox : (root.actionable ? Accessible.Button : Accessible.StaticText)
  Accessible.checkable: root.isToggle && root.available
  Accessible.checked: root.isToggle ? root.on : false
  Accessible.name: root.accessibleLabel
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
      ? (pointer.pressed && root.actionable ? Palette.mix(root.theme.accent, root.theme.foreground, 0.16) : root.theme.accent)
      : (root.warning ? Palette.withAlpha(root.theme.dangerText, pointer.pressed && root.actionable ? 0.26 : 0.16)
      : (pointer.pressed && root.actionable ? root.theme.pressed
      : (pointer.containsMouse && root.actionable ? root.theme.hover : root.theme.raised)))
    border.width: root.status === "failed" || root.status === "pending" || root.status === "unknown"
      || (root.activeFocus && root.keyboardShown && !root.lit) ? Math.max(1, Math.round(1.5 * root.s)) : 0
    border.color: root.status === "failed" ? root.theme.dangerText
      : (root.status === "pending" ? (root.lit ? root.theme.accentForeground : root.theme.accent)
      : (root.activeFocus && root.keyboardShown && !root.lit ? root.theme.accent
      : (root.status === "unknown" ? root.theme.muted : "transparent")))
    scale: pointer.pressed && root.actionable ? 0.94 : 1

    Behavior on scale { NumberAnimation { duration: root.theme.fast; easing.type: Easing.OutCubic } }

    StrokeIcon {
      objectName: "tileIcon"
      anchors.centerIn: parent
      icon: root.action === "stop" ? Icons.stop
        : ((root.key === "microphone" && !root.on && root.available) ? Icons.microphoneOff : (Icons[root.key] || Icons.controlCenter))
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
    cursorShape: root.actionable ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.activate()
  }
}
