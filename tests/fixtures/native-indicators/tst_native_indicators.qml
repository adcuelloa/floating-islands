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
  height: 1160
  // The hosted sibling's width, to crowd the output (CC8.6 finding A).
  property real siblingWidth: 44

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
      implicitWidth: scene.siblingWidth
      implicitHeight: 32
      Text {
        anchors.centerIn: parent
        text: "•••"
        color: testTheme.foreground
      }
    }
  }

  // Stand-ins for the permanent status utilities: a glyph in a status slot.
  component StatusGlyph: Item {
    property string glyph: ""
    implicitWidth: testTheme.m.statusSlot
    implicitHeight: 32
    Text {
      anchors.centerIn: parent
      text: parent.glyph
      color: testTheme.foreground
      font.family: "JetBrainsMono Nerd Font"
      font.pixelSize: 15
    }
  }
  Component { id: bluetoothComponent; StatusGlyph { glyph: "\u{f00af}" } }
  Component { id: networkComponent; StatusGlyph { glyph: "\u{f05a9}" } }
  Component { id: audioComponent; StatusGlyph { glyph: "\u{f057e}" } }
  Component { id: monitorComponent; StatusGlyph { glyph: "\u{f0379}" } }

  QtObject {
    id: registry
    property int revision: 0
    property var widgets: ({
      "omarchy.indicators": { component: nativeComponent, metadata: { firstParty: true } },
      "fixture.sibling": { component: siblingComponent },
      "omarchy.bluetooth": { component: bluetoothComponent },
      "omarchy.network": { component: networkComponent },
      "fixture.audio": { component: audioComponent, metadata: { category: "Audio" } },
      "omarchy.monitor": { component: monitorComponent }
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

  // A second, narrower output sharing the hosting coordinator.
  Rectangle {
    id: narrowPreview
    y: 1040
    width: 420
    height: 114
    color: testTheme.background

    HostedIsland {
      id: narrow
      anchors.right: parent.right
      anchors.rightMargin: 14
      y: 44
      theme: testTheme
      hosting: hosting
      registry: registry
      screenName: "fixture-narrow"
      entries: []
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

    // Evidence only: one frame of a transition, saved without waiting so the
    // animation keeps its pace.
    property int pendingFrames: 0
    function frame(label, n) {
      if (Native.FixtureConfig.evidence === "") return
      pendingFrames++
      barPreview.grabToImage(function(result) {
        result.saveToFile(Native.FixtureConfig.evidence + "/cc861-" + label + "-" + String(n).padStart(2, "0") + ".png")
        pendingFrames--
      })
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
      island.dynamicIndicators = false
      island.replacedIds = []
      island.control = null
      island.entries = []
      second.entries = []
      narrow.entries = []
      narrow.dynamicIndicators = false
      if ("availableWidth" in island) island.availableWidth = -1
      if ("availableWidth" in narrow) narrow.availableWidth = -1
      scene.siblingWidth = 44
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
      island.control = controlCenterEntry
      tryVerify(function() { return !!island.controlItem })
      compare(nativeWidget(0), widget)
      island.control = null
      tryCompare(island, "controlItem", null)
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

    // ------------------------------------- CC8.5 dynamic indicator buttons

    // The Control Center's default (Settings.hostedEntries and
    // presentationOrder): one native instance per indicator, leading the
    // island, then the other widgets, Bluetooth, Wi-Fi, Audio and Displays.
    readonly property var dynamicIds: ["PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder"]
    readonly property var dynamicEntries: dynamicIds.map(function(id) {
      return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, extra: true, instance: 0, settings: { items: [id] } }
    }).concat([
      { id: "fixture.sibling" },
      { id: "omarchy.bluetooth" },
      { id: "omarchy.network" },
      { id: "fixture.audio" },
      { id: "omarchy.monitor" }
    ])

    function slotOf(id) {
      const slots = island.describeSlots()
      for (let i = 0; i < slots.length; i++) if (slots[i] && (slots[i].key === id || slots[i].id === id)) return slots[i]
      return null
    }

    // The native instance that shows one indicator.
    function dyn(name, within) {
      const owner = within || island
      const widgets = hosting.itemsFor("omarchy.indicators")
      for (const widget of widgets) {
        const entries = widget.indicatorEntries
        if (entries.length !== 1 || widget.entryId(entries[0]) !== name) continue
        let p = widget
        while (p && p !== owner) p = p.parent
        if (p) return widget
      }
      return null
    }

    function cellOf(item) {
      for (let p = item; p; p = p.parent) if (p.objectName === "hostedSlot") return p
      return null
    }

    // Row widths settle at polish time, so expected widths are computed and
    // waited for rather than read back.
    function idleWidth() {
      const gap = testTheme.m.itemGap
      return 2 * testTheme.m.buttonInset + 2 * island.borderWidth
        + 44 + 3 * (gap + testTheme.m.statusSlot) + gap + island.controlItem.width
    }
    // n active indicator buttons: one status slot each, item gaps between
    // them, the group spacing after them, and the sibling's own gap.
    function activeWidth(n) {
      return n === 0 ? 0 : n * testTheme.m.statusSlot + (n - 1) * testTheme.m.itemGap
        + testTheme.m.buttonInset + testTheme.m.itemGap
    }

    function enterDynamic() {
      island.dynamicIndicators = true
      island.replacedIds = ["omarchy.monitor"]
      island.control = controlCenterEntry
      island.entries = dynamicEntries
      tryVerify(function() { return !!island.controlItem && island.controlItem.width > 0 })
      tryVerify(function() { return dynamicIds.every(function(id) { return dyn(id) && dyn(id).bar !== null }) })
      settle(false, false)
      for (const id of dynamicIds) tryCompare(dyn(id), "implicitWidth", 0)
      tryCompare(island, "implicitWidth", idleWidth())
      return idleWidth()
    }

    function activate(recording, privilege, remoteActive) {
      remote.active = remoteActive
      // As the native helpers do (omarchy.indicators refresh): every
      // per-indicator instance re-probes.
      dyn("ScreenRecording").broadcast("refresh")
      settle(recording, privilege)
      // Active copies probe the native status once more when they load.
      wait(20)
      settle(recording, privilege)
    }

    function controlX() { return island.controlItem.mapToItem(barPreview, 0, 0).x }
    function siblingX() { return hosting.itemsFor("fixture.sibling")[0].mapToItem(barPreview, 0, 0).x }

    function sceneRect(item) {
      const p = item.mapToItem(barPreview, 0, 0)
      return { x: p.x, y: p.y, width: item.width * item.scale, height: item.height }
    }

    // Glyphs a native instance currently draws, revealed or active.
    function visibleGlyphs(widget) {
      const out = []
      function walk(item) {
        if (item.moduleName && item.indicatorBlock && item.visible && item.width > 0 && item.opacity > 0
            && (item.indicatorBlock === "active" || !item.concealed)) out.push(item)
        for (const child of item.children) walk(child)
      }
      walk(widget)
      return out
    }

    function glyphRect(glyph) {
      const a = glyph.mapToItem(barPreview, 0, 0)
      const b = glyph.mapToItem(barPreview, glyph.width, glyph.height)
      return { x: Math.min(a.x, b.x), width: Math.abs(b.x - a.x) }
    }

    function anyRevealed() { return dynamicIds.some(function(id) { return dyn(id).revealInactiveIndicators }) }

    // On every rendered frame for `ms`: every drawn indicator glyph lies
    // inside its own slot and the island and overlaps neither another
    // indicator button nor a neighbouring widget; no slot is narrower than
    // what it draws; no inactive glyph is revealed; the sibling widget and the
    // Control Center hold still. Returns the frames' { width, scale } for
    // the indicator named in `watch`.
    function watchFrames(label, ms, watch) {
      const row = cellOf(dyn("ScreenRecording")).parent
      const neighbours = hosting.itemsFor("fixture.sibling").concat(hosting.itemsFor("omarchy.bluetooth"))
      const anchor = controlX()
      const sibling = siblingX()
      const seen = []
      const until = Date.now() + ms
      let n = 0
      while (Date.now() < until) {
        waitForRendering(barPreview, 50)
        waitForItemPolished(row)
        n++
        compare(controlX(), anchor, label + ": control moved")
        compare(siblingX(), sibling, label + ": the widget after the indicators moved")
        verify(!anyRevealed(), label + ": an inactive indicator was revealed")
        const islandRect = sceneRect(island)
        const drawn = []
        for (const id of dynamicIds) {
          const widget = dyn(id)
          const cell = cellOf(widget)
          if (id === watch) seen.push({ width: cell.width, scale: cell.contentScale })
          verify(cell.width + 0.01 >= cell.gap + cell.drawnContent + cell.trailingGap, label + ": " + id + " slot narrower than its content")
          const slot = sceneRect(cell)
          for (const glyph of visibleGlyphs(widget)) {
            compare(glyph.indicatorBlock, "active", label + ": " + id + " shows an inactive glyph")
            const g = glyphRect(glyph)
            verify(g.x >= slot.x - 0.5 && g.x + g.width <= slot.x + slot.width + 0.5, label + ": " + id + " outside its slot")
            verify(g.x >= islandRect.x && g.x + g.width <= islandRect.x + islandRect.width, label + ": " + id + " outside the island")
            for (const other of neighbours) {
              const o = sceneRect(other)
              verify(g.x + g.width <= o.x + 0.5 || o.x + o.width <= g.x + 0.5, label + ": " + id + " overlaps a neighbour")
            }
            for (const prev of drawn) verify(g.x + g.width <= prev.x + 0.5 || prev.x + prev.width <= g.x + 0.5, label + ": indicators overlap")
            drawn.push(g)
          }
        }
        frame(label, n)
      }
      return seen
    }

    function test_dynamicIdleTakesNoRoomAndNoHover() {
      const idle = enterDynamic()
      for (const id of dynamicIds) {
        const slot = slotOf("omarchy.indicators#" + id)
        compare(slot.idleReveal, false, id)
        compare(slot.width, 0, id)
        compare(slot.drawnWidth, 0, id)
      }
      compare(slotOf("omarchy.monitor").width, 0, "Displays is hidden by default")
      // The indicators lead the island: the first widget drawn is the sibling.
      const islandLeft = island.mapToItem(barPreview, 0, 0).x
      fuzzyCompare(siblingX() - islandLeft, island.borderWidth + testTheme.m.buttonInset, 0.5)
      save(barPreview, "cc85-01-idle-synthetic")

      // Over the island's leading edge and the zone the native widgets would
      // reach for hidden glyphs, nothing is revealed and nothing moves.
      const edge = island.mapToItem(barPreview, 0, island.height / 2)
      for (const dx of [-12, -2, 0, 2, 6, 12, 30]) {
        mouseMove(barPreview, edge.x + dx, edge.y)
        wait(20)
        verify(!anyRevealed(), "no hover reveal at " + dx)
        compare(island.implicitWidth, idle)
      }
    }

    function test_dynamicRecordingButton() {
      const idle = enterDynamic()
      Commons.Style.reduceMotion = false
      const recordingWidget = dyn("ScreenRecording")
      const anchor = controlX()
      const islandRight = island.mapToItem(barPreview, island.width, 0).x

      activate(true, false, false)
      tryCompare(recordingWidget, "activeIndicatorIds", ["ScreenRecording"])
      const recording = activeButton(recordingWidget, "ScreenRecording")
      verify(recording !== null)
      // Opening: from the first frame the button is drawn (scaled to the room
      // already open) and nothing else moves; it ends at full size.
      const opening = watchFrames("open", 260, "ScreenRecording")
      verify(opening.some(function(f) { return f.width > 0 && f.scale > 0 && f.scale < 1 }), "intermediate opening frames: " + JSON.stringify(opening))
      tryVerify(function() { return cellOf(recordingWidget).contentScale === 1 }, 1000)
      tryCompare(island, "implicitWidth", idle + activeWidth(1))
      compare(slotOf("omarchy.indicators#ScreenRecording").width, testTheme.m.statusSlot, "a standard status-button footprint")
      for (const id of ["PasswordlessSudo", "RemoteSession", "Reminder"]) compare(slotOf("omarchy.indicators#" + id).drawnWidth, 0, id)
      compare(controlX(), anchor)
      compare(island.mapToItem(barPreview, island.width, 0).x, islandRight, "the island grew to the left")
      tryCompare(recording, "opacity", 1)
      save(barPreview, "cc85-02-recording-synthetic")

      // Hover: only this button's own fill and its native tooltip; nothing
      // revealed, no width change.
      const cell = cellOf(recordingWidget)
      const centre = recording.mapToItem(barPreview, recording.width / 2, recording.height / 2)
      mouseMove(barPreview, centre.x, centre.y)
      wait(60)
      verify(!recordingWidget.indicatorAreaHovered && !recordingWidget.indicatorItemHovered,
        "the native widget sees no hover, so it has nothing to reveal")
      tryCompare(bar, "tooltip", "bar.stopRecording")
      tryCompare(cell.fill, "color", testTheme.hover)
      wait(200)
      verify(!anyRevealed(), "hover reveals no inactive indicator")
      compare(recordingWidget.implicitWidth, recording.width, "hover adds nothing to the button")
      compare(island.implicitWidth, idle + activeWidth(1))
      compare(hosting.itemsFor("fixture.sibling")[0].parent.parent.children.length > 0, true)
      save(barPreview, "cc85-03-recording-hover-synthetic")

      // Pressed feedback, then the native stop action.
      mousePress(barPreview, centre.x, centre.y)
      tryCompare(cell.fill, "color", testTheme.pressed)
      mouseRelease(barPreview, centre.x, centre.y)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])

      // The recorder stops with the pointer still there: the button closes
      // and nothing takes its place under the pointer.
      recordingWidget.refresh()
      settle(false, false)
      tryCompare(recordingWidget, "implicitWidth", 0)
      const closing = watchFrames("close", 260, "ScreenRecording")
      verify(closing.some(function(f) { return f.width > 0 && f.width < activeWidth(1) }), "intermediate closing frames: " + JSON.stringify(closing))
      tryCompare(island, "implicitWidth", idle)
      verify(!anyRevealed(), "no inactive glyph under the pointer after the stop")
      tryCompare(bar, "tooltip", "")
      compare(controlX(), anchor)
      tryVerify(function() { return pendingFrames === 0 }, 5000)
    }

    // Live, the Control Center setting arrives after the hosted slots exist,
    // so each per-indicator slot first mounts in the native presentation and
    // then turns dynamic. That switch must leave the slot's width following
    // the native widget: the Recording button is drawn whole, centred in its
    // slot, with its hit box the whole native button (CC8.7.6).
    function test_dynamicEnabledAfterMount() {
      island.replacedIds = ["omarchy.monitor"]
      island.control = controlCenterEntry
      island.entries = dynamicEntries
      tryVerify(function() { return dynamicIds.every(function(id) { return dyn(id) && dyn(id).bar !== null }) })
      settle(false, false)
      wait(20)
      island.dynamicIndicators = true
      for (const id of dynamicIds) tryCompare(dyn(id), "implicitWidth", 0)

      const recordingWidget = dyn("ScreenRecording")
      activate(true, false, false)
      tryCompare(recordingWidget, "activeIndicatorIds", ["ScreenRecording"])
      const recording = activeButton(recordingWidget, "ScreenRecording")
      verify(recording !== null)
      tryVerify(function() { return cellOf(recordingWidget).contentScale === 1 }, 1000)
      tryCompare(recordingWidget, "width", recording.width, 1000, "the native widget is as wide as its button")

      const box = cellOf(recordingWidget).drawnBox()
      const button = recording.mapToItem(null, 0, 0)
      fuzzyCompare(button.x + recording.width / 2, box.x + box.width / 2, 0.5, "the button is centred in the drawn box")
      const described = island.describeIndicators().buttons.filter(function(b) { return b.id === "ScreenRecording" })[0]
      compare(described.natural, recording.width, "natural width is the native button's")
      fuzzyCompare(described.hit.width, recording.width, 0.5, "the hit box is the whole native button")
      const slotBox = cellOf(recordingWidget).sceneBox(recordingWidget.parent.parent)
      fuzzyCompare(button.x + recording.width / 2, slotBox.x + slotBox.width / 2, 1, "the button is centred in its slot")

      // Retirement still closes the slot completely.
      recordingWidget.refresh()
      settle(false, false)
      tryCompare(recordingWidget, "implicitWidth", 0)
      tryVerify(function() { return island.describeIndicators().shown === 0 })
    }

    function test_dynamicIndependentButtons() {
      const idle = enterDynamic()
      activate(true, true, true)
      for (const id of ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      tryCompare(island, "implicitWidth", idle + activeWidth(3))
      compare(slotOf("omarchy.indicators#Reminder").drawnWidth, 0)
      // One standard slot per active indicator, item gaps between them, in
      // the native order, inside the island and clear of each other.
      const cells = ["PasswordlessSudo", "ScreenRecording", "RemoteSession"].map(function(id) { return cellOf(dyn(id)) })
      for (const c of cells) compare(c.contentWidth, testTheme.m.statusSlot)
      for (let i = 1; i < cells.length; i++) {
        const left = sceneRect(cells[i - 1])
        fuzzyCompare(sceneRect(cells[i]).x, left.x + left.width, 0.5)
        compare(cells[i].gap, testTheme.m.itemGap)
      }
      compare(cells[2].trailingGap, testTheme.m.buttonInset, "space after the group, before the other widgets")
      compare(cells[0].trailingGap, 0)
      watchFrames("multiple", 120, "")
      save(barPreview, "cc85-04-multiple-synthetic")

      // Each button: its own hover, tooltip, and native action.
      const expectations = [
        ["PasswordlessSudo", "bar.disablePasswordlessSudo"],
        ["ScreenRecording", "bar.stopRecording"],
        ["RemoteSession", "bar.remoteSession"]
      ]
      for (let i = 0; i < expectations.length; i++) {
        const button = activeButton(dyn(expectations[i][0]), expectations[i][0])
        const at = button.mapToItem(barPreview, button.width / 2, button.height / 2)
        mouseMove(barPreview, at.x, at.y)
        wait(60)
        verify(!dyn(expectations[i][0]).indicatorAreaHovered && !dyn(expectations[i][0]).indicatorItemHovered, expectations[i][0] + " native hover")
        tryCompare(bar, "tooltip", expectations[i][1])
        tryCompare(cells[i].fill, "color", testTheme.hover)
        for (let j = 0; j < cells.length; j++) if (j !== i) tryVerify(function() { return cells[j].fill.color.a === 0 }, 1000, "only the hovered button")
        verify(!anyRevealed())
        compare(island.implicitWidth, idle + activeWidth(3))
        save(barPreview, "cc85-05-hover-" + expectations[i][0] + "-synthetic")
      }
      // Actions route to the button clicked.
      const sudo = activeButton(dyn("PasswordlessSudo"), "PasswordlessSudo")
      mouseClick(sudo, sudo.width / 2, sudo.height / 2)
      tryVerify(function() {
        return ProcessTrap.log.some(function(p) { return p && p.running && p.command.join(" ") === "omarchy-sudo-passwordless --disable" })
      }, 1000, "sudo revoke went to the sudo button")
      compare(Commons.Util.ran, [], "and nothing to the recording button")
      const remoteButton = activeButton(dyn("RemoteSession"), "RemoteSession")
      mouseClick(remoteButton, remoteButton.width / 2, remoteButton.height / 2)
      compare(Commons.Util.ran, [], "the remote session glyph is informational")

      // Sudo ends with the pointer over it: its button closes at the leading
      // edge; the buttons to its right do not move under the pointer.
      const recordingButton = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const recordingX = glyphRect(recordingButton).x
      const at = sudo.mapToItem(barPreview, sudo.width / 2, sudo.height / 2)
      mouseMove(barPreview, at.x, at.y)
      // The native revoke handler refreshes on exit; answer its probe.
      respond("omarchy-sudo-passwordless", "--disable", 0)
      settle(true, false)
      tryCompare(dyn("PasswordlessSudo"), "implicitWidth", 0)
      tryCompare(island, "implicitWidth", idle + activeWidth(2))
      fuzzyCompare(glyphRect(recordingButton).x, recordingX, 0.5)
      verify(!anyRevealed())
      const under = cellOf(dyn("ScreenRecording"))
      const local = under.mapFromItem(barPreview, at.x, at.y)
      verify(local.x < 0, "no other button moved under the pointer")
    }

    function test_dynamicRapidChangesSettle() {
      const idle = enterDynamic()
      Commons.Style.reduceMotion = false
      for (let i = 0; i < 6; i++) {
        dyn("ScreenRecording").refresh()
        settle(i % 2 === 0, false)
        wait(30)
      }
      // Ends inactive, at the idle width with no stray animation.
      tryVerify(function() { return slotOf("omarchy.indicators#ScreenRecording").drawnWidth === 0 }, 1000)
      tryCompare(island, "implicitWidth", idle)
      wait(250)
      compare(island.implicitWidth, idle)
      // Ends active, at full size.
      for (const state of [true, false, true]) {
        dyn("ScreenRecording").refresh()
        settle(state, false)
        wait(40)
      }
      settle(true, false)
      tryCompare(island, "implicitWidth", idle + activeWidth(1), 1000)
      tryVerify(function() { return cellOf(dyn("ScreenRecording")).contentScale === 1 }, 1000)
      wait(250)
      compare(island.implicitWidth, idle + activeWidth(1))
    }

    function test_dynamicReducedMotionIsImmediate() {
      const idle = enterDynamic()
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      tryVerify(function() { return slotOf("omarchy.indicators#ScreenRecording").width === testTheme.m.statusSlot })
      const cell = cellOf(dyn("ScreenRecording"))
      compare(cell.width, cell.targetWidth, "no animation with animations off")
      compare(cell.contentScale, 1)
      tryCompare(island, "implicitWidth", idle + activeWidth(1))
    }

    function test_dynamicOptionalDisplaysAndNativeRestore() {
      const idle = enterDynamic()
      island.replacedIds = []
      tryCompare(island, "implicitWidth", idle + testTheme.m.itemGap + testTheme.m.statusSlot)
      save(barPreview, "cc85-06-optional-displays-synthetic")
      island.replacedIds = ["omarchy.monitor"]
      tryCompare(island, "implicitWidth", idle)

      // Control Center off: one native instance with its inventory and the
      // idle hover strip, as the native presentation.
      island.control = null
      island.replacedIds = []
      island.dynamicIndicators = false
      island.entries = [dynamicEntries[4], { id: "omarchy.indicators", extra: true, settings: {} }]
      tryVerify(function() { return hosting.itemsFor("omarchy.indicators").length === 1 })
      const widget = nativeWidget(0)
      tryCompare(widget.indicatorEntries, "length", 7)
      tryVerify(function() { return slotOf("omarchy.indicators").idleReveal === true })
      tryCompare(island, "implicitWidth", 44 + 4 * testTheme.m.buttonInset + testTheme.m.itemGap + 2 * island.borderWidth)
      const at = widget.mapToItem(barPreview, widget.width - 4, widget.height / 2)
      mouseMove(barPreview, at.x, at.y)
      tryCompare(widget, "revealInactiveIndicators", true)
      tryVerify(function() { return widget.implicitWidth > 0 })
      save(barPreview, "cc85-07-native-restored-hover-synthetic")
      mouseMove(scene, 4, 4)
      tryCompare(widget, "revealInactiveIndicators", false)
    }

    // ------------------------------- CC8.6 finding A: output boundaries

    // Active indicator glyphs drawn by one island, in its preview's (the
    // output's) coordinates.
    function activeGlyphs(owner) {
      const out = []
      for (const id of dynamicIds) {
        const widget = dyn(id, owner)
        if (!widget) continue
        for (const glyph of visibleGlyphs(widget)) if (glyph.indicatorBlock === "active") out.push(glyph)
      }
      return out
    }

    function assertOnOutput(owner, output, label) {
      const glyphs = activeGlyphs(owner)
      for (const glyph of glyphs) {
        const a = glyph.mapToItem(output, 0, 0)
        const b = glyph.mapToItem(output, glyph.width, glyph.height)
        verify(Math.min(a.x, b.x) >= 0 && Math.max(a.x, b.x) <= output.width,
          label + ": " + glyph.moduleName + " at " + Math.round(Math.min(a.x, b.x)) + "…" + Math.round(Math.max(a.x, b.x)) + " outside the " + output.width + " px output")
      }
      return glyphs.length
    }

    function setAvailable(owner, output) {
      if ("availableWidth" in owner) owner.availableWidth = output.width - 2 * 14
    }

    // Codex's case: a 650 px output and a 625 px hosted sibling.
    function test_crowdedOutputKeepsCriticalOnScreen() {
      enterDynamic()
      setAvailable(island, barPreview)
      scene.siblingWidth = 625
      activate(true, true, true)
      for (const id of ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      wait(200)
      compare(assertOnOutput(island, barPreview, "crowded"), 3)
      compare(island.indicatorPlacement, "trailing", "the indicators moved next to the anchored edge")
      const reach = island.describeIndicators()
      compare([reach.placement, reach.shown, reach.complete, reach.transitioning, reach.offscreen], ["trailing", 3, 3, 0, 0], "reachability diagnostics")
      for (const button of reach.buttons) {
        verify(button.hit.x >= 0 && button.hit.x + button.hit.width <= barPreview.width, button.id + " hit target on the output")
        verify(button.natural > 0, button.id + " has a native button")
        fuzzyCompare(button.hit.width, button.natural, 0.5, button.id + " hit target is the whole native button")
      }
      // The order: the other widgets, then the three buttons right before
      // the Control Center, next to the anchored edge.
      const keys = island.describeSlots().filter(function(d) { return d.width > 0 }).map(function(d) { return d.key })
      compare(keys, ["fixture.sibling", "omarchy.bluetooth", "omarchy.network", "fixture.audio",
        "omarchy.indicators#PasswordlessSudo", "omarchy.indicators#ScreenRecording", "omarchy.indicators#RemoteSession"])
      save(barPreview, "cc861-01-crowded-trailing-synthetic")

      // Native hit targets and actions in the constrained layout.
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = recording.mapToItem(barPreview, recording.width / 2, recording.height / 2)
      verify(at.x > 0 && at.x < barPreview.width)
      mouseMove(barPreview, at.x, at.y)
      tryCompare(bar, "tooltip", "bar.stopRecording")
      save(barPreview, "cc861-02-crowded-hover-synthetic")
      mouseClick(barPreview, at.x, at.y)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])
      mouseMove(scene, 4, 4)

      // Back to a normal width: the leading placement returns, same instances.
      const instance = dyn("ScreenRecording")
      scene.siblingWidth = 44
      tryVerify(function() { return island.indicatorPlacement === "leading" }, 1000)
      compare(dyn("ScreenRecording"), instance, "moved, not recreated")
      tryCompare(island.describeSlots()[0], "key", "omarchy.indicators#PasswordlessSudo")
      compare(assertOnOutput(island, barPreview, "normal"), 3)
      save(barPreview, "cc861-03-normal-leading-synthetic")
    }

    // The sibling's width sweeps across the limit and back with three
    // indicators active: every rendered frame keeps them on the output, the
    // placement settles without flipping back and forth, and the leading
    // placement returns.
    function test_crowdedSweepAndThreshold() {
      enterDynamic()
      setAvailable(island, barPreview)
      activate(true, true, true)
      for (const id of ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      const row = cellOf(dyn("ScreenRecording")).parent
      let n = 0
      for (const w of [44, 200, 300, 340, 360, 380, 400, 440, 520, 625, 520, 440, 400, 380, 360, 340, 300, 44]) {
        scene.siblingWidth = w
        const flips = []
        let last = island.indicatorPlacement
        const until = Date.now() + 120
        while (Date.now() < until) {
          waitForRendering(barPreview, 50)
          waitForItemPolished(row)
          if (island.indicatorPlacement !== last) { flips.push(island.indicatorPlacement); last = island.indicatorPlacement }
          assertOnOutput(island, barPreview, "sibling " + w)
          if (++n % 3 === 0) frame("sweep", n)
        }
        verify(flips.length <= 1, "sibling " + w + ": placement flipped " + JSON.stringify(flips))
      }
      tryCompare(island, "indicatorPlacement", "leading")
      tryVerify(function() { return pendingFrames === 0 }, 5000)

      // Near the limit: idle fits leading; activation needs the trailing
      // placement; the leading placement returns once the indicators stop.
      remote.active = false
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, false)
      for (const id of dynamicIds) tryCompare(dyn(id), "implicitWidth", 0)
      scene.siblingWidth = 44
      tryCompare(island, "indicatorPlacement", "leading")
      tryCompare(island, "implicitWidth", idleWidth())
      const idle = island.implicitWidth
      scene.siblingWidth = 44 + (island.availableWidth - idle) - testTheme.m.statusSlot / 2
      tryVerify(function() { return island.implicitWidth <= island.availableWidth }, 1000,
        "idle " + idle + " now " + island.implicitWidth + " of " + island.availableWidth)
      wait(50)
      compare(island.indicatorPlacement, "leading")
      Commons.Style.reduceMotion = false
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      tryVerify(function() { return island.indicatorPlacement === "trailing" }, 1000)
      const settle_until = Date.now() + 400
      while (Date.now() < settle_until) {
        waitForRendering(barPreview, 50)
        assertOnOutput(island, barPreview, "opening near the limit")
      }
      save(barPreview, "cc861-04-threshold-trailing-synthetic")
      // Active with less than a status slot to spare: the placement holds
      // (hysteresis), so a width at the limit does not flip it back and forth.
      const limitWidth = scene.siblingWidth
      scene.siblingWidth = limitWidth - testTheme.m.statusSlot / 2
      wait(400)
      compare(island.indicatorPlacement, "trailing", "holds within the hysteresis")
      // With a status slot to spare, the configured placement returns.
      scene.siblingWidth = limitWidth - 2 * testTheme.m.statusSlot
      tryCompare(island, "indicatorPlacement", "leading")
      wait(300)
      compare(island.indicatorPlacement, "leading", "no flip back")
      // With no warning active there is nothing to relocate: the configured
      // order stays.
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, false)
      tryCompare(dyn("ScreenRecording"), "implicitWidth", 0)
      scene.siblingWidth = limitWidth
      wait(300)
      compare(island.indicatorPlacement, "leading", "idle keeps the configured order")
    }

    // Two outputs share the hosting; each island decides for its own width.
    function test_crowdedSecondOutput() {
      enterDynamic()
      setAvailable(island, barPreview)
      narrow.dynamicIndicators = true
      setAvailable(narrow, narrowPreview)
      narrow.entries = dynamicEntries
      tryVerify(function() { return dynamicIds.every(function(id) { return dyn(id, narrow) && dyn(id, narrow).bar !== null }) })
      scene.siblingWidth = 300
      activate(true, true, true)
      settle(true, true)
      for (const id of ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]) {
        tryCompare(dyn(id), "activeIndicatorIds", [id])
        tryCompare(dyn(id, narrow), "activeIndicatorIds", [id])
      }
      tryVerify(function() { return narrow.indicatorPlacement === "trailing" }, 1000)
      compare(island.indicatorPlacement, "leading", "the wide output keeps the leading placement")
      wait(50)
      compare(assertOnOutput(island, barPreview, "wide output"), 3)
      compare(assertOnOutput(narrow, narrowPreview, "narrow output"), 3)
      save(narrowPreview, "cc861-05-narrow-output-synthetic")
      save(barPreview, "cc861-06-wide-output-synthetic")
    }

    // ------------------------- CC8.6 finding B: native startup probes

    function probeCounts() {
      const out = {}
      for (const c of ProcessTrap.commands) {
        const key = c.slice(0, 2).join(" ")
        out[key] = (out[key] || 0) + 1
      }
      return out
    }

    function mountCount(entries) {
      second.entries = []
      wait(30)
      ProcessTrap.clear()
      second.entries = entries
      tryVerify(function() { return hosting.itemsFor("omarchy.indicators").filter(function(w) {
        let p = w; while (p && p !== second) p = p.parent; return !!p && w.bar !== null }).length === entries.length })
      wait(80)
      return probeCounts()
    }

    // Measured native subprocess starts when mounting the default Control
    // Center inventory: grouped (one instance, four items) and split (one
    // instance per item). Each probing indicator (Sudo, Screen recording,
    // Reminder) probes once; each native instance also probes Reminder once
    // while it builds its default inventory, before any host can set its
    // settings.
    function test_startupProbeCounts() {
      island.entries = []
      wait(30)
      const grouped = mountCount([{ id: "omarchy.indicators", settings: { items: dynamicIds } }])
      const split = mountCount(dynamicIds.map(function(id) {
        return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, settings: { items: [id] } }
      }))
      console.info("probes grouped " + JSON.stringify(grouped) + " split " + JSON.stringify(split))
      compare(grouped["omarchy-sudo-passwordless --active"], 1)
      compare(grouped["omarchy-capture-screenrecording --status"], 1)
      compare(split["omarchy-sudo-passwordless --active"], 1, "no default-inventory sudo probe per instance")
      compare(split["omarchy-capture-screenrecording --status"], 1, "no default-inventory recording probe per instance")
      // Reminder: its own probe, plus one per instance while it is built.
      compare(grouped["omarchy-reminder show"], 2)
      compare(split["omarchy-reminder show"], 1 + dynamicIds.length)
      // A second output mounts the same again.
      ProcessTrap.clear()
      narrow.entries = dynamicIds.map(function(id) {
        return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, settings: { items: [id] } }
      })
      tryVerify(function() { return dynamicIds.every(function(id) { return dyn(id, narrow) && dyn(id, narrow).bar !== null }) })
      wait(80)
      const again = probeCounts()
      console.info("probes second output " + JSON.stringify(again))
      compare(again["omarchy-sudo-passwordless --active"], 1)
      compare(again["omarchy-capture-screenrecording --status"], 1)
      compare(again["omarchy-reminder show"], 1 + dynamicIds.length)
      // The Control Center toggled on one output: grouped and split slots
      // have different keys, so the instances are mounted anew. The removed
      // instances must not reconfigure (and probe) on their way out.
      narrow.entries = []
      wait(30)
      const split4 = function() { return dynamicIds.map(function(id) {
        return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, settings: { items: [id] } } }) }
      second.entries = split4()
      wait(150)
      ProcessTrap.clear()
      second.entries = [{ id: "omarchy.indicators", settings: {} }]
      wait(150)
      const toGrouped = probeCounts()
      ProcessTrap.clear()
      second.entries = split4()
      wait(150)
      const toSplit = probeCounts()
      console.info("probes toggle split->grouped " + JSON.stringify(toGrouped) + " grouped->split " + JSON.stringify(toSplit))
      compare(toGrouped, { "omarchy-sudo-passwordless --active": 1, "omarchy-capture-screenrecording --status": 1, "omarchy-reminder show": 1 })
      compare(toSplit["omarchy-sudo-passwordless --active"], 1)
      compare(toSplit["omarchy-capture-screenrecording --status"], 1)
      compare(toSplit["omarchy-reminder show"], 1 + dynamicIds.length)
    }
  }
}
