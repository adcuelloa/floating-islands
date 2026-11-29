import QtQuick
import QtTest
import qs.Commons
import qs.Commons as Commons
import NativeIndicators as Native
import "../../../plugin/theme"
import "../../../plugin/widgets"

// The Control Center dashboard's 5×2 Quick Settings with every control in
// synthetic inactive, active and unknown states, for visual evidence
// (ISLANDS_QML_EVIDENCE_DIR). All states are synthetic; no action runs.
Item {
  id: scene
  width: 900
  height: 900

  Theme { id: testTheme }

  QtObject {
    id: catalogs
    property var loaded: ({})
    function read(code) {
      if (loaded[code]) return loaded[code]
      var xhr = new XMLHttpRequest()
      xhr.open("GET", Qt.resolvedUrl("../../../plugin/i18n/" + code + ".json"), false)
      xhr.send()
      var copy = loaded
      copy[code] = JSON.parse(xhr.responseText)
      loaded = copy
      return copy[code]
    }
  }

  QtObject {
    id: strings
    function t(key) {
      var value = catalogs.read("en")[key]
      return value !== undefined ? value : key
    }
  }

  component Toggle: QtObject {
    property bool enabled: false
    property bool stayAwake: false
    property bool doNotDisturb: false
    function setNightlight(v) {}
    function setIdleEnabled(v) {}
    function setDoNotDisturb(v) {}
  }
  component Status: QtObject {
    property bool available: true
    property bool known: true
    property bool enabled: false
    property bool busy: false
    property bool error: false
    property bool checked: true
    property int count: 0
    property string detail: ""
    property var peers: []
    function activate() { return false }
  }

  Toggle { id: nightlight }
  Toggle { id: idle }
  Toggle { id: notifications }
  Status { id: microphone }
  Status { id: reminder }
  Status { id: recording }
  Status { id: remote }
  Status { id: sudo }
  Status { id: update }
  Status { id: displays }

  Rectangle {
    id: card
    width: host.width + 32
    height: host.height + 32
    color: testTheme.background

    Item {
      id: host
      x: 16
      y: 16
      width: 352
      height: view.implicitHeight

      ControlCenterView {
        id: view
        anchors.fill: parent
        theme: testTheme
        strings: strings
        services: ({
          nightlight: nightlight, stayAwake: idle, doNotDisturb: notifications, microphone: microphone,
          reminder: reminder, screenRecording: recording, remoteSession: remote, passwordlessSudo: sudo,
          displays: displays, systemUpdate: update
        })
      }
    }
  }

  TestCase {
    name: "QuickSettingsGridEvidence"
    when: windowShown

    function save(name) {
      if (Native.FixtureConfig.evidence === "") return
      const capture = { finished: false, saved: false }
      verify(card.grabToImage(function(result) {
        capture.saved = result.saveToFile(Native.FixtureConfig.evidence + "/" + name + ".png")
        capture.finished = true
      }), name)
      tryVerify(function() { return capture.finished }, 5000, name)
      verify(capture.saved, name)
    }

    function tiles() {
      const out = []
      function walk(item) {
        if (item.key !== undefined && typeof item.activate === "function" && item.objectName !== "radioTile" && item.kind !== undefined) out.push(item)
        for (const child of item.children) walk(child)
      }
      walk(view)
      return out
    }

    function setAll(on) {
      nightlight.enabled = on
      idle.stayAwake = on
      notifications.doNotDisturb = on
      for (const s of [microphone, reminder, recording, remote, sudo, update]) { s.known = true; s.enabled = on }
      reminder.count = on ? 1 : 0
      remote.peers = on ? ["peer-a"] : []
    }

    function shoot(label) {
      wait(80)
      const list = tiles()
      compare(list.length, 10, label + ": ten Quick Settings controls")
      for (const t of list) {
        const p = t.mapToItem(view, 0, 0)
        verify(p.x >= -0.5 && p.x + t.width <= view.width + 0.5, label + ": " + t.key + " inside the dashboard")
        verify(t.Accessible.name.length > 0 && t.tooltipText.indexOf(" · ") > 0, label + ": " + t.key + " named")
      }
      save(label)
    }

    // A light palette next to the stub's dark one (synthetic values).
    readonly property var dark: ({ foreground: "#efe8dc", background: "#171614", accent: "#e8b868", urgent: "#e79a86", muted: "#b3a99a" })
    readonly property var light: ({ foreground: "#2a2622", background: "#f4f0e8", accent: "#a8641c", urgent: "#b4402c", muted: "#6e665c" })
    function palette(p) {
      Commons.Color.foreground = p.foreground
      Commons.Color.background = p.background
      Commons.Color.accent = p.accent
      Commons.Color.urgent = p.urgent
      Commons.Color.muted = p.muted
      Commons.Color.bar.background = p.background
      Commons.Color.bar.text = p.foreground
      Commons.Color.popups.background = p.background
      wait(30)
    }

    function test_states() {
      for (const theme of ["dark", "light"]) {
        palette(theme === "dark" ? dark : light)
        const tag = theme === "dark" ? "" : "-light"
        for (const scale of [1, 1.25]) {
          Style.spacing.scale = scale
          host.width = Math.round(352 * scale)
          wait(50)
          host.height = view.implicitHeight
          setAll(false)
          shoot("cc862-qs-inactive-" + scale + tag + "-synthetic")
          setAll(true)
          shoot("cc862-qs-active-" + scale + tag + "-synthetic")
        }
        Style.spacing.scale = 1
        host.width = 352
        setAll(false)
        for (const s of [reminder, recording, sudo]) s.known = false
        shoot("cc862-qs-unknown-1" + tag + "-synthetic")
        for (const s of [reminder, recording, sudo]) s.known = true
      }
      palette(dark)
    }
  }
}
