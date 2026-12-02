import QtQuick
import QtTest
import "../../plugin/core"
import "../../plugin/theme"
import "../../plugin/widgets"

// Verifies HostedIsland hosting of single and multiple omarchy.indicators-shaped
// instances across idle reveal, active, alwaysShow, and generic hosted
// coexistence. The native compatibility fixture exercises the real handler.
Item {
  id: scene
  width: 600
  height: 120

  Theme { id: testTheme }

  QtObject {
    id: testBar
    property var theme: testTheme
    property string fontFamily: "sans-serif"
    property string position: "top"
    property var publicLayout: ({})
    property var shell: null
    property var barWidgetRegistry: registry
    property string pluginId: "floating-islands"
    function barSizeFor() { return 40 }
    function showTooltip() {}
    function hideTooltip() {}
  }

  WidgetHosting {
    id: hosting
    bar: testBar
    unnumbered: ["omarchy.indicators"]
  }

  Component {
    id: fakeIndicatorsComponent
    Item {
      id: ind
      property var bar: null
      property string moduleName: ""
      property var settings: ({})
      property bool recordingActive: false
      property bool sudoActive: false
      property bool remoteActive: false
      property bool alwaysShow: settings && settings.alwaysShow === true
      property int activeCount: (recordingActive ? 1 : 0) + (sudoActive ? 1 : 0) + (remoteActive ? 1 : 0)
      implicitWidth: alwaysShow ? 48 : (activeCount * 24)
      implicitHeight: 24
      visible: true

      // Mirrors native hiddenBlockZone reaching past fixedEdge:"end".
      Item {
        objectName: "hiddenBlockZone"
        x: -168
        y: 0
        width: 168 + ind.implicitWidth
        height: 24
      }
    }
  }

  Component {
    id: fakePowerComponent
    Item {
      property var bar: null
      property string moduleName: ""
      property var settings: ({})
      implicitWidth: 20
      implicitHeight: 20
      visible: true
    }
  }

  QtObject {
    id: registry
    property int revision: 1
    property var widgets: ({
      "omarchy.indicators": {
        component: fakeIndicatorsComponent,
        metadata: { firstParty: true, displayName: "Indicators" }
      },
      "omarchy.power": {
        component: fakePowerComponent,
        metadata: { firstParty: true, displayName: "Power" }
      }
    })
  }

  HostedIsland {
    id: island
    theme: testTheme
    hosting: hosting
    registry: registry
    screenName: "DP-1"
    entries: [{ id: "omarchy.indicators", settings: { items: ["ScreenRecording", "PasswordlessSudo", "RemoteSession"] }, extra: true }]
  }

  TestCase {
    name: "IndicatorsHosting"
    when: windowShown

    function findHostedSlots(node, out) {
      if (!node) return out
      if (node.objectName === "hostedSlot") out.push(node)
      var kids = node.children || []
      for (var i = 0; i < kids.length; i++) findHostedSlots(kids[i], out)
      return out
    }

    function findLoaderItem(node) {
      if (!node) return null
      if (node.item !== undefined && node.item !== null) return node.item
      var kids = node.children || []
      for (var i = 0; i < kids.length; i++) {
        var found = findLoaderItem(kids[i])
        if (found) return found
      }
      return null
    }

    function slotItem(index) {
      var slots = findHostedSlots(island, [])
      if (index >= slots.length) return null
      return findLoaderItem(slots[index])
    }

    function init() {
      island.entries = []
      wait(50)
      island.entries = [{ id: "omarchy.indicators", settings: { items: ["ScreenRecording", "PasswordlessSudo", "RemoteSession"] }, extra: true }]
      wait(50)
    }

    function test_idleIndividualSimultaneousUnavailable() {
      var ind = slotItem(0)
      verify(ind !== null)
      compare(ind.moduleName, "omarchy.indicators")
      compare(ind.settings.items.length, 3)

      // Idle: the revealable group leaves only its narrow hover strip.
      verify(!island.empty)
      compare(island.describeSlots()[0].width, 2 * testTheme.m.buttonInset)
      compare(island.describeSlots()[0].idleReveal, true)

      // Individual active: Recording
      ind.recordingActive = true
      wait(50)
      compare(ind.implicitWidth, 24)
      verify(ind.visible)
      verify(!island.empty)
      compare(island.describeSlots()[0].width, Math.max(24, testTheme.m.statusSlot))

      // Simultaneous active: Recording + PasswordlessSudo + RemoteSession
      ind.sudoActive = true
      ind.remoteActive = true
      wait(50)
      verify(island.describeSlots()[0].width >= 72)

      // Return to idle
      ind.recordingActive = false
      ind.sudoActive = false
      ind.remoteActive = false
      wait(50)
      compare(island.describeSlots()[0].width, 2 * testTheme.m.buttonInset)

      // Unavailable / unplaced
      island.entries = []
      wait(50)
      verify(island.empty)
      compare(island.describeSlots().length, 0)
    }

    function test_activeOnlyIndicatorsLeaveZeroResidualGapBesideGenericWidget() {
      island.entries = [
        { id: "omarchy.power", settings: {} },
        { id: "omarchy.indicators", settings: { items: ["RemoteSession"] }, extra: true }
      ]
      wait(50)

      var power = slotItem(0)
      var ind = slotItem(1)
      verify(power !== null && ind !== null)
      verify(!island.empty)

      var slots = findHostedSlots(island, [])
      compare(slots.length, 2)
      // Idle indicators slot takes 0 width and adds no itemGap.
      compare(slots[1].width, 0)
      var expectedWidth = slots[0].width + island.paddingLeft + island.paddingRight + 2 * island.borderWidth
      compare(island.implicitWidth, expectedWidth)

      // Activating indicator adds itemGap + contentWidth cleanly.
      ind.remoteActive = true
      wait(50)
      verify(slots[1].width >= testTheme.m.itemGap + testTheme.m.statusSlot)
    }

    function test_multipleIndicatorInstancesAndAlwaysShow() {
      island.entries = [
        { id: "omarchy.indicators", settings: { items: ["PasswordlessSudo"], alwaysShow: false }, extra: true },
        { id: "omarchy.indicators", key: "omarchy.indicators#1", settings: { items: ["NightLight"], alwaysShow: true }, extra: true }
      ]
      wait(50)

      var first = slotItem(0)
      var second = slotItem(1)
      verify(first !== null && second !== null)
      compare(first.moduleName, "omarchy.indicators")
      compare(second.moduleName, "omarchy.indicators")
      compare(first.settings.items, ["PasswordlessSudo"])
      compare(second.settings.items, ["NightLight"])
      compare(hosting.itemsFor("omarchy.indicators").length, 2)

      // First preserves idle reveal, second has alwaysShow: true (48 px).
      var slots = findHostedSlots(island, [])
      compare(slots[0].width, 2 * testTheme.m.buttonInset)
      verify(slots[1].width >= 48)
    }
  }
}
