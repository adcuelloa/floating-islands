pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette
import "../logic/ControlCenter.js" as Model

// Internal Wi-Fi detail page for the Control Center.
// Backed by Connectivity.qml's wifi provider: supports toggling the radio,
// connecting to known networks or disconnecting, and handing over to the full
// native omarchy.network panel for password prompts, hidden networks, DNS,
// or band selection.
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
  readonly property real preferredWidth: 0
  readonly property bool available: !!provider && provider.available === true && provider.blocked !== true
  readonly property bool on: !!provider && provider.on === true
  readonly property bool scanning: !!provider && provider.scanning === true
  readonly property var networks: provider && Array.isArray(provider.networks) ? provider.networks : []
  readonly property string status: Model.radioStatus(provider, pending !== null, failed)
  readonly property string statusText: status === "connected" && provider && provider.detail
    ? provider.detail
    : strings.t("controlCenter." + (status === "pending" ? "switching" : status))

  property var pending: null
  property bool asking: false
  property bool failed: false
  property string busySsid: ""
  property string busyMode: ""
  property string connectError: ""

  function triggerScan() {
    if (!root.on || !root.provider) return
    root.connectError = ""
    if (typeof root.provider.setScanning === "function") {
      root.provider.setScanning(false)
      root.provider.setScanning(true)
    }
    if (typeof root.provider.refresh === "function") root.provider.refresh()
  }

  function toggleRadio() {
    if (!root.available || root.pending !== null || !root.provider) return
    var target = !root.on
    root.failed = false
    root.pending = target
    root.asking = true
    confirm.restart()
    var life = root.life
    var asked = root.provider.request(target, function(ok) {
      if (!life.alive) return
      root.asking = false
      if (root.pending === null) return
      if (!ok) { root.pending = null; root.failed = true; confirm.stop() }
      else if (root.on === root.pending) { root.pending = null; confirm.stop() }
    })
    if (!asked) { root.asking = false; root.pending = null; root.failed = true; confirm.stop() }
  }

  function activateNetwork(net) {
    if (!net || !root.on || root.busySsid !== "") return
    root.connectError = ""
    if (net.connected && root.provider && typeof root.provider.disconnectNetwork === "function") {
      root.busyMode = "disconnect"
      root.busySsid = net.name
      var lifeD = root.life
      if (!root.provider.disconnectNetwork(function() { if (lifeD.alive) { root.busySsid = ""; root.busyMode = "" } })) {
        root.busySsid = ""
        root.busyMode = ""
      }
      return
    }
    if ((net.known || !net.secured) && root.provider && typeof root.provider.connectNetwork === "function") {
      root.busyMode = "connect"
      root.busySsid = net.name
      var lifeC = root.life
      var started = root.provider.connectNetwork(net.name, function(ok) {
        if (!lifeC.alive) return
        root.busySsid = ""
        root.busyMode = ""
        if (!ok) {
          if (root.panelId !== "") root.panelRequested(root.panelId)
          else root.connectError = root.strings.t("controlCenter.wifi.connectFailed")
        }
      })
      if (!started) {
        root.busySsid = ""
        root.busyMode = ""
      }
      return
    }
    // Secured unknown network: hand over to native panel for credentials.
    if (root.panelId !== "") root.panelRequested(root.panelId)
  }

  function controls() {
    var out = []
    if (radioToggle.enabled) out.push(radioToggle)
    if (scanButton.visible && scanButton.enabled) out.push(scanButton)
    for (var i = 0; i < netRepeater.count; i++) {
      var item = netRepeater.itemAt(i)
      if (item && item.visible && item.enabled) out.push(item)
    }
    if (moreButton.visible && moreButton.enabled) out.push(moreButton)
    return out
  }

  readonly property var life: ({ alive: true })
  Component.onDestruction: root.life.alive = false

  onOnChanged: {
    if (root.pending !== null && !root.asking && root.on === root.pending) {
      root.pending = null
      confirm.stop()
    }
    if (root.pending === null) root.failed = false
  }

  Timer {
    id: confirm
    interval: 25000
    onTriggered: if (root.pending !== null) { root.pending = null; root.failed = true }
  }

  spacing: Math.round(8 * s)

  // Radio header card.
  Rectangle {
    width: parent.width
    implicitHeight: radioRow.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Row {
      id: radioRow

      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(10 * root.s)

      Rectangle {
        id: radioToggle

        objectName: "wifiPageToggle"
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(36 * root.s)
        height: width
        radius: width / 2
        color: root.on
          ? (toggleMouse.pressed && root.available ? Palette.mix(root.theme.accent, root.theme.foreground, 0.16) : root.theme.accent)
          : (toggleMouse.pressed && root.available ? root.theme.pressed
          : (toggleMouse.containsMouse && root.available ? root.theme.hover : root.theme.raised))
        border.width: activeFocus && root.keyboardShown && !root.on ? Math.max(1, Math.round(1.5 * root.s)) : 0
        border.color: activeFocus && root.keyboardShown && !root.on ? root.theme.accent : "transparent"
        opacity: root.available ? 1 : 0.5
        enabled: root.available
        activeFocusOnTab: root.available

        Accessible.role: Accessible.CheckBox
        Accessible.checkable: root.available
        Accessible.checked: root.on
        Accessible.name: root.strings.t("controlCenter.wifi")
        Accessible.description: root.statusText
        Accessible.onPressAction: root.toggleRadio()
        Accessible.onToggleAction: root.toggleRadio()

        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggleRadio()
            event.accepted = true
          }
        }

        StrokeIcon {
          anchors.centerIn: parent
          icon: Icons.wifi
          size: Math.round(18 * root.s)
          color: root.on ? root.theme.accentForeground : (root.available ? root.theme.foreground : root.theme.muted)
        }

        Rectangle {
          anchors.fill: parent
          anchors.margins: Math.round(3 * root.s)
          radius: width / 2
          color: "transparent"
          border.width: Math.max(1, Math.round(1.5 * root.s))
          border.color: root.theme.accentForeground
          visible: radioToggle.activeFocus && root.keyboardShown && root.on
        }

        MouseArea {
          id: toggleMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.toggleRadio()
        }
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - radioToggle.width - parent.spacing)
        spacing: Math.round(2 * root.s)

        readonly property bool hasNetworkTitle: root.status === "connected" && !!root.provider && !!root.provider.detail
        readonly property string secondaryStatus: hasNetworkTitle
          ? (root.scanning
            ? (root.strings.t("controlCenter.connected") + " · " + root.strings.t("controlCenter.wifi.scanning"))
            : root.strings.t("controlCenter.connected"))
          : (root.on && root.scanning ? root.strings.t("controlCenter.wifi.scanning") : "")

        Text {
          objectName: "wifiPagePrimary"
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: parent.hasNetworkTitle ? String(root.provider.detail) : root.statusText
          color: root.status === "failed" ? root.theme.dangerText : root.theme.foreground
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(14 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        Text {
          objectName: "wifiPageStatus"
          visible: parent.secondaryStatus !== ""
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: parent.secondaryStatus
          color: parent.hasNetworkTitle ? root.theme.accent : root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
        }
      }
    }
  }

  // Networks list card.
  Rectangle {
    width: parent.width
    implicitHeight: netCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: netCol

      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Item {
        width: parent.width
        height: Math.max(netHeader.implicitHeight, scanButton.implicitHeight)

        Text {
          id: netHeader
          anchors.left: parent.left
          anchors.right: scanButton.visible ? scanButton.left : parent.right
          anchors.rightMargin: scanButton.visible ? Math.round(8 * root.s) : 0
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.scanning
            ? (root.strings.t("controlCenter.wifi.networks") + " · " + root.strings.t("controlCenter.wifi.scanning"))
            : root.strings.t("controlCenter.wifi.networks")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
          font.weight: Font.Medium
        }

        IslandButton {
          id: scanButton

          objectName: "wifiPageScan"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.on
          enabled: root.on && root.busySsid === ""
          theme: root.theme
          restColor: root.theme.raised
          minimumWidth: Math.round(24 * root.s)
          implicitHeight: Math.round(24 * root.s)
          horizontalPadding: 0
          radius: Math.round(8 * root.s)
          active: activeFocus && root.keyboardShown
          activeFocusOnTab: visible && enabled
          accessibleName: root.strings.t("controlCenter.wifi.scan")
          onClicked: function(button) { if (button === Qt.LeftButton) root.triggerScan() }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.triggerScan()
              event.accepted = true
            }
          }

          StrokeIcon {
            icon: Icons.refresh
            size: Math.round(13 * root.s)
            color: root.theme.secondaryText
          }
        }
      }

      Text {
        objectName: "wifiPageError"
        visible: root.connectError !== ""
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.connectError
        color: root.theme.dangerText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
      }

      Text {
        objectName: "wifiPageHint"
        visible: !root.on || root.networks.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: !root.on ? root.strings.t("controlCenter.wifi.offHint") : root.strings.t("controlCenter.wifi.noNetworks")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
      }

      Repeater {
        id: netRepeater

        model: root.on ? root.networks.slice(0, 8) : []

        IslandButton {
          id: netRow

          required property var modelData

          objectName: "wifiNet_" + modelData.name
          width: netCol.width
          theme: root.theme
          restColor: modelData.connected ? root.theme.accentSoft : root.theme.raised
          radius: Math.round(10 * root.s)
          horizontalPadding: Math.round(10 * root.s)
          contentSpacing: Math.round(8 * root.s)
          implicitHeight: Math.round(36 * root.s)
          enabled: root.busySsid === "" && (modelData.connected || modelData.known || !modelData.secured || root.panelId !== "")
          active: activeFocus && root.keyboardShown
          activeFocusOnTab: enabled
          accessibleName: modelData.name
          Accessible.description: modelData.connected
            ? root.strings.t("controlCenter.wifi.disconnect")
            : ((modelData.known || !modelData.secured) ? root.strings.t("controlCenter.wifi.connect") : root.strings.t("controlCenter.wifi.openPanel"))
          onClicked: function(button) { if (button === Qt.LeftButton) root.activateNetwork(netRow.modelData) }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.activateNetwork(netRow.modelData)
              event.accepted = true
            }
          }

          StrokeIcon {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            icon: netRow.modelData.connected ? Icons.check : Icons.wifi
            size: Math.round(15 * root.s)
            color: netRow.modelData.connected ? root.theme.accent : root.theme.secondaryText
          }

          Text {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            width: Math.max(0, netRow.width - 2 * netRow.horizontalPadding - Math.round(84 * root.s) - 3 * netRow.contentSpacing)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: netRow.modelData.name
            color: root.theme.foreground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: netRow.modelData.connected ? Font.DemiBold : Font.Normal
          }

          Item {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            width: Math.round(13 * root.s)
            height: width

            StrokeIcon {
              anchors.centerIn: parent
              visible: netRow.modelData.secured === true
              icon: Icons.lock
              size: Math.round(13 * root.s)
              color: root.theme.secondaryText
            }
          }

          Text {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            width: Math.round(52 * root.s)
            horizontalAlignment: Text.AlignRight
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.busySsid === netRow.modelData.name
              ? root.strings.t(root.busyMode === "disconnect" ? "controlCenter.wifi.disconnecting" : "controlCenter.wifi.connecting")
              : (netRow.modelData.signalStrength >= 0
                ? Math.round(netRow.modelData.signalStrength * 100 <= 100 && netRow.modelData.signalStrength <= 1 ? netRow.modelData.signalStrength * 100 : netRow.modelData.signalStrength) + "%"
                : "")
            color: root.theme.secondaryText
            font.family: root.busySsid === netRow.modelData.name ? root.theme.textFamily : root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }
        }
      }
    }
  }

  // Native omarchy.network handover for passwords, hidden networks, DNS, band.
  Rectangle {
    visible: root.panelId !== ""
    width: parent.width
    implicitHeight: moreButton.implicitHeight
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    IslandButton {
      id: moreButton

      objectName: "wifiOpenNative"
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
      accessibleName: root.strings.t("controlCenter.wifi.openPanel")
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
        text: root.strings.t("controlCenter.wifi.openPanel")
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
