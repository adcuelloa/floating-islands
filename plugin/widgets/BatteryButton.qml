import QtQuick
import "../components"
import "../logic/ControlCenter.js" as Model

// Independent, theme-aware Floating Islands battery widget for the bar.
// Reuses PowerProfileAdapter's native UPower state (no extra UPower tracker or
// polling), hides cleanly on systems without a battery, supports icon-only and
// icon-plus-percentage modes (right-click toggles percentage like native
// omarchy.power), and opens Battery & Power directly on left-click.
IslandButton {
  id: root

  required property var strings
  // The bar facade the panel coordinates through; without one (tests) the
  // panel is not built.
  property var bar: null
  // adapters/PowerProfileAdapter.qml (or stub with .batteryInfo), or null.
  property var powerProfile: null
  property string powerPanelId: ""
  property var summon: null
  property var reach: ({ top: 0, bottom: 0 })
  property var panelAnchor: null
  // Default presentation from settings (false = icon-only, true = icon + %).
  property bool defaultShowPercentage: false
  // Local right-click override (null = follow defaultShowPercentage).
  property var percentageOverride: null
  readonly property bool showPercentage: percentageOverride !== null ? percentageOverride === true : defaultShowPercentage

  property bool opened: false
  property bool popoutSwitchClosing: false

  readonly property real s: theme.m.scale
  readonly property var batteryInfo: powerProfile && powerProfile.batteryInfo
    ? powerProfile.batteryInfo
    : ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0, rateWatts: 0 })
  readonly property var visual: Model.batteryVisualState(batteryInfo)
  readonly property bool batteryPresent: visual.visible
  readonly property int percent: batteryPresent ? visual.percent : 0
  readonly property string batteryState: visual.state
  readonly property bool charging: visual.charging
  readonly property bool fullBattery: visual.full
  readonly property bool lowBattery: visual.low
  readonly property bool holdingBattery: visual.holding
  readonly property string durationText: batteryPresent ? Model.formatDuration(batteryInfo.timeSeconds) : ""

  readonly property string stateLabel: {
    if (!batteryPresent) return strings.t("controlCenter.unavailable")
    if (batteryState === "charging") return strings.t("controlCenter.charging")
    if (batteryState === "holding") return strings.t("controlCenter.batteryHolding")
    if (batteryState === "full") return strings.t("controlCenter.batteryFull")
    if (batteryState === "low") return strings.t("controlCenter.batteryLow")
    if (batteryState === "discharging") return strings.t("controlCenter.discharging")
    return strings.t("controlCenter.pluggedIn")
  }
  readonly property string tooltipText: {
    if (!batteryPresent) return ""
    var summary = strings.t("controlCenter.battery") + " · " + percent + "% · " + stateLabel
    return durationText !== "" ? (summary + " · " + durationText) : summary
  }
  readonly property color glyphColor: {
    if (lowBattery) return theme.islandDangerText
    if (charging) return theme.islandAccentText
    return theme.foreground
  }

  function open() {
    if (root.batteryPresent && panelLoader.status === Loader.Ready) root.opened = true
  }
  function close() { root.opened = false }
  function toggle() { root.opened ? root.close() : root.open() }
  function togglePercentage() { root.percentageOverride = !root.showPercentage }
  function closeForPopoutSwitch() {
    root.popoutSwitchClosing = true
    root.close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }
  // KeyboardPanel forwards a click on this button while a panel is open.
  function triggerPress(button) {
    if (!root.batteryPresent) return
    if (button === Qt.LeftButton) root.toggle()
    else if (button === Qt.RightButton) root.togglePercentage()
  }

  onDefaultShowPercentageChanged: root.percentageOverride = null
  onBatteryPresentChanged: {
    if (!batteryPresent) {
      root.close()
      if (root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(root)
    }
  }
  onHoveredChanged: {
    if (!root.bar) return
    if (hovered && !root.opened && root.tooltipText !== "" && typeof root.bar.showTooltip === "function") {
      root.bar.showTooltip(root, root.tooltipText)
    } else if (typeof root.bar.hideTooltip === "function") {
      root.bar.hideTooltip(root)
    }
  }
  onOpenedChanged: {
    if (opened && root.bar && typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(root)
  }
  onTooltipTextChanged: {
    if (hovered && !root.opened && root.bar && typeof root.bar.showTooltip === "function" && root.tooltipText !== "") {
      root.bar.showTooltip(root, root.tooltipText)
    }
  }

  visible: batteryPresent
  active: root.opened
  minimumWidth: theme.m.statusSlot
  horizontalPadding: root.showPercentage ? Math.round(8 * s) : 0
  contentSpacing: Math.round(5 * s)
  reachTop: root.reach.top
  reachBottom: root.reach.bottom
  accessibleName: root.strings.t("controlCenter.battery.open")
  Accessible.description: root.tooltipText
  onClicked: function(button) {
    if (!root.batteryPresent) return
    if (button === Qt.LeftButton) root.toggle()
    else if (button === Qt.RightButton) root.togglePercentage()
  }

  // Shared Lucide-matched battery glyph: identical stroke weight and optical
  // footprint across charging, discharging, full, holding, and low-battery states.
  BatteryGlyph {
    id: batteryGlyph

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    visual: root.visual
    size: Math.round(17 * root.s)
    strokeWidth: 1.7
    color: root.glyphColor
    colorDuration: root.theme.colorChange
  }

  Text {
    id: percentageLabel

    objectName: "batteryPercentageLabel"
    visible: root.showPercentage
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    textFormat: Text.PlainText
    text: root.percent + "%"
    color: root.lowBattery ? root.theme.islandDangerText : root.theme.foreground
    font.family: root.theme.monoFamily
    font.pixelSize: Math.round(12 * root.theme.fontScale)
    font.weight: Font.DemiBold

    Behavior on color { ColorAnimation { duration: root.theme.colorChange } }
  }

  readonly property Loader panelLoader: Loader {
    onLoaded: {
      let panel = item
      let bindings = {
        powerProfile: function() { return root.powerProfile },
        powerPanelId: function() { return root.powerPanelId },
        summon: function() { return root.summon },
        open: function() { return root.opened && root.batteryPresent }
      }
      for (let name in bindings) panel[name] = Qt.binding(bindings[name])
    }
  }

  function loadPanel() {
    if (!root.bar || panelLoader.status !== Loader.Null) return
    panelLoader.setSource(Qt.resolvedUrl("BatteryPanel.qml"), {
      anchorItem: root.panelAnchor || root,
      bar: root.bar,
      owner: root,
      theme: root.theme,
      strings: root.strings
    })
  }

  onBarChanged: {
    if (!root.bar) return
    root.bar.registerClickTarget(root)
    root.loadPanel()
  }
  Component.onDestruction: {
    if (root.bar) {
      if (typeof root.bar.hideTooltip === "function") root.bar.hideTooltip(root)
      root.bar.unregisterClickTarget(root)
    }
  }
}
