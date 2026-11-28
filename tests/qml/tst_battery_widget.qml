import QtQuick
import QtTest
import "../../plugin/theme"
import "../../plugin/core"
import "../../plugin/widgets"

// Independent Floating Islands battery widget (BatteryButton) and direct
// Battery & Power view (BatteryPowerView), plus HostedIsland trailing slot
// and WidgetHosting popout coordination.
Item {
  id: scene
  width: 900
  height: 700

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) {
      var map = {
        "controlCenter.battery": "Battery",
        "controlCenter.battery.open": "Open Battery & Power",
        "controlCenter.batteryAndPower": "Battery & Power",
        "controlCenter.batteryFull": "Full",
        "controlCenter.batteryHolding": "Charge limit",
        "controlCenter.batteryLow": "Low battery",
        "controlCenter.charging": "Charging",
        "controlCenter.discharging": "On battery",
        "controlCenter.pluggedIn": "Plugged in",
        "controlCenter.unavailable": "Unavailable",
        "controlCenter.power": "Power",
        "controlCenter.powerSource": "Power source",
        "controlCenter.acPower": "AC power",
        "controlCenter.powerProfile": "Power profile",
        "controlCenter.profile.power-saver": "Power saver",
        "controlCenter.profile.balanced": "Balanced",
        "controlCenter.profile.performance": "Performance",
        "controlCenter.power.openPanel": "All power settings",
        "controlCenter.power.rate": "Power draw",
        "controlCenter.power.timeRemaining": "Time remaining",
        "controlCenter.power.timeToFull": "Time to full",
        "controlCenter.power.chargeLimit": "Charge limit",
        "controlCenter.power.capacity": "Capacity",
        "controlCenter.power.cycles": "%1 cycles",
        "controlCenter.open": "Open the Control Center"
      }
      return map[key] || key
    }
  }

  QtObject {
    id: fakePower
    property bool available: true
    property var profiles: ["power-saver", "balanced", "performance"]
    property string current: "balanced"
    property string degraded: ""
    property bool onBattery: true
    property string source: "battery"
    property bool batteryPresent: true
    property var batteryInfo: ({ present: true, percent: 76, status: "discharging", charging: false, timeSeconds: 8100, rateWatts: 11.4 })
    property var batteryDetails: null
    property bool chargeRateFresh: true
    property var asked: []
    property int refreshes: 0

    function request(profile, done) {
      asked = asked.concat([profile])
      current = profile
      if (typeof done === "function") done(0)
      return onBattery ? "battery" : "ac"
    }
    function refresh() { refreshes++ }
  }

  // Minimal bar stub for WidgetHosting + tooltip tracking.
  QtObject {
    id: fakeBar
    property var theme: testTheme
    property string fontFamily: "monospace"
    property string position: "top"
    property string pluginId: "floating-islands"
    property var barWidgetRegistry: null
    property var publicLayout: ({})
    property var shell: null
    property var lastTooltipTarget: null
    property string lastTooltipText: ""
    property int tooltipHides: 0
    function barSizeFor(name) { return 50 }
    function showTooltip(target, text) { lastTooltipTarget = target; lastTooltipText = text }
    function hideTooltip(target) {
      if (!target || target === lastTooltipTarget) {
        lastTooltipTarget = null
        lastTooltipText = ""
        tooltipHides++
      }
    }
  }

  WidgetHosting { id: hosting; bar: fakeBar }

  // Direct standalone BatteryButton (without bar facade so KeyboardPanel isn't loaded).
  BatteryButton {
    id: batteryBtn
    x: 20
    y: 20
    theme: testTheme
    strings: testStrings
    powerProfile: fakePower
    powerPanelId: "omarchy.power"
  }

  // Standalone BatteryButton wired to a mock tooltip/click bar facade.
  QtObject {
    id: mockFacade
    property var targets: []
    function registerClickTarget(t) { targets = targets.concat([t]) }
    function unregisterClickTarget(t) { targets = targets.filter(function(x) { return x !== t }) }
    function showTooltip(t, text) { fakeBar.showTooltip(t, text) }
    function hideTooltip(t) { fakeBar.hideTooltip(t) }
  }

  // Mock native omarchy.power widget to test coexistence without duplicate bar icons.
  Component {
    id: fakeNativePowerWidget
    Item {
      property var bar: null
      property string moduleName: ""
      property var settings: ({})
      property bool opened: false
      function open() { opened = true }
      function close() { opened = false }
      visible: fakePower.batteryPresent
      implicitWidth: fakePower.batteryPresent ? 30 : 0
      implicitHeight: 30
    }
  }

  // HostedIsland with a ControlCenterButton control, hosted omarchy.power, and trailing BatteryButton.
  HostedIsland {
    id: statusIsland
    x: 20
    y: 80
    theme: testTheme
    entries: [{ id: "omarchy.power", settings: {} }]
    hosting: hosting
    registry: ({ revision: 1, widgets: ({ "omarchy.power": { component: fakeNativePowerWidget, metadata: { firstParty: true } } }) })
    screenName: "DP-1"
    replacedIds: fakePower.batteryPresent ? ["omarchy.power"] : []
    control: Component {
      ControlCenterButton {
        theme: testTheme
        strings: testStrings
      }
    }
    trailing: Component {
      BatteryButton {
        theme: testTheme
        strings: testStrings
        powerProfile: fakePower
        powerPanelId: "omarchy.power"
      }
    }
  }

  SignalSpy { id: closeSpy; target: powerView; signalName: "closeRequested" }
  SignalSpy { id: panelSpy; target: powerView; signalName: "panelRequested" }

  BatteryPowerView {
    id: powerView
    x: 20
    y: 160
    width: Math.max(316, preferredWidth)
    theme: testTheme
    strings: testStrings
    provider: fakePower
    panelId: "omarchy.power"
  }

  TestCase {
    name: "BatteryWidget"
    when: windowShown

    function find(item, name) {
      if (!item) return null
      if (item.objectName === name) return item
      for (var i = 0; i < item.children.length; i++) {
        var found = find(item.children[i], name)
        if (found) return found
      }
      return null
    }

    function init() {
      failOnWarning(/TypeError|ReferenceError/)
      fakePower.available = true
      fakePower.profiles = ["power-saver", "balanced", "performance"]
      fakePower.current = "balanced"
      fakePower.onBattery = true
      fakePower.source = "battery"
      fakePower.batteryPresent = true
      fakePower.batteryInfo = ({ present: true, percent: 76, status: "discharging", charging: false, timeSeconds: 8100, rateWatts: 11.4 })
      fakePower.batteryDetails = null
      fakePower.chargeRateFresh = true
      fakePower.asked = []
      fakePower.refreshes = 0
      batteryBtn.defaultShowPercentage = false
      batteryBtn.percentageOverride = null
      batteryBtn.opened = false
      fakeBar.lastTooltipTarget = null
      fakeBar.lastTooltipText = ""
      fakeBar.tooltipHides = 0
      closeSpy.clear()
      panelSpy.clear()
      powerView.panelId = "omarchy.power"
      powerView.reset()
      wait(10)
    }

    function test_statesAndColors() {
      // Discharging
      compare(batteryBtn.visible, true)
      compare(batteryBtn.batteryState, "discharging")
      compare(find(batteryBtn, "batteryChargingIcon").visible, false)
      compare(find(batteryBtn, "batteryLevelGlyph").visible, true)
      verify(Qt.colorEqual(batteryBtn.glyphColor, testTheme.foreground))
      compare(batteryBtn.tooltipText, "Battery · 76% · On battery · 2h 15m")

      // Charging
      fakePower.onBattery = false
      fakePower.batteryInfo = ({ present: true, percent: 64, status: "charging", charging: true, timeSeconds: 2100, rateWatts: 22.0 })
      wait(10)
      compare(batteryBtn.batteryState, "charging")
      compare(find(batteryBtn, "batteryChargingIcon").visible, true)
      compare(find(batteryBtn, "batteryLevelGlyph").visible, false)
      verify(Qt.colorEqual(batteryBtn.glyphColor, testTheme.islandAccentText))
      compare(batteryBtn.tooltipText, "Battery · 64% · Charging · 35m")

      // Full
      fakePower.batteryInfo = ({ present: true, percent: 100, status: "full", charging: false, timeSeconds: 0, rateWatts: 0 })
      wait(10)
      compare(batteryBtn.batteryState, "full")
      compare(find(batteryBtn, "batteryChargingIcon").visible, false)
      compare(find(batteryBtn, "batteryLevelGlyph").visible, true)
      compare(batteryBtn.tooltipText, "Battery · 100% · Full")

      // Low battery
      fakePower.onBattery = true
      fakePower.batteryInfo = ({ present: true, percent: 14, status: "discharging", charging: false, timeSeconds: 1320, rateWatts: 9.8 })
      wait(10)
      compare(batteryBtn.batteryState, "low")
      compare(batteryBtn.lowBattery, true)
      verify(Qt.colorEqual(batteryBtn.glyphColor, testTheme.islandDangerText))
      compare(batteryBtn.tooltipText, "Battery · 14% · Low battery · 22m")
    }

    function test_batteryGlyphFillGeometry() {
      var fill = find(batteryBtn, "batteryLevelFill")
      var body = find(batteryBtn, "batteryLevelBody")
      verify(fill !== null && body !== null)
      var glyph = fill.parent.parent
      compare(glyph.size, 17)
      var unit = 17 / 24
      var halfStroke = glyph.strokeWidth / 2
      var center = 17 / 2
      // The fill is the body contour at the stroke's centre line, beneath the
      // stroke: it meets the stroke's inner edge on every side and never
      // reaches its outer edge.
      fuzzyCompare(body.x, center - 10 * unit, 0.001)
      fuzzyCompare(body.y, center - 5 * unit, 0.001)
      fuzzyCompare(body.width, 16 * unit, 0.001)
      fuzzyCompare(body.height, 10 * unit, 0.001)
      fuzzyCompare(body.radius, 2 * unit, 0.001)
      // The level crop spans the glyph's height, so only its right edge cuts.
      compare(fill.x, 0)
      compare(fill.y, 0)
      compare(fill.height, glyph.height)
      var cavityLeft = (2 + halfStroke) * unit
      var cavityWidth = (16 - glyph.strokeWidth) * unit
      for (const level of [0, 10, 50, 80, 99]) {
        fakePower.batteryInfo = ({ present: true, percent: level, status: "discharging", charging: false })
        fuzzyCompare(fill.width, cavityLeft + cavityWidth * level / 100, 0.001)
        compare(fill.clip, true)
        compare(fill.visible, level > 0)
      }
      fakePower.batteryInfo = ({ present: true, percent: 100, status: "discharging", charging: false })
      compare(fill.clip, false, "a full battery is not cut at all")
      verify(fill.visible)
      fakePower.batteryInfo = ({ present: true, percent: 50, status: "charging", charging: true })
      verify(!find(batteryBtn, "batteryLevelGlyph").visible)
      verify(find(batteryBtn, "batteryChargingIcon").visible)
    }

    function test_iconOnlyAndPercentageToggle() {
      compare(batteryBtn.showPercentage, false)
      compare(find(batteryBtn, "batteryPercentageLabel").visible, false)
      var iconWidth = batteryBtn.implicitWidth

      // Right-click toggles percentage presentation (parity with omarchy.power).
      mouseClick(batteryBtn, batteryBtn.width / 2, batteryBtn.height / 2, Qt.RightButton)
      wait(10)
      compare(batteryBtn.showPercentage, true)
      compare(find(batteryBtn, "batteryPercentageLabel").visible, true)
      compare(find(batteryBtn, "batteryPercentageLabel").text, "76%")
      verify(batteryBtn.implicitWidth > iconWidth, "icon + percentage expands width cleanly")

      // Right-click again returns to icon-only.
      mouseClick(batteryBtn, batteryBtn.width / 2, batteryBtn.height / 2, Qt.RightButton)
      wait(10)
      compare(batteryBtn.showPercentage, false)
      compare(batteryBtn.implicitWidth, iconWidth)
    }

    function test_gracefulWithoutBattery() {
      var widthWithBattery = statusIsland.implicitWidth
      fakePower.batteryPresent = false
      fakePower.batteryInfo = ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0, rateWatts: 0 })
      wait(10)

      compare(batteryBtn.visible, false, "hidden cleanly on systems without a battery")
      batteryBtn.open()
      compare(batteryBtn.opened, false, "cannot open without a battery")
      verify(statusIsland.implicitWidth < widthWithBattery, "HostedIsland collapses trailing slot width when no battery")

      // Restoring battery makes it reappear cleanly (no stuck visibility).
      fakePower.batteryPresent = true
      fakePower.batteryInfo = ({ present: true, percent: 88, status: "discharging", charging: false, timeSeconds: 3600, rateWatts: 8.5 })
      wait(10)
      compare(batteryBtn.visible, true)
      compare(statusIsland.implicitWidth, widthWithBattery)
    }

    function test_popoutContractAndHandover() {
      var ccBtn = statusIsland.controlItem
      var trailBat = statusIsland.trailingItem
      verify(ccBtn !== null && trailBat !== null)

      trailBat.opened = true
      hosting.requestPopout("floating-islands", trailBat)
      compare(hosting.activePopout, trailBat)

      ccBtn.opened = true
      hosting.requestPopout("floating-islands", ccBtn)
      compare(trailBat.opened, false, "Battery hands over to Control Center in one step")
      compare(hosting.activePopout, ccBtn)

      trailBat.opened = true
      hosting.requestPopout("floating-islands", trailBat)
      compare(ccBtn.opened, false, "Control Center hands over to Battery in one step")
      compare(hosting.activePopout, trailBat)

      trailBat.triggerPress(Qt.LeftButton)
      compare(trailBat.opened, false, "forwarded left-click toggles Battery closed")
      hosting.releasePopout("floating-islands", trailBat)
      compare(hosting.activePopout, null)
    }

    function test_directBatteryPowerViewAndKeyboard() {
      // Standalone Battery & Power panel is headerless with zero reserved title space,
      // while preserving its accessible name.
      compare(find(powerView, "batteryPanelTitle"), null, "redundant standalone title removed")
      compare(powerView.Accessible.name, "Battery & Power")
      compare(powerView.implicitHeight, Math.ceil(find(powerView, "batteryPowerPage").implicitHeight))
      compare(find(powerView, "powerPageHeadline").text, "76%")
      compare(find(powerView, "powerPageSourceValue").text, "On battery")
      compare(fakePower.refreshes, 1, "reset() refreshes powerProfile once")

      // Redundant native "All power settings" fallback is removed after verified parity.
      compare(find(powerView, "powerOpenNative"), null, "redundant native power fallback eliminated")

      // Keyboard navigation across profiles and Escape dismissal.
      powerView.forceActiveFocus()
      powerView.reset()
      compare(powerView.focusedControl().objectName, "profile:balanced", "starts on active profile")

      keyClick(Qt.Key_Right)
      verify(powerView.keyboardShown, "keyboard focus ring enabled on key nav")
      compare(powerView.focusedControl().objectName, "profile:performance")
      keyClick(Qt.Key_Space)
      compare(fakePower.asked, ["performance"], "Space activates focused profile")

      keyClick(Qt.Key_Escape)
      compare(closeSpy.count, 1, "Escape dismisses direct Battery & Power panel")
    }

    function test_powerSourceConsistencyAndHoldingDetails() {
      // Even if provider.onBattery/source briefly lags as AC during disconnect,
      // a discharging battery must consistently report "On battery" as Power source.
      fakePower.onBattery = false
      fakePower.source = "ac"
      fakePower.batteryInfo = ({ present: true, percent: 79, status: "discharging", charging: false, timeSeconds: 5520, rateWatts: 17.6 })
      wait(10)
      compare(find(powerView, "powerPageStatus").text, "On battery · 1h 32m")
      compare(find(powerView, "powerPageSourceValue").text, "On battery")
      compare(find(powerView, "powerPageMetricValue").text, "17.6 W")

      // AC reconnect with charge-limit holding shows AC power, threshold marker, and capacity/cycles.
      fakePower.batteryInfo = ({ present: true, percent: 80, status: "holding", charging: false, timeSeconds: 0, rateWatts: 0 })
      fakePower.batteryDetails = ({ percentage: "80%", state: "holding", holding: true, rate: "0W", size: "34Wh", time: "", cycles: "0", threshold: "75-80%", limitPercent: 80 })
      wait(10)
      compare(batteryBtn.batteryState, "holding")
      compare(batteryBtn.tooltipText, "Battery · 80% · Charge limit")
      compare(find(powerView, "powerPageStatus").text, "Charge limit")
      compare(find(powerView, "powerPageSourceValue").text, "AC power")
      compare(find(powerView, "powerPageLimitMarker").visible, true)
      compare(find(powerView, "powerPageMetricValue").text, "75-80%")
      compare(find(powerView, "powerPageMetaRow").visible, true)
      compare(find(powerView, "powerPageMetaValue").text, "34Wh · 0 cycles")

      // Fresh AC plug-in while charge rate is settling must ignore stale holding/discharging details.
      fakePower.chargeRateFresh = false
      fakePower.batteryInfo = ({ present: true, percent: 68, status: "charging", charging: true, timeSeconds: 1800, rateWatts: 0 })
      fakePower.batteryDetails = ({ percentage: "68%", state: "discharging", holding: true, rate: "12W", size: "34Wh", time: "2h 10m", cycles: "0", threshold: "75-80%", limitPercent: 80 })
      wait(10)
      compare(find(powerView, "powerPageStatus").text, "Charging · 30m")
      compare(find(powerView, "powerPageSourceValue").text, "AC power")
    }

    function test_accessibilityMetadata() {
      compare(batteryBtn.Accessible.role, Accessible.Button)
      compare(batteryBtn.Accessible.name, "Open Battery & Power")
      compare(batteryBtn.Accessible.description, "Battery · 76% · On battery · 2h 15m")
    }

    function test_nativePowerCoexistenceWithoutDuplicate() {
      var slots = statusIsland.describeSlots()
      compare(slots.length, 1)
      compare(slots[0].id, "omarchy.power")
      compare(slots[0].visible, false, "native omarchy.power bar button is collapsed while BatteryButton is active")
      compare(slots[0].width, 0, "native omarchy.power takes zero bar width")
      verify(hosting.panelIds(false).indexOf("omarchy.power") !== -1, "native omarchy.power remains summonable for advanced handover")
      verify(hosting.summon("omarchy.power"), "summon('omarchy.power') opens native power panel")
      verify(hosting.isOpen("omarchy.power"))
      hosting.hide("omarchy.power")
      verify(!hosting.isOpen("omarchy.power"))
    }
  }
}
