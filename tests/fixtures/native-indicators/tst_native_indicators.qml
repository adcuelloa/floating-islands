import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import NativeIndicators as Native
import "../../../plugin/components"
import "../../../plugin/core"
import "../../../plugin/theme"
import "../../../plugin/widgets"

Item {
  id: scene
  width: 650
  height: 1040

  Theme { id: testTheme }

  QtObject {
    id: remote
    property bool active: false
    property var peers: []
    property int refreshes: 0
    function refresh() { refreshes++ }
  }

  QtObject {
    id: nightlight
    property bool enabled: false
    function setNightlight(value) { enabled = value }
  }

  QtObject {
    id: testShell
    property bool remoteAvailable: true
    property int writes: 0
    property QtObject entry: QtObject {
      function firstPartyServiceFor() { return null }
      function updateEntryInline() { testShell.writes++; return true }
    }

    function pluginShellForBarEntry() { return entry }
    function firstPartyServiceFor(id) {
      if (id === "omarchy.remote-session") return remoteAvailable ? remote : null
      if (id === "omarchy.nightlight") return nightlight
      return null
    }
  }

  QtObject {
    id: bar
    property var theme: testTheme
    property var publicLayout: ({})
    property var shell: testShell
    property var barWidgetRegistry: registry
    property string position: "top"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property string pluginId: "floating-islands"
    property string tooltip: ""
    property var tooltipTarget: null
    property bool tooltipPrivate: false
    function barSizeFor() { return 50 }
    function showTooltip(target, text, privateContent) {
      if (!text) { hideTooltip(tooltipTarget); return }
      tooltipTarget = target
      tooltip = text
      tooltipPrivate = privateContent
    }
    function hideTooltip(target) {
      if (target && target !== tooltipTarget) return
      tooltipTarget = null
      tooltip = ""
    }
  }

  WidgetHosting {
    id: hosting
    bar: bar
    unnumbered: ["omarchy.indicators"]
  }

  Component {
    id: nativeComponent
    Native.Indicators {}
  }

  Component {
    id: controlCenterEntry
    ControlCenterButton { theme: testTheme; strings: english }
  }

  Component {
    id: siblingComponent
    Item {
      implicitWidth: 44
      implicitHeight: 32
      Text {
        anchors.centerIn: parent
        text: "•••"
        color: testTheme.foreground
      }
    }
  }

  QtObject {
    id: registry
    property int revision: 0
    property var widgets: ({
      "omarchy.indicators": { component: nativeComponent, metadata: { firstParty: true } },
      "fixture.sibling": { component: siblingComponent }
    })
  }

  // Two output instances share one hosting coordinator, as in Bar.qml.
  Rectangle {
    id: barPreview
    width: 650
    height: 114
    color: testTheme.background

    Text {
      x: 14
      y: 10
      text: "Synthetic indicator states"
      color: testTheme.foreground
      font.pixelSize: 15
    }

    Rectangle {
      x: 14
      y: 44
      width: 108
      height: 40
      radius: testTheme.m.islandRadius
      color: testTheme.surface
      Text { anchors.centerIn: parent; text: "●   ○   ○"; color: testTheme.foreground }
    }

    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      y: 44
      width: 92
      height: 40
      radius: testTheme.m.islandRadius
      color: testTheme.surface
      Text { anchors.centerIn: parent; text: "12:34"; color: testTheme.foreground }
    }

    HostedIsland {
      id: island
      anchors.right: parent.right
      anchors.rightMargin: 14
      y: 44
      theme: testTheme
      hosting: hosting
      registry: registry
      screenName: "fixture-output"
      entries: []
    }
  }

  HostedIsland {
    id: second
    x: 10
    y: 128
    theme: testTheme
    hosting: hosting
    registry: registry
    screenName: "fixture-secondary"
    entries: []
  }

  QtObject {
    id: english
    property var catalog: ({})
    function t(key) { return catalog[key] || key }
  }

  Rectangle {
    id: batteryPreview
    y: 180
    width: 382
    height: 110
    color: testTheme.background
    visible: false

    Text {
      x: 12
      y: 8
      text: "Battery · synthetic charge · 17 px glyphs"
      color: testTheme.foreground
    }

    Row {
      x: 12
      y: 33
      spacing: 12

      Repeater {
        model: [0, 10, 50, 80, 100, "Charging"]

        Column {
          required property var modelData
          spacing: 7

          Island {
            width: 48
            height: implicitHeight
            theme: testTheme

            Item {
              width: 38
              height: 32
              BatteryGlyph {
                anchors.centerIn: parent
                visual: ({ level: Number(modelData) / 100, charging: modelData === "Charging" })
                color: modelData === 10 ? testTheme.islandDangerText : testTheme.foreground
              }
            }
          }

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: typeof modelData === "number" ? modelData + "%" : modelData
            font.pixelSize: 11
            color: testTheme.foreground
          }
        }
      }
    }
  }

  Rectangle {
    id: displaysPreview
    y: 300
    width: 420
    height: displayView.implicitHeight + 24
    color: testTheme.background
    visible: false

    ControlCenterView {
      id: displayView
      x: 12
      y: 12
      width: parent.width - 24
      height: implicitHeight
      theme: testTheme
      strings: english
      screenWidth: 1536
      page: "displays"
      displaysPanelId: "omarchy.monitor"
      displays: ({
        available: true, focusedMonitor: "eDP-1", textSizePx: 12, txState: "idle",
        displays: [{
          name: "eDP-1", enabled: true, focused: true, width: 1920, height: 1080, x: 0, y: 0,
          refreshRate: 60, scale: 1.25, transform: 0, mirrorOf: "none", brightness: 65,
          availableModes: ["1920x1080@144.00Hz", "1920x1080@60.00Hz"]
        }]
      })
    }
  }

  TestCase {
    name: "InstalledNativeIndicators"
    when: windowShown

    readonly property var defaults: [
      { id: "fixture.sibling" },
      { id: "omarchy.indicators", extra: true, settings: {} }
    ]

    function nativeWidget(index) { return hosting.itemsFor("omarchy.indicators")[index] }

    function respond(program, args, status) {
      const log = ProcessTrap.log
      for (let i = log.length - 1; i >= 0; i--) {
        const process = log[i]
        if (!process || !process.running || process.command[0] !== program || process.command[1] !== args) continue
        if (program === "omarchy-reminder") {
          process.stdout.text = status === 0 ? '{"count":0,"tooltip":""}' : ""
          process.stdout.streamFinished()
        }
        // An indicator can retire its active copy as soon as the status
        // signal is delivered. Finish the process stub before emitting it.
        process.running = false
        process.exited(status, 0)
      }
    }

    function settle(recording, privilege) {
      respond("omarchy-capture-screenrecording", "--status", recording ? 0 : 1)
      respond("omarchy-sudo-passwordless", "--active", privilege ? 0 : 1)
      respond("omarchy-reminder", "show", 0)
    }

    function save(item, name) {
      if (Native.FixtureConfig.evidence === "") return
      const capture = { finished: false, saved: false }
      verify(item.grabToImage(function(result) {
        capture.saved = result.saveToFile(Native.FixtureConfig.evidence + "/" + name + ".png")
        capture.finished = true
      }), name)
      tryVerify(function() { return capture.finished }, 5000, name)
      verify(capture.saved, name)
    }

    function activeButton(item, moduleName) {
      if (item.indicatorBlock === "active" && item.moduleName === moduleName && item.visible && item.tooltipText) return item
      for (const child of item.children) {
        const found = activeButton(child, moduleName)
        if (found) return found
      }
      return null
    }

    function init() {
      Commons.Style.reduceMotion = true
      ProcessTrap.clear()
      Commons.Util.ran = []
      Quickshell.detached = []
      remote.peers = []
      remote.active = false
      remote.refreshes = 0
      testShell.remoteAvailable = true
      nightlight.enabled = false
      island.entries = defaults
      tryVerify(function() { return nativeWidget(0) && nativeWidget(0).bar !== null })
      settle(false, false)
    }

    function cleanup() {
      mouseMove(scene, 4, 4)
      island.leading = null
      island.entries = []
      second.entries = []
      wait(25)
    }

    function test_nativeVisibilityHoverAndActions() {
      const widget = nativeWidget(0)
      tryCompare(widget, "implicitWidth", 0)
      compare(island.describeSlots()[1].idleReveal, true)
      const idle = 44 + 4 * testTheme.m.buttonInset + testTheme.m.itemGap + 2 * island.borderWidth
      tryCompare(island, "implicitWidth", idle)
      save(barPreview, "01-idle-synthetic")

      // This point sits inside HostedIsland's narrow strip on either native build.
      const at = widget.mapToItem(barPreview, widget.width - 4, widget.height / 2)
      mouseMove(barPreview, at.x, at.y)
      tryCompare(widget, "revealInactiveIndicators", true)
      tryVerify(function() { return widget.implicitWidth > 0 })
      save(barPreview, "05-hover-reveal-synthetic")
      mouseMove(scene, 4, 4)
      tryCompare(widget, "revealInactiveIndicators", false)
      tryCompare(island, "implicitWidth", idle)

      widget.refresh()
      settle(true, false)
      tryCompare(widget, "activeIndicatorIds", ["ScreenRecording"])
      tryVerify(function() { return island.implicitWidth > idle })
      settle(true, false)
      save(barPreview, "02-recording-synthetic")
      const one = island.implicitWidth

      // The on-bar action and tooltip must still belong to the native button.
      const recording = activeButton(widget, "ScreenRecording")
      verify(recording !== null)
      compare(recording.recording, true)
      wait(30)
      const recordingPoint = recording.mapToItem(barPreview, recording.width / 2, recording.height / 2)
      mouseMove(barPreview, recordingPoint.x, recordingPoint.y)
      tryCompare(widget, "revealInactiveIndicators", true)
      wait(30)
      const hoveredPoint = recording.mapToItem(barPreview, recording.width / 2, recording.height / 2)
      fuzzyCompare(hoveredPoint.x, recordingPoint.x, 1)
      mouseMove(recording, recording.width / 2 + 1, recording.height / 2)
      tryCompare(bar, "tooltip", "bar.stopRecording")
      compare(bar.tooltipPrivate, true)
      mouseClick(recording, recording.width / 2 + 1, recording.height / 2)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])
      keyClick(Qt.Key_Tab)
      verify(!widget.activeFocus)

      mouseMove(scene, 4, 4)
      tryCompare(widget, "revealInactiveIndicators", false)
      remote.active = true
      widget.refresh()
      settle(true, true)
      tryVerify(function() { return widget.activeIndicatorIds.length === 3 })
      settle(true, true)
      tryVerify(function() { return island.implicitWidth > one })
      save(barPreview, "03-multiple-synthetic")

      remote.active = false
      widget.refresh()
      settle(false, false)
      tryCompare(widget, "implicitWidth", 0)
      tryCompare(island, "implicitWidth", idle)
      save(barPreview, "04-return-to-idle-synthetic")
    }

    function test_nativeProxyAndBroadcast() {
      const widget = nativeWidget(0)
      second.entries = [{ id: "omarchy.indicators", settings: { items: ["RemoteSession"] } }]
      tryVerify(function() { return nativeWidget(1) && nativeWidget(1).bar !== null })
      const other = nativeWidget(1)
      compare(second.describeSlots()[0].width, 0)
      island.leading = controlCenterEntry
      tryVerify(function() { return !!island.leadingItem })
      compare(nativeWidget(0), widget)
      island.leading = null
      tryCompare(island, "leadingItem", null)
      compare(nativeWidget(0), widget)
      const entry = widget.bar.shell
      compare(entry.firstPartyServiceFor("omarchy.media"), null)
      compare(hosting.facadeFor("fixture.sibling").shell, testShell.entry)
      verify(entry.updateEntryInline("omarchy.indicators", {}))
      verify(testShell.writes > 0)
      const before = remote.refreshes
      widget.broadcast("refresh")
      verify(remote.refreshes >= before + 2)
      remote.active = true
      tryCompare(other, "activeIndicatorIds", ["RemoteSession"])
      tryVerify(function() { return second.describeSlots()[0].width > 0 })
      testShell.remoteAvailable = false
      tryCompare(other, "implicitWidth", 0)
      compare(second.describeSlots()[0].idleReveal, false)
    }

    function test_visualRefinements() {
      if (!Native.FixtureConfig.evidence) return
      const request = new XMLHttpRequest()
      request.open("GET", Qt.resolvedUrl("../../../plugin/i18n/en.json"), false)
      request.send()
      english.catalog = JSON.parse(request.responseText)
      batteryPreview.visible = true
      displaysPreview.visible = true
      save(batteryPreview, "06-battery-dark")
      save(displaysPreview, "08-displays-dark")

      const color = Commons.Color
      const dark = [color.background, color.foreground, color.muted, color.accent, color.urgent, color.bar.background, color.bar.text, color.popups.background]
      try {
        color.background = "#f6f4ef"
        color.foreground = "#201e1b"
        color.muted = "#625c54"
        color.accent = "#855519"
        color.urgent = "#953421"
        color.bar.background = color.background
        color.bar.text = color.foreground
        color.popups.background = color.background
        save(batteryPreview, "07-battery-light")
        save(displaysPreview, "09-displays-light")
        save(barPreview, "10-idle-synthetic-light")
      } finally {
        color.background = dark[0]
        color.foreground = dark[1]
        color.muted = dark[2]
        color.accent = dark[3]
        color.urgent = dark[4]
        color.bar.background = dark[5]
        color.bar.text = dark[6]
        color.popups.background = dark[7]
        batteryPreview.visible = false
        displaysPreview.visible = false
      }
    }

    function test_alwaysShowAndUnavailable() {
      const widget = nativeWidget(0)
      island.entries = [defaults[0], { id: "omarchy.indicators", settings: { alwaysShow: true } }]
      compare(nativeWidget(0), widget)
      tryCompare(widget, "alwaysShowIndicators", true)
      tryVerify(function() { return widget.implicitWidth > 24 })
      const available = registry.widgets
      registry.widgets = { "fixture.sibling": available["fixture.sibling"] }
      tryVerify(function() { return !nativeWidget(0) })
      compare(island.describeSlots()[1].registered, false)
      compare(island.describeSlots()[1].width, 0)
      registry.widgets = available
      tryVerify(function() { return !!nativeWidget(0) })
    }
  }
}
