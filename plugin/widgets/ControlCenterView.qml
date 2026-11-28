pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../logic/ControlCenter.js" as Model

// The Control Center: a modular dashboard of rounded island cards
// (Connectivity, Battery, icon-only Quick Settings, Now Playing, Sound & Display)
// with internal detail pages (Battery & Power, Wi-Fi, and hosted Panels).
// Adaptive geometry lets detail pages request more width and height via
// preferredWidth / implicitHeight while preserving scroll position and
// restoring focus to the originating module on Back / Escape.
FocusScope {
  id: root

  required property var theme
  required property var strings
  // { nightlight, stayAwake, doNotDisturb }: first-party proxies, or null.
  property var services: ({})
  // [{ id, name }] from logic/ControlCenter.js links().
  property var links: []
  // The default output's Pipewire node (adapters/AudioOutput.qml), or null.
  property var audioSink: null
  // Full audio adapter (adapters/AudioManager.qml), or null.
  property var audioManager: null
  // The hosted widget whose full panel is audio, or "".
  property string audioPanelId: ""
  // Wi-Fi and Bluetooth providers (adapters/Connectivity.qml), or null.
  property var wifi: null
  property var bluetooth: null
  // Omarchy's Network, Bluetooth and Power panels when hosted, or "".
  property string wifiPanelId: ""
  property string bluetoothPanelId: ""
  property string powerPanelId: ""
  // adapters/DisplaysAdapter.qml (read-only in CC7.1), or null.
  property var displays: null
  property string displaysPanelId: ""
  // The power profile (adapters/PowerProfileAdapter.qml), or null.
  property var powerProfile: null
  // adapters/BrightnessAdapter.qml for this panel's output, or null.
  property var brightness: null
  // Omarchy's media service proxy (firstPartyServiceFor("omarchy.media")), or null.
  property var mediaService: null
  // adapters/IndicatorsAdapter.qml (or stub), or null.
  property var indicators: null
  property real screenWidth: 0
  property bool panelOpen: true
  property int confirmTimeout: 3000

  signal closeRequested()
  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property real gap: Math.round(8 * s)
  readonly property real cardPadding: Math.round(11 * s)
  readonly property real innerWidth: Math.max(0, width - 2 * cardPadding)
  property bool keyboardShown: false
  // "main" | "power" | "wifi" | "bluetooth" | "audio" | "displays" | "panels".
  property string page: "main"
  // "default" (CC5.2 layout with Battery card) |
  // "modularCompactMedia" (compact media in top-row split + frameless Quick Settings) |
  // "modularExpandedMedia" (default: side-by-side Connectivity + frameless Quick Settings + expanded artwork media).
  property string dashboardVariant: "modularExpandedMedia"
  readonly property bool modularLayout: dashboardVariant !== "default"
  readonly property bool compactMediaSlot: dashboardVariant === "modularCompactMedia" && root.mediaService !== null

  function syncScanning() {
    if (root.wifi && typeof root.wifi.setScanning === "function") {
      root.wifi.setScanning(root.panelOpen && root.page === "wifi")
    }
    if (root.bluetooth && typeof root.bluetooth.setScanning === "function") {
      root.bluetooth.setScanning(root.panelOpen && root.page === "bluetooth")
    }
  }
  onPageChanged: { syncScanning(); if (page !== "main") clearTileTip() }
  onPanelOpenChanged: { syncScanning(); if (!panelOpen) clearTileTip() }
  Component.onDestruction: {
    if (root.wifi && typeof root.wifi.setScanning === "function") root.wifi.setScanning(false)
    if (root.bluetooth && typeof root.bluetooth.setScanning === "function") root.bluetooth.setScanning(false)
  }

  readonly property real mainWidth: screenWidth > 0 ? Model.cardWidth(screenWidth, s) : Math.round(340 * s)
  readonly property real activePagePreferredWidth: {
    if (page === "wifi") return wifiPage.preferredWidth
    if (page === "bluetooth") return bluetoothPage.preferredWidth
    if (page === "power") return powerPage.preferredWidth
    if (page === "audio") return audioPage.preferredWidth
    if (page === "displays") return displaysPage.preferredWidth
    return 0
  }
  readonly property real preferredWidth: Math.round(Math.max(mainWidth, Math.min(Math.round(460 * s), activePagePreferredWidth)))

  readonly property real textGrowth: Math.max(1, theme.fontScale)
  readonly property int connectivityColumns: Model.columns(width, Math.round(136 * s * textGrowth), gap, 2)
  // Quick Settings: five to a row (5×2), fewer only where the dashboard is
  // too narrow for five tiles; the columns spread evenly over its width.
  readonly property int systemColumns: Model.columns(innerWidth, Math.round(52 * s), Math.round(4 * s), Math.min(Model.QUICK_SETTINGS_COLUMNS, Math.max(1, tiles.count)))

  // Tooltip state for whichever Quick Settings circular button is hovered (after delay) or keyboard-focused.
  property var hoveredTile: null
  property var focusedTile: null
  property bool tileTipShown: false
  readonly property var activeTipTile: (focusedTile && root.keyboardShown && root.page === "main" && root.panelOpen)
    ? focusedTile
    : (tileTipShown && root.page === "main" && root.panelOpen ? hoveredTile : null)
  readonly property string activeTileTip: activeTipTile ? activeTipTile.tooltipText : ""

  function clearTileTip() {
    tileTipDelay.stop()
    hoveredTile = null
    focusedTile = null
    tileTipShown = false
  }

  Timer {
    id: tileTipDelay
    interval: 400
    onTriggered: root.tileTipShown = root.hoveredTile !== null
  }

  property real pageTransition: 1
  property real transitionDirection: 1
  NumberAnimation {
    id: pageAnim
    target: root
    property: "pageTransition"
    from: 0
    to: 1
    duration: root.theme.widget
    easing.type: Easing.Bezier
    easing.bezierCurve: root.theme.easeOut
  }

  function focusable(item) {
    return !!item && item.visible !== false && item.enabled !== false && item.activeFocusOnTab !== false
  }

  // The current page as groups of rows of focusable controls, in reading order.
  function pageGroups() {
    if (root.page === "panels") {
      var list = [[backButton]]
      var linkRows = []
      for (var j = 0; j < linkButtons.count; j++) if (root.focusable(linkButtons.itemAt(j))) linkRows.push([linkButtons.itemAt(j)])
      return [list, linkRows]
    }
    if (root.page === "power") {
      var pControls = powerPage.controls()
      var pRows = pControls.map(function(c) { return [c] })
      // Keep profile segments on one horizontal row if present.
      var profileSegs = pControls.filter(function(c) { return c.objectName && c.objectName.indexOf("profile:") === 0 })
      var otherPower = pControls.filter(function(c) { return !c.objectName || c.objectName.indexOf("profile:") !== 0 })
      var out = [[[backButton]]]
      if (profileSegs.length) out.push([profileSegs])
      for (var p = 0; p < otherPower.length; p++) out.push([[otherPower[p]]])
      return out
    }
    if (root.page === "wifi") {
      var wControls = wifiPage.controls()
      var wOut = [[[backButton]]]
      for (var w = 0; w < wControls.length; w++) wOut.push([[wControls[w]]])
      return wOut
    }
    if (root.page === "bluetooth") {
      var bControls = bluetoothPage.controls()
      var bOut = [[[backButton]]]
      for (var b = 0; b < bControls.length; b++) bOut.push([[bControls[b]]])
      return bOut
    }
    if (root.page === "audio") {
      var aControls = audioPage.controls()
      var aOut = [[[backButton]]]
      for (var a = 0; a < aControls.length; a++) aOut.push([[aControls[a]]])
      return aOut
    }
    if (root.page === "displays") {
      var dControls = displaysPage.controls()
      var dCanvas = dControls.filter(function(c) { return c.objectName && c.objectName.indexOf("displayRect:") === 0 })
      var dDisabled = dControls.filter(function(c) { return c.objectName && c.objectName.indexOf("disabledDisplay:") === 0 })
      var dOther = dControls.filter(function(c) {
        return !c.objectName || (c.objectName.indexOf("displayRect:") !== 0 && c.objectName.indexOf("disabledDisplay:") !== 0)
      })
      var dOut = [[[backButton]]]
      if (dCanvas.length) dOut.push([dCanvas])
      if (dDisabled.length) dOut.push([dDisabled])
      for (var d = 0; d < dOther.length; d++) dOut.push([[dOther[d]]])
      return dOut
    }

    var radios = (!batteryCard.visible && root.connectivityColumns > 1)
      ? [wifiTile.controls().concat(bluetoothTile.controls())]
      : [wifiTile.controls(), bluetoothTile.controls()]
    var batteryRow = batteryCard.visible ? batteryCard.controls() : []
    var tileItems = []
    for (var i = 0; i < tiles.count; i++) tileItems.push(tiles.itemAt(i))
    var system = Model.rows(tileItems, root.systemColumns, root.focusable)
    if (root.focusable(powerAccessButton)) system.push([powerAccessButton])
    var audioControls = audio.controls()
    var audioRows = [audioControls.filter(function(c) { return c.objectName !== "moreAudio" }),
                     audioControls.filter(function(c) { return c.objectName === "moreAudio" }),
                     brightnessControl.controls()]
    var mediaRow = compactMediaCard.visible ? compactMediaCard.controls() : (mediaCard.visible ? mediaCard.controls() : [])
    var indicatorRow = indicatorsStrip.visible ? indicatorsStrip.controls() : []
    return [
      indicatorRow.length ? [indicatorRow] : [],
      radios.filter(function(r) { return r.length > 0 }),
      batteryRow.length ? [batteryRow] : [],
      system,
      mediaRow.length ? [mediaRow] : [],
      audioRows.filter(function(r) { return r.length > 0 }),
      root.focusable(moreButton) ? [[moreButton]] : []
    ]
  }

  // Every focusable control of the page, in reading order.
  function controls() {
    var out = []
    var groups = root.pageGroups()
    for (var g = 0; g < groups.length; g++)
      for (var r = 0; r < groups[g].length; r++) out = out.concat(groups[g][r])
    return out
  }

  function shapeOf(groups) {
    return groups.map(function(g) { return g.map(function(r) { return r.length }) })
  }

  function positionOf(groups, item) {
    for (var g = 0; g < groups.length; g++)
      for (var r = 0; r < groups[g].length; r++) {
        var c = groups[g][r].indexOf(item)
        if (c !== -1) return { group: g, row: r, col: c }
      }
    return null
  }

  function focusedControl() {
    var list = root.controls()
    for (var i = 0; i < list.length; i++) if (list[i].activeFocus) return list[i]
    return null
  }

  // Where each group was last left, for Tab; per page.
  property var memory: ({})
  property var scrollMemory: ({})
  property var returnTarget: null

  function move(direction) {
    var groups = root.pageGroups()
    var at = root.positionOf(groups, root.focusedControl())
    if (at) root.memory[root.page + at.group] = at
    var mem = {}
    for (var g = 0; g < groups.length; g++) mem[g] = root.memory[root.page + g]
    var lit = root.page === "power" ? root.positionOf(groups, powerPage.selectedProfileControl()) : null
    if (lit && !mem[lit.group]) mem[lit.group] = lit
    var next = Model.navigate(root.shapeOf(groups), at, direction, mem)
    if (!next) { root.forceActiveFocus(); return }
    root.focusControl(groups[next.group][next.row][next.col])
  }

  function focusControl(item) {
    if (!item) return
    item.forceActiveFocus()
    root.reveal(item)
  }

  // The dashboard group holding `item`, or null.
  function groupOf(item) {
    for (var p = item; p; p = p.parent) if (String(p.objectName).indexOf("group") === 0) return p
    return null
  }

  // Scrolls the page so `item` is fully visible, with its group's heading
  // too when the whole group fits.
  function reveal(item) {
    if (!item || flick.height <= 0) return
    var group = root.groupOf(item)
    var target = group && group.height <= flick.height ? group : item
    var p = target.mapToItem(flick.contentItem, 0, 0)
    var margin = target === group ? 0 : Math.round(4 * root.s)
    var y = flick.contentY
    if (p.y - margin < y) y = p.y - margin
    else if (p.y + target.height + margin > y + flick.height) y = p.y + target.height + margin - flick.height
    flick.contentY = Math.max(0, Math.min(y, Math.max(0, flick.contentHeight - flick.height)))
  }

  function first() {
    var list = root.controls()
    if (list.length > 0) root.focusControl(list[0])
    else root.forceActiveFocus()
  }

  function navigateTo(targetPage, origin) {
    if (root.page === targetPage) return
    root.scrollMemory[root.page] = flick.contentY
    if (root.page === "main") root.returnTarget = origin || root.focusedControl()
    root.transitionDirection = 1
    root.page = targetPage
    flick.contentY = root.scrollMemory[targetPage] || 0
    if (root.theme.widget > 0) pageAnim.restart()
    else root.pageTransition = 1
    root.first()
  }

  function showPanels() {
    root.navigateTo("panels", moreButton)
  }

  function showPower(origin) {
    root.navigateTo("power", origin || (batteryCard.visible ? batteryCard : powerAccessButton))
  }

  function showWifi(origin) {
    root.navigateTo("wifi", origin || wifiTile.controls()[1] || wifiTile.controls()[0])
  }

  function showBluetooth(origin) {
    root.navigateTo("bluetooth", origin || bluetoothTile.controls()[1] || bluetoothTile.controls()[0])
  }

  function showAudio(origin) {
    root.navigateTo("audio", origin || audio.moreControl())
  }

  function showDisplays(origin) {
    if (root.displays && typeof root.displays.refresh === "function") root.displays.refresh()
    root.navigateTo("displays", origin || null)
  }

  function showMain() {
    if (root.page === "main") return
    root.scrollMemory[root.page] = flick.contentY
    var target = root.returnTarget
    root.returnTarget = null
    root.transitionDirection = -1
    root.page = "main"
    flick.contentY = root.scrollMemory["main"] || 0
    if (root.theme.widget > 0) pageAnim.restart()
    else root.pageTransition = 1
    if (target && root.focusable(target)) root.focusControl(target)
    else root.first()
  }

  // Back to the dashboard and its first control, mouse mode, each time the
  // panel opens (the content is kept between opens).
  function reset() {
    root.keyboardShown = false
    root.page = "main"
    root.pageTransition = 1
    root.memory = {}
    root.scrollMemory = {}
    root.returnTarget = null
    displaysPage.selectedName = ""
    displaysPage.resetDraft()
    flick.contentY = 0
    // Re-read what the services cannot say (rfkill) or a notification
    // might have missed (brightness), once per open.
    for (var provider of [root.wifi, root.bluetooth, root.powerProfile, root.brightness, root.indicators, root.displays])
      if (provider && typeof provider.refresh === "function") provider.refresh()
    if (root.services && typeof root.services._refresh === "function") root.services._refresh()
    root.first()
  }

  readonly property real activePageImplicitHeight: {
    if (page === "power") return powerPage.implicitHeight
    if (page === "wifi") return wifiPage.implicitHeight
    if (page === "bluetooth") return bluetoothPage.implicitHeight
    if (page === "audio") return audioPage.implicitHeight
    if (page === "displays") return displaysPage.implicitHeight
    if (page === "panels") return panelsPage.implicitHeight
    return dashboard.implicitHeight
  }

  implicitWidth: Math.round(316 * s)
  implicitHeight: Math.ceil((header.height > 0 ? header.height + Math.round(8 * s) : 0) + activePageImplicitHeight)
  // The page's content height, for the tests.
  readonly property real contentHeight: (header.height > 0 ? header.height + Math.round(8 * s) : 0) + flick.contentHeight
  focus: true
  Accessible.name: root.strings.t("controlCenter")

  Keys.onPressed: function(event) {
    var mirrored = LayoutMirroring.enabled
    if (event.key === Qt.Key_Escape) {
      if (root.page === "displays" && displaysPage.handleEscape()) {
        event.accepted = true
        return
      }
      if (root.page === "displays" && displaysPage.txPendingConfirm) {
        displaysPage.revertPending()
        event.accepted = true
        return
      }
      if (root.page !== "main") root.showMain()
      else root.closeRequested()
      event.accepted = true
      return
    }
    if (root.page === "displays" && displaysPage.rotateMenuOpen) {
      if (displaysPage.handleRotateMenuKey(event)) {
        root.keyboardShown = true
        event.accepted = true
        return
      }
    }
    if (root.page === "displays"
        && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
        && (event.key === Qt.Key_R || event.text === "r" || event.text === "R")
        && !displaysPage.rotateMenuOpen) {
      if (displaysPage.openRotateMenuForSelected()) {
        root.keyboardShown = true
        event.accepted = true
        return
      }
    }
    var direction = ""
    if (event.key === Qt.Key_Left) direction = mirrored ? "right" : "left"
    else if (event.key === Qt.Key_Right) direction = mirrored ? "left" : "right"
    else if (event.key === Qt.Key_Up) direction = "up"
    else if (event.key === Qt.Key_Down) direction = "down"
    if (direction === "") return
    root.keyboardShown = true
    root.move(direction)
    event.accepted = true
  }

  Shortcut {
    sequences: ["Tab"]
    enabled: root.activeFocus
    onActivated: { root.keyboardShown = true; root.move("tab") }
  }
  Shortcut {
    objectName: "backtabShortcut"
    sequences: ["Backtab", "Shift+Tab"]
    enabled: root.activeFocus
    onActivated: { root.keyboardShown = true; root.move("backtab") }
    onActivatedAmbiguously: { root.keyboardShown = true; root.move("backtab") }
  }

  // ------------------------------------------------------------- header

  Item {
    id: header

    width: root.width
    height: {
      var h = 0
      if (backButton.visible) h = Math.max(h, backButton.implicitHeight)
      if (title.visible) h = Math.max(h, title.implicitHeight)
      if (indicatorsStrip.visible) h = Math.max(h, indicatorsStrip.implicitHeight)
      return h
    }

    IslandButton {
      id: backButton

      objectName: "backButton"
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      visible: root.page !== "main"
      theme: root.theme
      restColor: root.theme.surface
      minimumWidth: Math.round(28 * root.s)
      horizontalPadding: 0
      implicitHeight: Math.round(28 * root.s)
      active: activeFocus && root.keyboardShown
      activeFocusOnTab: true
      accessibleName: root.strings.t("controlCenter.back")
      onClicked: function(button) { if (button === Qt.LeftButton) root.showMain() }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.showMain()
          event.accepted = true
        }
      }

      StrokeIcon {
        icon: Icons.chevron
        size: Math.round(16 * root.s)
        color: root.theme.foreground
        rotation: LayoutMirroring.enabled ? 0 : 180
      }
    }

    Text {
      id: title

      objectName: "pageTitle"
      visible: root.page !== "main"
      anchors.left: backButton.visible ? backButton.right : parent.left
      anchors.leftMargin: backButton.visible ? Math.round(8 * root.s) : Math.round(2 * root.s)
      anchors.right: indicatorsStrip.visible ? indicatorsStrip.left : parent.right
      anchors.rightMargin: indicatorsStrip.visible ? Math.round(8 * root.s) : 0
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: {
        if (root.page === "power") return root.strings.t("controlCenter.batteryAndPower")
        if (root.page === "wifi") return root.strings.t("controlCenter.wifi")
        if (root.page === "bluetooth") return root.strings.t("controlCenter.bluetooth")
        if (root.page === "audio") return root.strings.t("controlCenter.audio")
        if (root.page === "displays") return root.strings.t("controlCenter.displays")
        if (root.page === "panels") return root.strings.t("controlCenter.panels")
        return root.strings.t("controlCenter")
      }
      color: root.theme.foreground
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(16 * root.theme.fontScale)
      font.weight: Font.DemiBold
      Accessible.role: Accessible.Heading
    }

    ControlCenterIndicators {
      id: indicatorsStrip

      objectName: "indicatorsStrip"
      visible: root.page === "main" && activeCount > 0
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      theme: root.theme
      strings: root.strings
      provider: root.indicators
      keyboardShown: root.keyboardShown
    }
  }

  // -------------------------------------------------------------- pages

  Flickable {
    id: flick

    objectName: "pageScroll"
    anchors.top: header.bottom
    anchors.topMargin: header.height > 0 ? Math.round(8 * root.s) : 0
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    contentWidth: width
    contentHeight: root.activePageImplicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    Item {
      width: flick.width
      height: root.activePageImplicitHeight
      opacity: 0.55 + 0.45 * root.pageTransition
      x: (1 - root.pageTransition) * root.transitionDirection * Math.round(12 * root.s)

      Column {
        id: dashboard

        objectName: "dashboard"
        visible: root.page === "main"
        width: parent.width
        spacing: Math.round(8 * root.s)

        // Top row: asymmetric 2-column split (Connectivity + Battery or Compact Media)
        // when present and width allows, otherwise Connectivity spans full width.
        Grid {
          id: topRow

          readonly property bool showRightSlot: (!root.modularLayout && batteryCard.visible) || root.compactMediaSlot
          readonly property bool splitRow: showRightSlot && root.connectivityColumns > 1
          readonly property real splitConnectivityWidth: Math.round((parent.width - root.gap) * 0.56)
          readonly property real splitRightWidth: parent.width - root.gap - splitConnectivityWidth
          readonly property real matchedHeight: splitRow
            ? Math.max(connectivityCard.implicitHeight, root.compactMediaSlot ? compactMediaCard.implicitHeight : batteryCard.implicitHeight)
            : 0

          width: parent.width
          columns: splitRow ? 2 : 1
          spacing: root.gap

          Rectangle {
            id: connectivityCard

            objectName: "groupConnectivity"
            width: topRow.splitRow ? topRow.splitConnectivityWidth : parent.width
            implicitHeight: connectivityGrid.implicitHeight + (topRow.showRightSlot ? 2 * Math.round(6 * root.s) : 0)
            height: topRow.splitRow ? topRow.matchedHeight : implicitHeight
            radius: Math.round(16 * root.s)
            color: topRow.showRightSlot ? root.theme.surface : "transparent"

            Accessible.role: Accessible.Grouping
            Accessible.name: root.strings.t("controlCenter.group.connectivity")

            Column {
              id: connectivityGrid

              x: topRow.showRightSlot ? Math.round(8 * root.s) : 0
              y: topRow.showRightSlot ? Math.round(6 * root.s) : 0
              width: parent.width - 2 * x
              spacing: topRow.showRightSlot ? Math.round(4 * root.s) : root.gap

              Grid {
                width: parent.width
                columns: (!topRow.showRightSlot && root.connectivityColumns > 1) ? 2 : 1
                spacing: topRow.showRightSlot ? Math.round(4 * root.s) : root.gap

                ControlCenterRadio {
                  id: wifiTile

                  width: (!topRow.showRightSlot && root.connectivityColumns > 1)
                    ? (parent.width - root.gap) / 2 : parent.width
                  embedded: topRow.showRightSlot
                  theme: root.theme
                  strings: root.strings
                  kind: "wifi"
                  provider: root.wifi
                  hasDetail: true
                  keyboardShown: root.keyboardShown
                  onDetailRequested: root.showWifi(wifiTile.controls()[1] || wifiTile.controls()[0])
                }

                Rectangle {
                  visible: topRow.showRightSlot
                  width: parent.width
                  height: 1
                  color: root.theme.border
                }

                ControlCenterRadio {
                  id: bluetoothTile

                  width: (!topRow.showRightSlot && root.connectivityColumns > 1)
                    ? (parent.width - root.gap) / 2 : parent.width
                  embedded: topRow.showRightSlot
                  theme: root.theme
                  strings: root.strings
                  kind: "bluetooth"
                  provider: root.bluetooth
                  hasDetail: true
                  keyboardShown: root.keyboardShown
                  onDetailRequested: root.showBluetooth(bluetoothTile.controls()[1] || bluetoothTile.controls()[0])
                }
              }
            }
          }

          ControlCenterBattery {
            id: batteryCard

            objectName: "groupBattery"
            visible: !root.modularLayout && (!!root.powerProfile && root.powerProfile.batteryPresent === true)
            width: topRow.splitRow ? topRow.splitRightWidth : parent.width
            height: topRow.splitRow ? topRow.matchedHeight : implicitHeight
            theme: root.theme
            strings: root.strings
            provider: root.powerProfile
            hasDetail: true
            keyboardShown: root.keyboardShown
            onDetailRequested: root.showPower(batteryCard)
          }

          ControlCenterMedia {
            id: compactMediaCard

            objectName: "groupMediaCompact"
            visible: root.compactMediaSlot
            variant: "compact"
            width: topRow.splitRow ? topRow.splitRightWidth : parent.width
            height: topRow.splitRow ? topRow.matchedHeight : implicitHeight
            theme: root.theme
            strings: root.strings
            service: root.mediaService
            panelOpen: root.panelOpen
            keyboardShown: root.keyboardShown
          }
        }

        ControlCenterGroup {
          id: systemGroup
          objectName: "groupSystem"
          width: parent.width
          frameless: root.modularLayout
          cardPadding: root.modularLayout ? Math.round(2 * root.s) : root.cardPadding
          theme: root.theme
          title: root.strings.t("controlCenter.group.system")

          Item {
            id: quickSettingsContainer

            width: parent.width
            implicitHeight: tilesGrid.implicitHeight

            Grid {
              id: tilesGrid

              anchors.horizontalCenter: parent.horizontalCenter
              columns: root.systemColumns
              // Even columns across the dashboard's width.
              columnSpacing: root.systemColumns > 1
                ? Math.max(Math.round(4 * root.s), Math.floor((quickSettingsContainer.width - root.systemColumns * Math.round(52 * root.s)) / (root.systemColumns - 1)))
                : 0
              rowSpacing: root.gap

              Repeater {
                id: tiles

                model: Model.TILES

                ControlCenterTile {
                  id: tileItem

                  required property var modelData

                  theme: root.theme
                  strings: root.strings
                  key: modelData.key
                  kind: modelData.kind || "toggle"
                  proxy: modelData.key === "displays" && root.displays !== null
                    ? ({ available: true, activate: function() { root.showDisplays(tileItem) } })
                    : (root.services[modelData.key] || null)
                  confirmTimeout: root.confirmTimeout
                  keyboardShown: root.keyboardShown
                  onHoveredChanged: {
                    if (hovered) {
                      root.hoveredTile = tileItem
                      if (!root.tileTipShown) tileTipDelay.restart()
                    } else if (root.hoveredTile === tileItem) {
                      root.hoveredTile = null
                      if (!root.focusedTile || !root.keyboardShown) {
                        tileTipDelay.stop()
                        root.tileTipShown = false
                      }
                    }
                  }
                  onActiveFocusChanged: {
                    if (activeFocus && root.keyboardShown) root.focusedTile = tileItem
                    else if (root.focusedTile === tileItem) root.focusedTile = null
                  }
                }
              }
            }

            // Floating tooltip pill anchored to the active Quick Settings trigger, clamped to panel bounds.
            Rectangle {
              id: quickSettingsTooltip

              readonly property point triggerTop: root.activeTipTile
                ? root.activeTipTile.mapToItem(quickSettingsContainer, root.activeTipTile.width / 2, 0)
                : Qt.point(quickSettingsContainer.width / 2, 0)
              readonly property real preferredY: Math.round(triggerTop.y - height - 6 * root.s)
              readonly property real fallbackY: root.activeTipTile
                ? Math.round(triggerTop.y + root.activeTipTile.height + 6 * root.s)
                : 0
              readonly property real triggerGlobalY: root.activeTipTile
                ? root.activeTipTile.mapToItem(root, 0, 0).y
                : 0
              readonly property bool placeBelow: (triggerGlobalY - height - 6 * root.s) < header.height

              objectName: "quickSettingsTooltip"
              visible: root.activeTipTile !== null && root.activeTileTip !== ""
              z: 20
              x: Math.max(0, Math.min(quickSettingsContainer.width - width, Math.round(triggerTop.x - width / 2)))
              y: placeBelow ? fallbackY : preferredY
              width: Math.min(tipText.implicitWidth + 2 * Math.round(10 * root.s), quickSettingsContainer.width)
              height: tipText.implicitHeight + 2 * Math.round(4 * root.s)
              radius: Math.round(8 * root.s)
              color: root.theme.tooltipBackground
              border.width: 1
              border.color: root.theme.tooltipBorder

              Text {
                id: tipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 2 * Math.round(8 * root.s))
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: root.activeTileTip
                color: root.theme.tooltipText
                font.family: root.theme.textFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
              }
            }
          }

          // Desktop fallback access to Battery & Power when no battery is present.
          IslandButton {
            id: powerAccessButton

            objectName: "powerAccessButton"
            visible: !batteryCard.visible && !(!!root.powerProfile && root.powerProfile.batteryPresent === true) && ((!!root.powerProfile && root.powerProfile.available === true) || root.powerPanelId !== "")
            width: parent.width
            theme: root.theme
            restColor: root.theme.raised
            radius: Math.round(10 * root.s)
            horizontalPadding: Math.round(10 * root.s)
            contentSpacing: Math.round(8 * root.s)
            implicitHeight: Math.round(34 * root.s)
            active: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t("controlCenter.more.power")
            onClicked: function(button) { if (button === Qt.LeftButton) root.showPower(powerAccessButton) }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.showPower(powerAccessButton)
                event.accepted = true
              }
            }

            StrokeIcon {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              icon: Icons.power
              size: Math.round(15 * root.s)
              color: root.theme.secondaryText
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              width: Math.max(0, powerAccessButton.width - 2 * powerAccessButton.horizontalPadding - Math.round(30 * root.s) - 2 * powerAccessButton.contentSpacing - powerProfileTag.implicitWidth)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: root.strings.t("controlCenter.power")
              color: root.theme.foreground
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(12 * root.theme.fontScale)
              font.weight: Font.Medium
            }

            Text {
              id: powerProfileTag
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              textFormat: Text.PlainText
              text: root.powerProfile && root.powerProfile.current
                ? root.strings.t("controlCenter.profile." + root.powerProfile.current) : ""
              color: root.theme.secondaryText
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(11 * root.theme.fontScale)
            }

            StrokeIcon {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              icon: Icons.chevron
              size: Math.round(14 * root.s)
              color: root.theme.secondaryText
            }
          }
        }

        ControlCenterMedia {
          id: mediaCard

          objectName: "groupMedia"
          visible: root.mediaService !== null && !root.compactMediaSlot
          width: parent.width
          cardPadding: root.cardPadding
          theme: root.theme
          strings: root.strings
          service: root.mediaService
          panelOpen: root.panelOpen
          keyboardShown: root.keyboardShown
        }

        ControlCenterGroup {
          objectName: "groupSoundDisplay"
          width: parent.width
          cardPadding: root.cardPadding
          theme: root.theme
          title: root.strings.t("controlCenter.group.sound")

          Item {
            objectName: "groupAudio"
            width: parent.width
            implicitHeight: audio.implicitHeight

            Accessible.role: Accessible.Grouping
            Accessible.name: root.strings.t("controlCenter.group.sound")

            ControlCenterAudio {
              id: audio

              width: parent.width
              theme: root.theme
              strings: root.strings
              sink: root.audioSink
              hasPanel: root.audioManager !== null || root.audioPanelId !== ""
              confirmTimeout: root.confirmTimeout
              keyboardShown: root.keyboardShown
              onPanelRequested: root.showAudio(audio.moreControl())
            }
          }

          Rectangle {
            width: parent.width
            height: 1
            color: root.theme.border
          }

          Item {
            objectName: "groupBrightness"
            width: parent.width
            implicitHeight: brightnessControl.implicitHeight

            Accessible.role: Accessible.Grouping
            Accessible.name: root.strings.t("controlCenter.brightness")

            ControlCenterBrightness {
              id: brightnessControl

              objectName: "brightnessControl"
              width: parent.width
              theme: root.theme
              strings: root.strings
              provider: root.brightness
              keyboardShown: root.keyboardShown
            }
          }
        }

        Rectangle {
          objectName: "groupMore"
          width: parent.width
          implicitHeight: moreButton.implicitHeight
          radius: Math.round(16 * root.s)
          color: root.theme.surface

          Accessible.role: Accessible.Grouping
          Accessible.name: root.strings.t("controlCenter.group.more")

          IslandButton {
            id: moreButton

            objectName: "morePanels"
            width: parent.width
            theme: root.theme
            restColor: "transparent"
            radius: Math.round(16 * root.s)
            horizontalPadding: root.cardPadding
            contentSpacing: Math.round(10 * root.s)
            implicitHeight: Math.round(38 * root.s)
            active: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t("controlCenter.allPanels")
            onClicked: function(button) { if (button === Qt.LeftButton) root.showPanels() }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.showPanels()
                event.accepted = true
              }
            }

            StrokeIcon {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              icon: Icons.grid
              size: Math.round(16 * root.s)
              color: root.theme.secondaryText
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              width: moreButton.width - 2 * moreButton.horizontalPadding - Math.round(32 * root.s) - 2 * moreButton.contentSpacing
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: root.strings.t("controlCenter.allPanels")
              color: root.theme.foreground
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(13 * root.theme.fontScale)
              font.weight: Font.Medium
            }

            StrokeIcon {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              icon: Icons.chevron
              size: Math.round(16 * root.s)
              color: root.theme.secondaryText
            }
          }
        }
      }

      ControlCenterPowerPage {
        id: powerPage

        objectName: "powerPage"
        visible: root.page === "power"
        width: parent.width
        theme: root.theme
        strings: root.strings
        provider: root.powerProfile
        panelId: root.powerPanelId
        keyboardShown: root.keyboardShown
        onPanelRequested: function(id) { root.panelRequested(id) }
      }

      ControlCenterWifiPage {
        id: wifiPage

        objectName: "wifiPage"
        visible: root.page === "wifi"
        width: parent.width
        theme: root.theme
        strings: root.strings
        provider: root.wifi
        panelId: root.wifiPanelId
        keyboardShown: root.keyboardShown
        onPanelRequested: function(id) { root.panelRequested(id) }
      }

      ControlCenterBluetoothPage {
        id: bluetoothPage

        objectName: "bluetoothPage"
        visible: root.page === "bluetooth"
        width: parent.width
        theme: root.theme
        strings: root.strings
        provider: root.bluetooth
        panelId: root.bluetoothPanelId
        keyboardShown: root.keyboardShown
        onPanelRequested: function(id) { root.panelRequested(id) }
      }

      ControlCenterAudioPage {
        id: audioPage

        objectName: "audioPage"
        visible: root.page === "audio"
        width: parent.width
        theme: root.theme
        strings: root.strings
        provider: root.audioManager
        panelId: root.audioPanelId
        keyboardShown: root.keyboardShown
        onPanelRequested: function(id) { root.panelRequested(id) }
      }

      ControlCenterDisplaysPage {
        id: displaysPage

        objectName: "displaysPage"
        visible: root.page === "displays"
        width: parent.width
        theme: root.theme
        strings: root.strings
        provider: root.displays
        panelId: root.displaysPanelId
        keyboardShown: root.keyboardShown
        onPanelRequested: function(id) { root.panelRequested(id) }
      }

      Column {
        id: panelsPage

        objectName: "panelsPage"
        visible: root.page === "panels"
        width: parent.width
        spacing: Math.round(6 * root.s)

        Text {
          objectName: "noPanels"
          visible: root.links.length === 0
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: root.strings.t("controlCenter.noPanels")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
        }

        Repeater {
          id: linkButtons

          model: root.links

          IslandButton {
            id: link

            required property var modelData

            width: panelsPage.width
            theme: root.theme
            restColor: root.theme.surface
            implicitHeight: Math.round(36 * root.s)
            active: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t("controlCenter.openPanel").arg(modelData.name)
            onClicked: function(button) { if (button === Qt.LeftButton) root.panelRequested(link.modelData.id) }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.panelRequested(link.modelData.id)
                event.accepted = true
              }
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              width: link.width - 2 * link.horizontalPadding - Math.round(16 * root.s) - link.contentSpacing
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: link.modelData.name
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
    }
  }

  // The scroll position, shown only while the page is taller than the view.
  Rectangle {
    objectName: "scrollIndicator"
    visible: flick.contentHeight > flick.height + 0.5
    anchors.right: parent.right
    y: flick.y + (flick.height - height) * (flick.contentHeight > flick.height ? flick.contentY / (flick.contentHeight - flick.height) : 0)
    width: Math.max(2, Math.round(3 * root.s))
    height: Math.max(Math.round(24 * root.s), flick.height * flick.height / Math.max(1, flick.contentHeight))
    radius: width / 2
    color: root.theme.muted
    opacity: 0.6
  }
}
