import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons as Commons
import NativeIndicators as Native
import "../../../plugin/adapters"
import "../../../plugin/core"
import "../../../plugin/logic/ControlCenter.js" as ControlCenter
import "../../../plugin/theme"
import "../../../plugin/widgets"

// The production bar layout (core/BarLayout.qml, what BarSurface hosts on
// each output) on a synthetic 650 logical px output, with the installed
// native indicator widgets in the hosted island and Qt's own pointer
// dispatch. Every native command is trapped: Commons.Util records what would
// run, Hyprland records dispatches, ProcessTrap answers status probes. All
// states are synthetic.
Item {
  id: scene
  width: 1700
  height: 300

  // The output's logical width.
  property real outputWidth: 650
  readonly property var fixtureBar: bar
  // The width of a hosted utility next to the indicators (CC8.6.2 findings).
  property real utilityWidth: 44
  property int utilityClicks: 0

  Theme { id: testTheme }

  QtObject {
    id: remote
    property bool active: false
    property var peers: []
    function refresh() {}
  }

  QtObject {
    id: testShell
    property QtObject entry: QtObject {
      function firstPartyServiceFor() { return null }
      function updateEntryInline() { return true }
    }
    function pluginShellForBarEntry() { return entry }
    function firstPartyServiceFor(id) { return id === "omarchy.remote-session" ? remote : null }
  }

  // The English catalog, as the bar reads it.
  QtObject {
    id: strings
    readonly property var catalog: {
      const xhr = new XMLHttpRequest()
      xhr.open("GET", Qt.resolvedUrl("../../../plugin/i18n/en.json"), false)
      xhr.send()
      return JSON.parse(xhr.responseText)
    }
    function t(key) { return catalog[key] !== undefined ? catalog[key] : key }
  }

  QtObject {
    id: power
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
    function refresh() {}
  }

  QtObject {
    id: media
    property var activePlayer: null
    function runAction() {}
    function playerKey() { return "" }
  }

  Component {
    id: playerComponent
    QtObject {
      property string trackTitle: "Synthetic track"
      property string trackArtist: "Synthetic artist"
      property bool isPlaying: true
      property bool canControl: true
      property bool canGoNext: true
      property bool canGoPrevious: true
      property bool canTogglePlaying: true
      property real position: 0
      property real length: 0
    }
  }

  // Bar.qml's members that BarLayout and the hosting read.
  QtObject {
    id: bar
    property var theme: testTheme
    property string position: "top"
    property var settings: ({
      controlCenter: true, showTitle: true, showMedia: true, tier: "auto", hosted: null,
      showDisplays: false, launcherIcon: "omarchy", titleIcon: "symbol", mediaEqualizer: "static",
      batteryPercentage: false
    })
    property var strings: strings
    property string clockFormat: "HH:mm"
    property var clockWeekStartDay: null
    property string localeTag: "en"
    property var nativeBar: null
    property var mediaService: media
    property var hostedPresentation: []
    property var hosting: hosting
    property var barWidgetRegistry: registry
    property var replacedHostedIds: ["omarchy.monitor"]
    property var controlCenterServices: ({})
    property var controlCenterLinks: []
    property var audioOutput: ({ sink: null })
    property var audioManager: null
    property string controlCenterAudioPanelId: ""
    property string controlCenterWifiPanelId: ""
    property string controlCenterBluetoothPanelId: ""
    property string controlCenterPowerPanelId: ""
    property string controlCenterDisplaysPanelId: ""
    property var connectivity: ({ wifi: null, bluetooth: null })
    property var displaysAdapter: null
    property var powerProfile: power
    property bool barHidden: false
    property int launcherClicks: 0
    property int formatCycles: 0
    function summonPanel() {}
    function launcherClicked() { launcherClicks++ }
    function cycleClockFormat() { formatCycles++ }
    function openTimezoneSelector() {}

    // WidgetHosting's bar.
    property var publicLayout: ({})
    property var shell: testShell
    property string fontFamily: "JetBrainsMono Nerd Font"
    property string pluginId: "floating-islands"
    property string tooltip: ""
    property var tooltipTarget: null
    function barSizeFor() { return 50 }
    function showTooltip(target, text) {
      if (!text) { hideTooltip(tooltipTarget); return }
      tooltipTarget = target
      tooltip = text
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

  // A hosted utility of a given width that counts its own clicks.
  Component {
    id: utilityComponent
    Item {
      implicitWidth: scene.utilityWidth
      implicitHeight: 32
      Text { anchors.centerIn: parent; text: "•••"; color: testTheme.foreground }
      MouseArea { anchors.fill: parent; onClicked: scene.utilityClicks++ }
    }
  }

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
      "fixture.utility": { component: utilityComponent },
      "omarchy.bluetooth": { component: bluetoothComponent },
      "omarchy.network": { component: networkComponent },
      "omarchy.audio": { component: audioComponent, metadata: { category: "Audio" } },
      "omarchy.monitor": { component: monitorComponent }
    })
  }

  readonly property var defaultSettings: ({
    controlCenter: true, showTitle: true, showMedia: true, tier: "auto", hosted: null,
    showDisplays: false, launcherIcon: "omarchy", titleIcon: "symbol", mediaEqualizer: "static",
    batteryPercentage: false
  })
  readonly property var indicatorIds: ["PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder"]
  // Bar.qml's hosted presentation with the Control Center enabled: one
  // native instance per indicator leading the island, the other hosted
  // widgets, then Bluetooth, Wi-Fi, audio and Displays.
  readonly property var presentation: indicatorIds.map(function(id) {
    return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, extra: true, instance: 0, settings: { items: [id] } }
  }).concat([
    { id: "fixture.utility" },
    { id: "omarchy.bluetooth" },
    { id: "omarchy.network" },
    { id: "omarchy.audio" },
    { id: "omarchy.monitor" }
  ])

  Rectangle {
    id: output
    width: scene.outputWidth
    height: 70
    color: testTheme.background

    BarLayout {
      id: layout
      anchors.fill: parent
      bar: bar
      screen: ({ name: "fixture-650", width: scene.outputWidth, height: 400 })
    }
  }

  // A second output for the multi-output test, created on demand.
  Component {
    id: secondOutput
    Rectangle {
      property alias layout: second
      y: 180
      width: 1400
      height: 70
      color: testTheme.background
      BarLayout {
        id: second
        anchors.fill: parent
        bar: scene.fixtureBar
        screen: ({ name: "fixture-1400", width: 1400, height: 400 })
      }
    }
  }

  // The Control Center's Quick Settings state, fed as Bar.qml feeds it: the
  // hosted native instances' own state, no probe of its own between reads.
  QuickSettingsAdapter {
    id: quick
    active: true
    nativeIndicators: ControlCenter.nativeIndicatorState(hosting.itemsFor("omarchy.indicators"))
  }

  QtObject {
    id: remoteProxy
    readonly property bool available: true
    readonly property bool enabled: remote.active
    // Peers for the tile only: the stub I18n has no peer string for the
    // native tooltip.
    property var peers: []
  }

  Rectangle {
    id: ccPreview
    y: 76
    width: 650
    height: 92
    color: testTheme.background

    Text {
      x: 14
      y: 6
      text: "Control Center tiles · synthetic states"
      color: testTheme.muted
      font.pixelSize: 11
    }

    Row {
      x: 14
      y: 26
      spacing: 18

      ControlCenterTile { id: recordingTile; theme: testTheme; strings: strings; key: "screenRecording"; kind: "statusAction"; proxy: quick.screenRecording }
      ControlCenterTile { id: remoteTile; theme: testTheme; strings: strings; key: "remoteSession"; kind: "status"; proxy: remoteProxy }
      ControlCenterTile { id: sudoTile; theme: testTheme; strings: strings; key: "passwordlessSudo"; kind: "status"; proxy: quick.passwordlessSudo }
    }
  }

  Item {
    id: consistencyShot
    width: 650
    height: 168
  }

  TestCase {
    id: test
    name: "ProductionBarLayout"
    when: windowShown

    function respond(program, args, status) {
      const log = ProcessTrap.log
      for (let i = log.length - 1; i >= 0; i--) {
        const process = log[i]
        if (!process || !process.running || process.command[0] !== program || process.command[1] !== args) continue
        if (program === "omarchy-reminder") {
          process.stdout.text = status === 0 ? '{"count":0,"tooltip":""}' : ""
          process.stdout.streamFinished()
        }
        process.running = false
        process.exited(status, 0)
      }
    }

    function settle(recording, privilege) {
      respond("omarchy-capture-screenrecording", "--status", recording ? 0 : 1)
      respond("omarchy-sudo-passwordless", "--active", privilege ? 0 : 1)
      respond("omarchy-reminder", "show", 0)
    }

    // Native commands that would have run, other than the status probes the
    // indicators make: bar.run and execDetached, and every Process start.
    function actions() {
      const probes = ["omarchy-capture-screenrecording --status", "omarchy-sudo-passwordless --active", "omarchy-reminder show"]
      return Commons.Util.ran.concat(Quickshell.detached.map(function(argv) { return argv.join(" ") }))
        .concat(ProcessTrap.commands.map(function(argv) { return argv.join(" ") })
          .filter(function(command) { return !probes.some(function(probe) { return command.indexOf(probe) === 0 }) }))
    }

    function widgets() { return hosting.itemsFor("omarchy.indicators") }
    function dyn(name) {
      for (const widget of widgets()) {
        const entries = widget.indicatorEntries
        if (entries.length === 1 && widget.entryId(entries[0]) === name) return widget
      }
      return null
    }
    function activeButton(item, moduleName) {
      if (item.indicatorBlock === "active" && item.moduleName === moduleName && item.visible && item.tooltipText) return item
      for (const child of item.children) {
        const found = activeButton(child, moduleName)
        if (found) return found
      }
      return null
    }
    // The clock's button: the IslandButton around its time.
    function findClockButton(item) {
      function find(node, name) {
        if (node.objectName === name) return node
        for (const child of node.children) { const hit = find(child, name); if (hit) return hit }
        return null
      }
      for (let p = find(item, "clockTime"); p; p = p.parent) if ("reachTop" in p && "accessibleName" in p) return p
      return null
    }

    function activate(recording, privilege, remoteActive) {
      remote.active = remoteActive
      dyn("ScreenRecording").broadcast("refresh")
      settle(recording, privilege)
      wait(20)
      settle(recording, privilege)
    }

    // Drawn, scaled scene rectangle of an item.
    function rectOf(item) {
      const a = item.mapToItem(output, 0, 0)
      const b = item.mapToItem(output, item.width, item.height)
      return { x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), width: Math.abs(b.x - a.x), height: Math.abs(b.y - a.y) }
    }
    function overlaps(a, b) {
      return a.width > 0 && b.width > 0 && a.x < b.x + b.width - 0.5 && b.x < a.x + a.width - 0.5
    }

    function init() {
      Commons.Style.reduceMotion = true
      ProcessTrap.clear()
      Commons.Util.ran = []
      Quickshell.detached = []
      Hyprland.reset()
      const window = { title: "Synthetic window · a long document title that truncates", wayland: { appId: "org.example.Editor" } }
      const workspace = { id: 1, toplevels: { values: [window] } }
      Hyprland.monitorMap = ({
        "fixture-650": { name: "fixture-650", focused: true, activeWorkspace: workspace },
        "fixture-1400": { name: "fixture-1400", focused: false, activeWorkspace: workspace }
      })
      Hyprland.workspaces = ({ values: [1, 2, 3].map(function(id) {
        return { id: id, monitor: { name: "fixture-650" }, toplevels: { values: [1] } }
      }) })
      remote.active = false
      media.activePlayer = null
      scene.outputWidth = 650
      Commons.Style.spacing.scale = 1
      bar.settings = scene.defaultSettings
      scene.utilityWidth = 44
      scene.utilityClicks = 0
      bar.launcherClicks = 0
      bar.tooltipTarget = null
      bar.tooltip = ""
      bar.hostedPresentation = scene.presentation
      tryVerify(function() { return scene.indicatorIds.every(function(id) { return dyn(id) && dyn(id).bar !== null }) })
      settle(false, false)
    }

    function cleanup() {
      mouseMove(scene, 4, 200)
      bar.hostedPresentation = []
      wait(25)
    }

    function islands() {
      const d = layout.describe()
      const out = []
      for (const name of ["launcher", "title", "clock", "media", "hosted"]) {
        const box = d.islands[name]
        if (box) out.push({ name: name, x: box.x, width: box.width })
      }
      return out
    }

    // No two drawn islands overlap and no two hit areas overlap; every
    // island lies on the output.
    function assertSeparated(label) {
      const boxes = islands()
      for (let i = 0; i < boxes.length; i++) {
        for (let j = i + 1; j < boxes.length; j++)
          verify(!overlaps(boxes[i], boxes[j]), label + ": " + boxes[i].name + " " + JSON.stringify(boxes[i]) + " overlaps " + boxes[j].name + " " + JSON.stringify(boxes[j]))
      }
      const hits = layout.describe().hitAreas.filter(function(r) { return r.width > 0 })
      for (let i = 0; i < hits.length; i++)
        for (let j = i + 1; j < hits.length; j++)
          verify(!overlaps(hits[i], hits[j]), label + ": hit areas " + JSON.stringify(hits[i]) + " and " + JSON.stringify(hits[j]) + " overlap")
    }

    // Clicks the clock centre and each workspace centre through Qt's pointer
    // dispatch, recording what each reached and what native command ran.
    function survey() {
      const out = { islands: islands(), clock: null, workspaces: [] }
      const clock = findClockButton(layout)
      if (clock && clock.visible && clock.width > 0) {
        const spy = clickSpy.createObject(test, { target: clock, signalName: "clicked" })
        const c = clock.mapToItem(output, clock.width / 2, clock.height / 2)
        ProcessTrap.clear(); Commons.Util.ran = []; Quickshell.detached = []
        mouseClick(output, c.x, c.y)
        out.clock = { x: Math.round(c.x), reached: spy.count === 1, actions: actions() }
        spy.destroy()
      }
      for (const dot of workspaceDots(layout)) {
        Hyprland.dispatched = []
        ProcessTrap.clear(); Commons.Util.ran = []; Quickshell.detached = []
        const p = dot.mapToItem(output, dot.width / 2, dot.height / 2)
        mouseClick(output, p.x, p.y)
        out.workspaces.push({ x: Math.round(p.x), reached: Hyprland.dispatched.length === 1, actions: actions() })
      }
      return out
    }

    function assertClicks(result, label) {
      verify(result.clock !== null, label + ": the clock is shown")
      compare(result.clock.actions, [], label + ": the clock click at " + result.clock.x + " ran a native command")
      verify(result.clock.reached, label + ": a click on the clock centre at " + result.clock.x + " reaches the clock")
      verify(result.workspaces.length >= 3, label + ": workspaces")
      for (const w of result.workspaces) {
        compare(w.actions, [], label + ": the workspace click at " + w.x + " ran a native command")
        verify(w.reached, label + ": the workspace click at " + w.x + " reaches its workspace")
      }
    }

    function save(name, what) {
      if (Native.FixtureConfig.evidence === "") return
      const capture = { finished: false, saved: false }
      const item = what || output
      verify(item.grabToImage(function(result) {
        capture.saved = result.saveToFile(Native.FixtureConfig.evidence + "/" + name + ".png")
        capture.finished = true
      }), name)
      tryVerify(function() { return capture.finished }, 5000, name)
      verify(capture.saved, name)
    }

    function workspaceDots(item) {
      let out = []
      if (item.objectName === "workspaceButton" && item.visible && item.width > 0) out.push(item)
      for (const child of item.children) out = out.concat(workspaceDots(child))
      return out
    }

    Component { id: clickSpy; SignalSpy {} }

    // CC8.6.2: a 650 px output, privilege and recording warnings active,
    // a hosted utility of each reported width. The time alone needs about
    // 92 px with this fixture's font, so at 80 px one shortcut gives way and
    // the whole clock shifts (the candidate elided it to 54 px under the
    // hosted island). At 210 px every redundant
    // shortcut is hidden and the time-only clock is still 3 px short of
    // room: it is hidden (reported) rather than drawn over the workspaces.
    function test_constrainedWidths_data() {
      return [
        { tag: "44", width: 44, clock: "shifted", hidden: [] },
        { tag: "80", width: 80, clock: "shifted", hidden: ["omarchy.bluetooth"] },
        { tag: "210", width: 210, clock: "hidden", hidden: ["omarchy.bluetooth", "omarchy.network", "omarchy.audio"] }
      ]
    }
    function test_constrainedWidths(data) {
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      scene.utilityWidth = data.width
      wait(100)
      waitForRendering(output)
      save("cc862-utility-" + data.width + "-synthetic")
      const result = survey()
      console.log("cc862-survey utility=" + data.width + " " + JSON.stringify(result))
      const d = layout.describe()
      console.log("cc862-layout utility=" + data.width + " " + JSON.stringify(d.layout) + " indicators=" + JSON.stringify(d.indicators))
      compare(d.layout.clock, data.clock, "clock placement")
      compare(d.layout.shortcutsHidden, data.hidden, "redundant shortcuts hidden")
      compare(d.layout.hostedOverflow, false)
      if (data.clock !== "hidden") assertClicks(result, "utility " + data.width)
      else {
        compare(result.clock, null, "a hidden clock takes no click")
        compare(layout.openCalendar(), false, "the calendar does not open from a hidden clock")
        for (const w of result.workspaces) {
          compare(w.actions, [], "utility " + data.width + ": the workspace click at " + w.x + " ran a native command")
          verify(w.reached, "utility " + data.width + ": the workspace click at " + w.x + " reaches its workspace")
        }
      }
      assertSeparated("utility " + data.width)
      compare([d.indicators.shown, d.indicators.complete, d.indicators.offscreen], [2, 2, 0], "both warnings drawn whole on the output")
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) {
        const button = activeButton(dyn(id), id)
        verify(button !== null, id)
        const r = rectOf(button)
        verify(r.x >= 0 && r.x + r.width <= output.width, id + " on the output at " + JSON.stringify(r))
      }
    }

    // CC8.6.3.1: what the 210 px case lacks. The reserved minimum is what
    // the time-only clock draws (never less), and the room is what the fixed
    // islands leave between group gaps.
    function test_clockDeficitMeasured() {
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      scene.utilityWidth = 44
      wait(100)
      const clockButton = findClockButton(layout)
      let island = clockButton
      while (island && !("timeFormat" in island)) island = island.parent
      verify(!island.secondsShown, "time only")
      const drawnTimeOnly = island.width
      verify(layout.clockMinimum >= drawnTimeOnly, "the reservation never comes out short")
      scene.utilityWidth = 210
      wait(150)
      const room = layout.rightStart - layout.leftEnd - 2 * testTheme.m.groupGap
      console.log("cc8631-clock " + JSON.stringify({ room: room, reserved: layout.clockMinimum, drawn: drawnTimeOnly,
        groupGap: testTheme.m.groupGap, hitSide: testTheme.m.hitSide, deficit: layout.clockMinimum - room,
        deficitDrawn: drawnTimeOnly - room,
        battery: layout.hostedIsland.trailingItem.width + testTheme.m.itemGap,
        utility: scene.utilityWidth + testTheme.m.itemGap }))
      compare(layout.describe().layout.clock, "hidden")
    }

    // The 625 px utility: wider than the output allows beside the
    // workspaces even with every redundant shortcut hidden. A physical
    // limitation, reported as such; the warnings stay next to the anchored
    // edge, drawn whole on the output.
    function test_extremeUtilityReported() {
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      scene.utilityWidth = 625
      wait(150)
      waitForRendering(output)
      save("cc862-utility-625-synthetic")
      const d = layout.describe()
      console.log("cc862-layout utility=625 " + JSON.stringify(d.layout) + " indicators=" + JSON.stringify(d.indicators))
      compare(d.layout.hostedOverflow, true, "reported as a limitation")
      compare(d.layout.clock, "hidden")
      compare(d.indicators.placement, "trailing")
      compare([d.indicators.shown, d.indicators.complete, d.indicators.offscreen], [2, 2, 0])
      verify(d.layout.minimumWidth > output.width, "minimum width " + d.layout.minimumWidth)
    }

    // CC8.6.2: press Recording, grow the adjacent utility with the pointer
    // held still, release where the press began: nothing runs, the tooltip
    // is gone.
    function test_heldPressRelocated() {
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      wait(50)
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      mouseMove(output, at.x, at.y)
      tryCompare(bar, "tooltip", "bar.stopRecording")
      mousePress(output, at.x, at.y)
      scene.utilityWidth = 160
      wait(100)
      const moved = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      verify(Math.abs(moved.x - at.x) > recording.width / 2, "the button moved away from the pointer: " + at.x + " -> " + moved.x)
      mouseRelease(output, at.x, at.y)
      wait(50)
      compare(actions(), [], "an obsolete release ran a native command")
      compare(scene.utilityClicks, 0, "the press passed to the widget now under the pointer")
      compare(bar.tooltip, "", "the stale tooltip stayed")
    }

    function cellOf(item) {
      for (let p = item; p; p = p.parent) if (p.objectName === "hostedSlot") return p
      return null
    }

    // The neighbour shrinks instead: the pressed button moves the other way.
    // The pressed fill and the tooltip are cleared at once, before the release.
    function test_heldPressNeighbourShrinks() {
      scene.utilityWidth = 160
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      wait(50)
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const cell = cellOf(dyn("ScreenRecording"))
      const at = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      mouseMove(output, at.x, at.y)
      tryCompare(bar, "tooltip", "bar.stopRecording")
      mousePress(output, at.x, at.y)
      tryCompare(cell.fill, "color", testTheme.pressed)
      scene.utilityWidth = 44
      tryCompare(cell, "pressWithdrawn", true)
      compare(bar.tooltip, "", "tooltip cleared while still held")
      tryCompare(cell.fill, "color", Qt.rgba(0, 0, 0, 0))
      mouseRelease(output, at.x, at.y)
      wait(50)
      compare(actions(), [], "an obsolete release ran a native command")
      compare(cell.pressWithdrawn, false, "released: the widget takes presses again")
      // An ordinary click afterwards still runs the native action.
      const now = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      mouseClick(output, now.x, now.y)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])
    }

    // A press held on the utility; the utility narrows, its left edge moves
    // away and the Recording button arrives under the stationary pointer.
    // Neither the utility nor Recording acts on the release.
    function test_buttonArrivesUnderHeldPointer() {
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      wait(50)
      // Where Recording settles once the utility is 44 px wide again.
      const target = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = target.mapToItem(output, target.width / 2, target.height / 2)
      scene.utilityWidth = 160
      wait(100)
      const utility = hosting.itemsFor("fixture.utility")[0]
      const u = rectOf(utility)
      verify(at.x >= u.x && at.x < u.x + u.width, "the utility is under the pointer first: " + at.x + " in " + JSON.stringify(u))
      mousePress(output, at.x, at.y)
      scene.utilityWidth = 44
      wait(100)
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const r = rectOf(recording)
      verify(at.x >= r.x && at.x < r.x + r.width, "Recording is now under the pointer: " + at.x + " in " + JSON.stringify(r))
      mouseRelease(output, at.x, at.y)
      wait(50)
      compare(actions(), [], "the release ran Recording's native action")
      compare(scene.utilityClicks, 0, "the relocated utility clicked")
      verify(bar.tooltip !== "bar.stopRecording", "Recording's tooltip did not take over the held press")
    }

    // Recording stops while its button is held: it retires; nothing runs.
    function test_retiredDuringPress() {
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      wait(50)
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      mousePress(output, at.x, at.y)
      dyn("ScreenRecording").refresh()
      settle(false, false)
      tryCompare(dyn("ScreenRecording"), "implicitWidth", 0)
      wait(50)
      mouseRelease(output, at.x, at.y)
      wait(50)
      compare(actions(), [], "a retired warning ran its action")
      compare(scene.utilityClicks, 0)
    }

    function statusProbes() {
      return ProcessTrap.commands.filter(function(c) { return c[0] === "omarchy-capture-screenrecording" && c[1] === "--status" }).length
    }

    // Recording started and stopped through the bar, the Control Center and
    // another Omarchy route: the bar's native warning and the Control
    // Center tile agree, the tile offers the action that matches (Stop while
    // recording), and following the native state costs no probe.
    // The Control Center's own reads (Process.testExit: exited, then not
    // running, as Quickshell reports a finished process). Called while no
    // native probe is pending.
    function answerQuick(code) {
      for (const p of ProcessTrap.log) if (p.running) p.testExit(p.command[0] === "omarchy-capture-screenrecording" ? code : 1)
      wait(0)
    }

    function test_barAndControlCenterAgree() {
      // The opening read.
      quick.refresh()
      answerQuick(1)
      tryCompare(recordingTile, "action", "start")
      compare(recordingTile.status, "off")
      save("cc862-cc-01-recording-inactive-synthetic", ccPreview)

      // Started elsewhere (the native menu): the recorder broadcasts, the
      // native indicators re-probe. The tile follows with no probe of its own.
      quick.active = false
      ProcessTrap.clear()
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, false)
      const nativeOnly = statusProbes()
      verify(nativeOnly > 0)
      quick.active = true
      quick.refresh()
      answerQuick(1)
      ProcessTrap.clear()
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      tryCompare(recordingTile, "action", "stop")
      compare(statusProbes(), 2 * nativeOnly, "the two native probe rounds only")
      compare(recordingTile.Accessible.name, "Stop recording")
      verify(recordingTile.lit)
      wait(50)
      save("cc862-cc-02-recording-active-synthetic", ccPreview)
      save("cc862-cc-03-bar-recording-synthetic", output)

      // Stopped from the Control Center: a fresh read, then the native stop.
      ProcessTrap.clear()
      Commons.Util.ran = []
      mouseClick(recordingTile)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]])
      answerQuick(0)
      compare(ProcessTrap.commands[1], ["omarchy-capture-screenrecording", "--stop-recording"])
      answerQuick(0)
      // The tile reads the recorder again; the recorder broadcasts.
      tryVerify(function() { return ProcessTrap.commands.length === 3 })
      compare(ProcessTrap.commands[2], ["omarchy-capture-screenrecording", "--status"])
      answerQuick(1)
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, false)
      tryCompare(dyn("ScreenRecording"), "implicitWidth", 0)
      tryCompare(recordingTile, "action", "start")
      compare(Commons.Util.ran, [], "the stop went through the tile's own native command")

      // Stopped from the bar: the native button's own action, then the
      // broadcast; the tile follows.
      activate(true, false, false)
      tryCompare(recordingTile, "action", "stop")
      wait(50)
      const button = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = button.mapToItem(output, button.width / 2, button.height / 2)
      mouseClick(output, at.x, at.y)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, false)
      tryCompare(dyn("ScreenRecording"), "implicitWidth", 0)
      // The native change from active is a stop or a failed read: unknown,
      // and a click only reads.
      tryCompare(recordingTile, "action", "refresh")
      ProcessTrap.clear()
      mouseClick(recordingTile)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]])
      answerQuick(1)
      compare(ProcessTrap.commands.length, 1, "no action from an unknown tile")
      tryCompare(recordingTile, "action", "start")
    }

    // Remote session and passwordless sudo: the tiles and the bar warnings
    // show the same native state.
    function test_securityTilesFollowTheBar() {
      compare(sudoTile.status, "off")
      compare(sudoTile.action, "none", "never a quick grant")
      remoteProxy.peers = ["peer-a"]
      activate(false, true, true)
      for (const id of ["PasswordlessSudo", "RemoteSession"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      tryCompare(sudoTile, "status", "on")
      compare(sudoTile.action, "revoke")
      verify(sudoTile.warning && remoteTile.warning)
      wait(50)
      save("cc862-cc-04-security-active-synthetic", ccPreview)
      save("cc862-cc-05-bar-security-synthetic", output)
      ProcessTrap.clear()
      mouseClick(sudoTile)
      compare(ProcessTrap.commands, [["omarchy-sudo-passwordless", "--disable"]])
      const revoke = ProcessTrap.lastOf("omarchy-sudo-passwordless")
      revoke.running = false
      revoke.exited(0, 0)
      dyn("PasswordlessSudo").broadcast("refresh")
      settle(false, false)
      tryCompare(sudoTile, "status", "off")
      remote.active = false
      remoteProxy.peers = []
    }

    // ------------------------------------------------- responsive matrix

    // Islands on the output, separated, hit areas apart, the warnings drawn
    // whole; returns the layout description.
    function assertHealthy(label) {
      // Rows lay out at polish time; a rendered frame is not awaited, since
      // a step that changes nothing renders none.
      waitForItemPolished(output)
      const d = layout.describe()
      if (!d.layout.hostedOverflow) {
        assertSeparated(label)
        for (const box of islands()) verify(box.x >= -0.5 && box.x + box.width <= scene.outputWidth + 0.5, label + ": " + box.name + " " + JSON.stringify(box) + " on the output")
      }
      compare(d.indicators.offscreen, 0, label + ": a warning off the output")
      if (d.indicators.transitioning === 0) compare(d.indicators.complete, d.indicators.shown, label + ": warnings drawn whole")
      if (d.layout.clock === "centered") fuzzyCompare(d.islands.clock.x + d.islands.clock.width / 2, scene.outputWidth / 2, 1, label + ": centred")
      return d
    }

    function frameName(n, w) { return "cc862-sweep-" + String(n).padStart(2, "0") + "-" + w + "-synthetic" }

    // The output narrows from a wide desktop to 600 px and back with the
    // title, media and two warnings present: the flexible islands shrink
    // and hide, the clock shifts, redundant shortcuts give way, and all of
    // it returns. Every step keeps the islands apart and the warnings whole.
    function test_widthSweep() {
      media.activePlayer = playerComponent.createObject(test)
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      const widths = [1700, 1500, 1300, 1150, 1050, 950, 880, 820, 760, 700, 650, 620, 600, 620, 650, 700, 760, 820, 880, 950, 1050, 1150, 1300, 1500, 1700]
      const seen = {}
      const steps = []
      let n = 0
      for (const w of widths) {
        scene.outputWidth = w
        wait(60)
        const d = assertHealthy("width " + w)
        const state = { w: w, tier: d.tier, clock: d.layout.clock, title: d.layout.titleShown, media: d.layout.mediaShown, hidden: d.layout.shortcutsHidden.length }
        steps.push(state)
        save(frameName(++n, w))
        // The first time each stage appears, under a stable name.
        const stage = !state.title && !state.media ? (state.hidden > 0 ? "compact-status" : (state.clock === "shifted" ? "clock-shifted" : "both-hidden"))
          : (!state.media || !state.title ? "one-hidden" : (w < 1700 ? "shrinking" : "full"))
        if (!seen[stage]) { seen[stage] = true; save("cc862-stage-" + stage + "-synthetic") }
      }
      console.log("cc862-sweep " + JSON.stringify(steps))
      for (const stage of ["full", "shrinking", "one-hidden", "both-hidden", "compact-status"]) verify(seen[stage], "the sweep shows the " + stage + " stage: " + JSON.stringify(Object.keys(seen)))
      verify(steps.some(function(st) { return st.clock === "shifted" }), "the clock shifted somewhere")
      // Back where it began.
      compare(JSON.stringify(steps[steps.length - 1]), JSON.stringify(steps[0]), "returns to the full presentation")
      compare(steps[0].clock, "centered")
      verify(steps[0].title && steps[0].media)
      save("cc862-stage-return-synthetic")
      media.activePlayer = null
    }

    // At a width where one shortcut has just been hidden, small changes
    // around the limit do not show and hide it again.
    function test_thresholdStable() {
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      let limit = -1
      for (let w = 800; w >= 560; w -= 2) {
        scene.outputWidth = w
        wait(30)
        if (layout.describe().layout.shortcutsHidden.length > 0) { limit = w; break }
      }
      verify(limit > 0, "a width hides a shortcut")
      const changes = []
      let last = layout.describe().layout.shortcutsHidden.length
      for (const dw of [2, -2, 4, -4, 8, 0, 6, -6, 10, 0]) {
        scene.outputWidth = limit + dw
        wait(40)
        assertHealthy("near " + (limit + dw))
        const now = layout.describe().layout.shortcutsHidden.length
        if (now !== last) { changes.push(limit + dw + ":" + now); last = now }
      }
      compare(changes, [], "shortcuts flipped near the limit")
      scene.outputWidth = limit + 2 * testTheme.m.statusSlot + testTheme.m.hysteresis + 16
      tryVerify(function() { return layout.describe().layout.shortcutsHidden.length === 0 }, 1000, "restored with room to spare")
    }

    // A warning opening and closing on a constrained output with animations
    // on: every frame keeps the islands apart and reports the warning as
    // transitioning or whole, never as whole while it is still scaled.
    function test_constrainedTransitions() {
      Commons.Style.reduceMotion = false
      scene.utilityWidth = 80
      activate(false, true, false)
      tryCompare(dyn("PasswordlessSudo"), "activeIndicatorIds", ["PasswordlessSudo"])
      wait(300)
      activate(true, true, false)
      let sawTransition = false
      const until = Date.now() + 320
      let n = 0
      while (Date.now() < until) {
        waitForRendering(output, 40)
        const d = layout.describe()
        assertSeparated("opening frame " + n)
        for (const b of d.indicators.buttons) if (b.transitioning) { sawTransition = true; verify(b.scale < 1 || b.drawn.width < b.natural + 0.5) }
        if (++n % 2 === 0) save("cc862-open-constrained-" + String(n).padStart(2, "0") + "-synthetic")
      }
      verify(sawTransition, "the opening was reported as a transition")
      tryCompare(layout.describe().indicators, "transitioning", 0)
      assertHealthy("opened")
      dyn("ScreenRecording").broadcast("refresh")
      settle(false, true)
      const close = Date.now() + 260
      while (Date.now() < close) { waitForRendering(output, 40); assertSeparated("closing") }
      Commons.Style.reduceMotion = true
    }

    // Two outputs share the hosting; each lays out for its own width.
    function test_twoOutputs() {
      scene.utilityWidth = 210
      const wide = createTemporaryObject(secondOutput, scene)
      tryVerify(function() { return scene.indicatorIds.every(function(id) {
        return hosting.itemsFor("omarchy.indicators").filter(function(w) { return w.indicatorEntries.length === 1 && w.entryId(w.indicatorEntries[0]) === id }).length === 2
      }) })
      activate(true, true, false)
      for (const w of hosting.itemsFor("omarchy.indicators")) w.refresh()
      settle(true, true)
      wait(150)
      const narrowD = layout.describe()
      const wideD = wide.layout.describe()
      compare(narrowD.layout.shortcutsHidden.length, 3, "the narrow output compacts")
      compare(wideD.layout.shortcutsHidden, [], "the wide one does not")
      compare(wideD.layout.clock, "centered")
      compare(wideD.indicators.complete, 2)
      compare(narrowD.indicators.complete, 2)
    }

    // Fractional scaling: Omarchy's 1.25 spacing scale (the metrics grow),
    // on the constrained widths.
    function test_scaled() {
      Commons.Style.spacing.scale = 1.25
      wait(50)
      activate(true, true, false)
      for (const id of ["PasswordlessSudo", "ScreenRecording"]) tryCompare(dyn(id), "activeIndicatorIds", [id])
      for (const w of [1100, 800, 700, 650]) {
        scene.outputWidth = w
        wait(80)
        const d = assertHealthy("scale 1.25 at " + w)
        if (w === 650) save("cc862-scale-1.25-650-synthetic")
        console.log("cc862-scaled " + w + " " + JSON.stringify(d.layout))
      }
      Commons.Style.spacing.scale = 1
    }

    // Without the Control Center no shortcut is hidden (nothing else would
    // offer it) and the native presentation is kept; the layout still
    // never overlaps and reports what does not fit.
    function test_controlCenterDisabled() {
      const settings = JSON.parse(JSON.stringify(scene.defaultSettings))
      settings.controlCenter = false
      bar.settings = settings
      bar.hostedPresentation = [{ id: "fixture.utility" }, { id: "omarchy.indicators", extra: true, settings: {} },
        { id: "omarchy.bluetooth" }, { id: "omarchy.network" }, { id: "omarchy.audio" }]
      bar.replacedHostedIds = []
      tryVerify(function() { return hosting.itemsFor("omarchy.indicators").length === 1 && hosting.itemsFor("omarchy.indicators")[0].bar !== null })
      settle(false, false)
      for (const w of [1300, 650]) {
        scene.outputWidth = w
        wait(80)
        const d = assertHealthy("control center off at " + w)
        compare(d.layout.shortcutsHidden, [], "no Control Center, no hidden shortcut")
        compare(d.indicators.placement, "native")
      }
      save("cc862-cc-disabled-650-synthetic")
      bar.replacedHostedIds = ["omarchy.monitor"]
    }

    // An explicit hosted order whose warnings already fit is kept, even
    // when a wide utility ahead of them does not fit beside the workspaces.
    function test_explicitOrderKeptWhenWarningsFit() {
      const settings = JSON.parse(JSON.stringify(scene.defaultSettings))
      settings.hosted = ["fixture.utility", "omarchy.indicators", "omarchy.bluetooth"]
      bar.settings = settings
      bar.hostedPresentation = [{ id: "fixture.utility" }].concat(scene.indicatorIds.map(function(id) {
        return { id: "omarchy.indicators", key: "omarchy.indicators#" + id, instance: 0, settings: { items: [id] } }
      })).concat([{ id: "omarchy.bluetooth" }])
      tryVerify(function() { return scene.indicatorIds.every(function(id) { return dyn(id) && dyn(id).bar !== null }) })
      settle(false, false)
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      scene.utilityWidth = 560
      wait(150)
      const d = layout.describe()
      compare(d.layout.hostedOverflow, true, "the utility does not fit")
      compare(d.indicators.placement, "leading", "the configured order is kept: its warning fits")
      compare([d.indicators.complete, d.indicators.offscreen], [1, 0])
      const keys = hostedKeys()
      compare(keys.indexOf("fixture.utility") < keys.indexOf("omarchy.indicators#ScreenRecording"), true, "explicit order")
      save("cc862-explicit-order-kept-synthetic")
    }

    function hostedKeys() {
      const island = layout.hostedIsland
      return island.describeSlots().map(function(d) { return d ? d.key : "" })
    }

    // Native drag semantics are kept: a press dragged off its (unmoved)
    // button and back still clicks; dragged off and released elsewhere
    // does not.
    function test_dragOffAndBack() {
      activate(true, false, false)
      tryCompare(dyn("ScreenRecording"), "activeIndicatorIds", ["ScreenRecording"])
      wait(50)
      const recording = activeButton(dyn("ScreenRecording"), "ScreenRecording")
      const at = recording.mapToItem(output, recording.width / 2, recording.height / 2)
      mousePress(output, at.x, at.y)
      mouseMove(output, at.x, at.y + 40)
      mouseRelease(output, at.x, at.y + 40)
      wait(50)
      compare(actions(), [], "released off the button")
      mousePress(output, at.x, at.y)
      mouseMove(output, at.x, at.y + 40)
      mouseMove(output, at.x, at.y)
      mouseRelease(output, at.x, at.y)
      tryCompare(Commons.Util, "ran", ["omarchy-capture-screenrecording --stop-recording"])
    }
  }
}
