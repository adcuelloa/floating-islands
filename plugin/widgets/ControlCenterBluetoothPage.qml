pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette
import "../logic/ControlCenter.js" as Model

// Internal Bluetooth detail page for the Control Center.
// Backed by Connectivity.qml's bluetooth provider: toggles adapter power,
// scopes discovery to the open detail page, lists connected/known/available
// devices, connects/disconnects/pairs/forgets via safe omarchy-bluetooth calls,
// and retains native omarchy.bluetooth handover for advanced pairing or PINs.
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
  readonly property var connectedDevices: provider && Array.isArray(provider.connectedDevices) ? provider.connectedDevices : []
  readonly property var knownDevices: provider && Array.isArray(provider.knownDevices) ? provider.knownDevices : []
  readonly property var discoveredDevices: provider && Array.isArray(provider.discoveredDevices) ? provider.discoveredDevices : []
  readonly property string status: Model.radioStatus(provider, pending !== null, failed)
  readonly property string statusText: status === "connected" && provider && provider.detail
    ? provider.detail
    : strings.t("controlCenter." + (status === "pending" ? "switching" : status))

  property var pending: null
  property bool asking: false
  property bool failed: false
  property string busyAddress: ""
  property string busyMode: ""
  property string actionError: ""

  function triggerScan() {
    if (!root.on || !root.provider) return
    root.actionError = ""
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
    root.actionError = ""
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

  function runAction(address, mode, fn, fallbackToPanel) {
    if (!address || !root.on || root.busyAddress !== "" || typeof fn !== "function") return
    root.actionError = ""
    root.busyMode = mode
    root.busyAddress = address
    var life = root.life
    var started = fn(address, function(ok) {
      if (!life.alive) return
      root.busyAddress = ""
      root.busyMode = ""
      if (!ok) {
        if (fallbackToPanel && root.panelId !== "") root.panelRequested(root.panelId)
        else root.actionError = root.strings.t("controlCenter.bluetooth.actionFailed")
      }
    })
    if (!started) {
      root.busyAddress = ""
      root.busyMode = ""
    }
  }

  function activateDevice(dev, section) {
    if (!dev || !dev.address || !root.provider) return
    if (section === "connected" || dev.connected) {
      root.runAction(dev.address, "disconnect", root.provider.disconnectDevice, false)
    } else if (section === "known" || dev.paired || dev.bonded || dev.trusted) {
      root.runAction(dev.address, "connect", root.provider.connectDevice, false)
    } else {
      root.runAction(dev.address, "pair", root.provider.pairDevice, true)
    }
  }

  function forgetDevice(dev) {
    if (!dev || !dev.address || !root.provider) return
    root.runAction(dev.address, "forget", root.provider.forgetDevice, false)
  }

  function deviceStatusLabel(dev, section) {
    if (!dev) return ""
    if (root.busyAddress === dev.address) {
      if (root.busyMode === "disconnect") return root.strings.t("controlCenter.bluetooth.disconnecting")
      if (root.busyMode === "forget") return root.strings.t("controlCenter.bluetooth.forgetting")
      if (root.busyMode === "pair") return root.strings.t("controlCenter.bluetooth.pairing")
      return root.strings.t("controlCenter.bluetooth.connecting")
    }
    if (section === "connected") {
      if (dev.batteryAvailable && dev.battery >= 0) {
        return root.strings.t("controlCenter.connected") + " · " + dev.battery + "%"
      }
      return root.strings.t("controlCenter.connected")
    }
    if (section === "known") return root.strings.t("controlCenter.bluetooth.saved")
    return root.strings.t("controlCenter.bluetooth.pair")
  }

  function controls() {
    var out = []
    var i
    if (radioToggle.enabled) out.push(radioToggle)
    if (scanButton.visible && scanButton.enabled) out.push(scanButton)
    for (i = 0; i < connectedRepeater.count; i++) {
      var cr = connectedRepeater.itemAt(i) as DeviceRowItem
      if (cr && cr.visible) {
        if (cr.mainButton && cr.mainButton.enabled) out.push(cr.mainButton)
        if (cr.forgetButton && cr.forgetButton.visible && cr.forgetButton.enabled) out.push(cr.forgetButton)
      }
    }
    for (i = 0; i < knownRepeater.count; i++) {
      var kr = knownRepeater.itemAt(i) as DeviceRowItem
      if (kr && kr.visible) {
        if (kr.mainButton && kr.mainButton.enabled) out.push(kr.mainButton)
        if (kr.forgetButton && kr.forgetButton.visible && kr.forgetButton.enabled) out.push(kr.forgetButton)
      }
    }
    for (i = 0; i < discoveredRepeater.count; i++) {
      var dr = discoveredRepeater.itemAt(i) as DeviceRowItem
      if (dr && dr.visible && dr.mainButton && dr.mainButton.enabled) out.push(dr.mainButton)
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

  component DeviceRowItem: Item {
    id: rowRoot

    required property var dev
    required property string section
    required property bool allowForget

    readonly property alias mainButton: rowBtn
    readonly property alias forgetButton: forgetBtn
    readonly property bool isBusy: root.busyAddress === dev.address
    readonly property bool isConnected: section === "connected"
    readonly property real rowSpacing: Math.round(6 * root.s)

    width: parent ? parent.width : 0
    implicitHeight: rowBtn.implicitHeight
    height: implicitHeight

    IslandButton {
      id: rowBtn

      objectName: "btDevice_" + rowRoot.section + "_" + rowRoot.dev.address
      anchors.left: parent.left
      width: rowRoot.allowForget ? parent.width - forgetBtn.width - rowRoot.rowSpacing : parent.width
      theme: root.theme
      restColor: rowRoot.isConnected ? root.theme.accentSoft : root.theme.raised
      radius: Math.round(10 * root.s)
      horizontalPadding: Math.round(10 * root.s)
      reachSide: 0
      contentSpacing: Math.round(8 * root.s)
      implicitHeight: Math.round(38 * root.s)
      active: activeFocus && root.keyboardShown
      activeFocusOnTab: true
      enabled: root.busyAddress === "" || rowRoot.isBusy
      accessibleName: rowRoot.dev.label + " · " + root.deviceStatusLabel(rowRoot.dev, rowRoot.section)
      onClicked: function(button) { if (button === Qt.LeftButton) root.activateDevice(rowRoot.dev, rowRoot.section) }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.activateDevice(rowRoot.dev, rowRoot.section)
          event.accepted = true
        }
      }

      StrokeIcon {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: rowRoot.isConnected ? Icons.check : Icons.bluetooth
        size: Math.round(14 * root.s)
        color: rowRoot.isConnected ? root.theme.accent : root.theme.secondaryText
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: Math.max(0, rowBtn.width - 2 * rowBtn.horizontalPadding - Math.round(18 * root.s) - rowBtn.contentSpacing * 2 - stateTag.implicitWidth)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: rowRoot.dev.label
        color: root.theme.foreground
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
        font.weight: rowRoot.isConnected ? Font.DemiBold : Font.Medium
      }

      Text {
        id: stateTag
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        textFormat: Text.PlainText
        text: root.deviceStatusLabel(rowRoot.dev, rowRoot.section)
        color: rowRoot.isConnected ? root.theme.accent : root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
      }
    }

    IslandButton {
      id: forgetBtn

      objectName: "btForget_" + rowRoot.dev.address
      visible: rowRoot.allowForget
      anchors.right: parent.right
      width: visible ? Math.round(34 * root.s) : 0
      minimumWidth: Math.round(34 * root.s)
      implicitHeight: Math.round(38 * root.s)
      horizontalPadding: 0
      reachSide: 0
      theme: root.theme
      restColor: root.theme.raised
      radius: Math.round(10 * root.s)
      active: activeFocus && root.keyboardShown
      activeFocusOnTab: visible
      enabled: visible && (root.busyAddress === "" || rowRoot.isBusy)
      accessibleName: root.strings.t("controlCenter.bluetooth.forgetDevice").arg(rowRoot.dev.label)
      onClicked: function(button) { if (button === Qt.LeftButton) root.forgetDevice(rowRoot.dev) }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.forgetDevice(rowRoot.dev)
          event.accepted = true
        }
      }

      StrokeIcon {
        icon: Icons.forget
        size: Math.round(14 * root.s)
        color: root.theme.secondaryText
      }
    }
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

        objectName: "bluetoothPageToggle"
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(36 * root.s)
        height: width
        radius: width / 2
        color: root.on
          ? (togglePointer.pressed && root.available ? Palette.mix(root.theme.accent, root.theme.foreground, 0.16) : root.theme.accent)
          : (togglePointer.pressed && root.available ? root.theme.pressed
          : (togglePointer.containsMouse && root.available ? root.theme.hover : root.theme.raised))
        border.width: activeFocus && root.keyboardShown && !root.on ? Math.max(1, Math.round(1.5 * root.s))
          : (root.status === "failed" && !root.on ? 1 : 0)
        border.color: activeFocus && root.keyboardShown && !root.on ? root.theme.accent
          : (root.status === "failed" && !root.on ? root.theme.dangerText : "transparent")
        opacity: root.available ? 1 : 0.5
        enabled: root.available
        activeFocusOnTab: root.available

        Accessible.role: Accessible.CheckBox
        Accessible.checkable: root.available
        Accessible.checked: root.on
        Accessible.name: root.strings.t("controlCenter.bluetooth")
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
          icon: Icons.bluetooth
          size: Math.round(17 * root.s)
          color: root.on ? root.theme.accentForeground
            : (root.available ? root.theme.foreground : root.theme.muted)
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
          id: togglePointer
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.toggleRadio()
        }
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - radioToggle.width - (scanButton.visible ? scanButton.width + parent.spacing : 0) - parent.spacing
        spacing: Math.round(2 * root.s)

        readonly property bool hasDeviceTitle: root.status === "connected" && !!root.provider && !!root.provider.detail
        readonly property string secondaryStatus: hasDeviceTitle
          ? (root.scanning
            ? (root.strings.t("controlCenter.connected") + " · " + root.strings.t("controlCenter.bluetooth.scanning"))
            : root.strings.t("controlCenter.connected"))
          : (root.on && root.scanning ? root.strings.t("controlCenter.bluetooth.scanning") : "")

        Text {
          objectName: "bluetoothPagePrimary"
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: parent.hasDeviceTitle ? String(root.provider.detail) : root.statusText
          color: root.status === "failed" || root.status === "blocked" ? root.theme.dangerText : root.theme.foreground
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(13 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        Text {
          objectName: "bluetoothPageStatus"
          visible: parent.secondaryStatus !== ""
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: parent.secondaryStatus
          color: parent.hasDeviceTitle ? root.theme.accent : root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
        }
      }

      IslandButton {
        id: scanButton

        objectName: "bluetoothScanButton"
        anchors.verticalCenter: parent.verticalCenter
        visible: root.on
        minimumWidth: Math.round(32 * root.s)
        implicitHeight: Math.round(32 * root.s)
        horizontalPadding: 0
        radius: Math.round(16 * root.s)
        theme: root.theme
        restColor: root.theme.raised
        active: activeFocus && root.keyboardShown
        activeFocusOnTab: visible
        accessibleName: root.strings.t(root.scanning ? "controlCenter.bluetooth.scanning" : "controlCenter.bluetooth.scan")
        onClicked: function(button) { if (button === Qt.LeftButton) root.triggerScan() }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.triggerScan()
            event.accepted = true
          }
        }

        StrokeIcon {
          icon: Icons.refresh
          size: Math.round(15 * root.s)
          color: root.scanning ? root.theme.accent : root.theme.foreground
        }
      }
    }
  }

  // Error notice when a device action fails.
  Rectangle {
    visible: root.actionError !== ""
    width: parent.width
    implicitHeight: errText.implicitHeight + 2 * Math.round(8 * root.s)
    radius: Math.round(12 * root.s)
    color: Palette.withAlpha(root.theme.dangerText, 0.14)

    Text {
      id: errText
      anchors.fill: parent
      anchors.margins: Math.round(8 * root.s)
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: root.actionError
      color: root.theme.dangerText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
    }
  }

  // Off / unavailable hint card.
  Rectangle {
    visible: !root.on
    width: parent.width
    implicitHeight: offText.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Text {
      id: offText
      anchors.fill: parent
      anchors.margins: root.cardPadding
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: root.available ? root.strings.t("controlCenter.bluetooth.offHint") : root.statusText
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
    }
  }

  // Connected devices card.
  Rectangle {
    visible: root.on && root.connectedDevices.length > 0
    width: parent.width
    implicitHeight: connectedCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: connectedCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("controlCenter.connected")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }

      Repeater {
        id: connectedRepeater
        model: root.connectedDevices
        delegate: DeviceRowItem {
          required property var modelData
          dev: modelData
          section: "connected"
          allowForget: true
        }
      }
    }
  }

  // Paired / Known devices card.
  Rectangle {
    visible: root.on && root.knownDevices.length > 0
    width: parent.width
    implicitHeight: knownCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: knownCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("controlCenter.bluetooth.paired")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }

      Repeater {
        id: knownRepeater
        model: root.knownDevices
        delegate: DeviceRowItem {
          required property var modelData
          dev: modelData
          section: "known"
          allowForget: true
        }
      }
    }
  }

  // Discovered / Available devices card (or empty state when nothing found).
  Rectangle {
    visible: root.on && (root.discoveredDevices.length > 0 || (root.connectedDevices.length === 0 && root.knownDevices.length === 0))
    width: parent.width
    implicitHeight: discoveredCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: discoveredCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Row {
        width: parent.width
        spacing: Math.round(6 * root.s)

        Text {
          width: parent.width - scanTag.implicitWidth - parent.spacing
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.strings.t("controlCenter.bluetooth.available")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        Text {
          id: scanTag
          visible: root.scanning
          textFormat: Text.PlainText
          text: root.strings.t("controlCenter.bluetooth.scanning")
          color: root.theme.accent
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
        }
      }

      Text {
        visible: root.discoveredDevices.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.scanning ? root.strings.t("controlCenter.bluetooth.scanning") : root.strings.t("controlCenter.bluetooth.noDevices")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
      }

      Repeater {
        id: discoveredRepeater
        model: root.discoveredDevices
        delegate: DeviceRowItem {
          required property var modelData
          dev: modelData
          section: "discovered"
          allowForget: false
        }
      }
    }
  }

  // Native handover to omarchy.bluetooth for advanced pairing/PIN/audio routing.
  Rectangle {
    visible: root.panelId !== ""
    width: parent.width
    implicitHeight: moreButton.implicitHeight
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    IslandButton {
      id: moreButton

      objectName: "bluetoothOpenPanel"
      width: parent.width
      theme: root.theme
      restColor: "transparent"
      radius: Math.round(16 * root.s)
      horizontalPadding: root.cardPadding
      contentSpacing: Math.round(10 * root.s)
      implicitHeight: Math.round(38 * root.s)
      active: activeFocus && root.keyboardShown
      activeFocusOnTab: visible
      accessibleName: root.strings.t("controlCenter.bluetooth.openPanel")
      onClicked: function(button) { if (button === Qt.LeftButton && root.panelId !== "") root.panelRequested(root.panelId) }
      Keys.onPressed: function(event) {
        if ((event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.panelId !== "") {
          root.panelRequested(root.panelId)
          event.accepted = true
        }
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: moreButton.width - 2 * moreButton.horizontalPadding - Math.round(16 * root.s) - moreButton.contentSpacing
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.strings.t("controlCenter.bluetooth.openPanel")
        color: root.theme.foreground
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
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
