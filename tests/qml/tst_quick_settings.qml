import QtQuick
import QtTest
import Quickshell.Io
import qs.Commons as Commons
import "../../plugin/adapters"
import "../../plugin/theme"
import "../../plugin/widgets"

// Verifies authoritative screen-recording status checks, serialized async
// action lifecycle, failure handling, and ControlCenterTile busy/error UI.
Item {
  id: scene
  width: 300
  height: 200

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) { return key }
  }

  QuickSettingsAdapter {
    id: adapter
    active: true
  }

  ControlCenterTile {
    id: tile
    theme: testTheme
    strings: testStrings
    key: "screenRecording"
    kind: "statusAction"
    proxy: adapter.screenRecording
  }

  ControlCenterTile {
    id: reminderTile
    x: 100
    theme: testTheme
    strings: testStrings
    key: "reminder"
    kind: "statusAction"
    proxy: adapter.reminder
  }

  TestCase {
    name: "QuickSettingsIconography"
    when: windowShown

    function child(item, name) {
      if (item.objectName === name) return item
      for (const c of item.children) { const found = child(c, name); if (found) return found }
      return null
    }

    // CC8.5: the tiles draw the same native glyph as the bar indicators, in
    // the shell's font, with their own state ink and accessible name.
    function test_sharedFunctionsUseTheNativeGlyph() {
      for (const [t, codepoint] of [[tile, 0xf0ec2], [reminderTile, 0xf088c]]) {
        const glyph = child(t, "strokeIconGlyph")
        verify(glyph !== null && glyph.visible, t.key)
        compare(glyph.text.codePointAt(0), codepoint, t.key)
        compare(glyph.font.family, Commons.Style.font.family, t.key)
        verify(Qt.colorEqual(glyph.color, t.iconInk), t.key + " follows the tile's state ink")
        verify(String(t.Accessible.name).length > 0, t.key + " keeps an accessible name")
      }
    }
  }

  TestCase {
    name: "QuickSettingsRecording"
    when: windowShown

    function init() {
      ProcessTrap.clear()
      adapter.active = false
      adapter.statusRecording = false
      adapter.recordingAvailable = true
      adapter.recordingError = false
      adapter.active = true
      wait(0)
    }

    function test_activeStatusTriggersStopAndReleasesBusy() {
      verify(adapter.screenRecording.activate())
      verify(adapter.screenRecording.busy)
      compare(tile.status, "pending")
      compare(tile.statusText, "controlCenter.pending")
      // Repeated activation while busy is refused without spawning another process.
      verify(!adapter.screenRecording.activate())
      compare(ProcessTrap.commands.length, 1)
      compare(ProcessTrap.commands[0], ["omarchy-capture-screenrecording", "--status"])

      var statusProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(statusProc !== null)
      statusProc.testExit(0)
      wait(0)

      compare(ProcessTrap.commands.length, 2)
      compare(ProcessTrap.commands[1], ["omarchy-capture-screenrecording", "--stop-recording"])
      verify(adapter.screenRecording.busy)
      verify(adapter.screenRecording.enabled)

      var stopProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      stopProc.testExit(0)
      wait(0)

      verify(!adapter.screenRecording.busy)
      verify(!adapter.screenRecording.enabled)
      verify(!adapter.screenRecording.error)
      compare(tile.status, "off")
    }

    function test_inactiveStatusOpensNativeMenuAndReleasesBusy() {
      verify(adapter.screenRecording.activate())
      verify(adapter.screenRecording.busy)

      var statusProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      statusProc.testExit(1)
      wait(0)

      compare(ProcessTrap.commands.length, 2)
      compare(ProcessTrap.commands[1], ["omarchy-menu", "toggle", "trigger.capture.screenrecord"])
      verify(adapter.screenRecording.busy)
      verify(!adapter.screenRecording.enabled)

      var menuProc = ProcessTrap.lastOf("omarchy-menu")
      verify(menuProc !== null)
      menuProc.testExit(0)
      wait(0)

      verify(!adapter.screenRecording.busy)
      verify(!adapter.screenRecording.error)
    }

    function test_unexpectedStatusFailureSetsErrorAndNeverStopsOrOpensMenu() {
      verify(adapter.screenRecording.activate())
      var statusProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      statusProc.testExit(2)
      wait(0)

      compare(ProcessTrap.commands.length, 1)
      verify(!adapter.screenRecording.busy)
      verify(adapter.screenRecording.error)
      compare(tile.status, "failed")
      compare(tile.statusText, "controlCenter.failed")
    }

    function test_failToStartMarksUnavailableAndReleasesBusy() {
      verify(adapter.screenRecording.activate())
      var statusProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      statusProc.testFailToStart()
      wait(0)

      compare(ProcessTrap.commands.length, 1)
      verify(!adapter.screenRecording.busy)
      verify(adapter.screenRecording.error)
      verify(!adapter.screenRecording.available)
      compare(tile.status, "unavailable")
    }

    function test_refreshUpgradesToActionOnClickWithoutOverlappingStatus() {
      adapter.refresh()
      compare(ProcessTrap.commands.length, 3) // reminder, recording --status, update
      verify(adapter.screenRecording.activate())
      // Still only one --status process spawned.
      var statusCount = 0
      for (var i = 0; i < ProcessTrap.commands.length; i++) {
        if (ProcessTrap.commands[i][0] === "omarchy-capture-screenrecording") statusCount++
      }
      compare(statusCount, 1)

      var statusProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      statusProc.testExit(0)
      wait(0)

      var stopProc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      compare(stopProc.command, ["omarchy-capture-screenrecording", "--stop-recording"])
      stopProc.testExit(0)
      wait(0)
      verify(!adapter.screenRecording.busy)
    }
  }
}
