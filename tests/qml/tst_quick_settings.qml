import QtQuick
import QtTest
import Quickshell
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
    function t(key) { return key === "controlCenter.remoteSession.peers" ? key + " %1" : key }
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

  QtObject {
    id: remote
    property bool available: true
    property bool enabled: false
    property var peers: []
  }

  ControlCenterTile {
    id: remoteTile
    x: 200
    theme: testTheme
    strings: testStrings
    key: "remoteSession"
    kind: "status"
    proxy: remote
  }

  ControlCenterTile {
    id: sudoTile
    y: 100
    theme: testTheme
    strings: testStrings
    key: "passwordlessSudo"
    kind: "status"
    proxy: adapter.passwordlessSudo
  }

  // Authoritative status, the action the tile offers, and its native route.
  // Synthetic states only: every command is trapped (ProcessTrap).
  TestCase {
    id: test
    name: "QuickSettingsRecording"
    when: windowShown

    Component { id: handoverSpy; SignalSpy {} }

    function glyphOf(t) {
      for (const c of [t].concat(t.children)) {
        const found = find(c, "strokeIconGlyph")
        if (found) return found
      }
      return null
    }
    function find(item, name) {
      if (item.objectName === name) return item
      for (const c of item.children) { const found = find(c, name); if (found) return found }
      return null
    }
    function commands(program) { return ProcessTrap.commands.filter(function(c) { return c[0] === program }) }

    function init() {
      // Finish whatever an earlier test left running, so each starts clean.
      for (const p of ProcessTrap.log) if (p.running) p.testExit(1)
      wait(0)
      ProcessTrap.clear()
      Quickshell.detached = []
      adapter.active = false
      adapter.statusRecording = false
      adapter.recordingAvailable = true
      adapter.recordingError = false
      adapter.nativeIndicators = ({ hosted: ({}), active: ({}) })
      adapter.active = true
      wait(0)
    }

    // The tile's status is read once: answer it.
    function read(code) {
      adapter.refresh()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(code)
      // The reminder and update reads the refresh also started.
      for (const p of ProcessTrap.log) if (p.running) p.testExit(1)
      wait(0)
      ProcessTrap.clear()
    }

    function test_unknownIsNeitherOffNorAnAction() {
      compare(tile.status, "unknown")
      compare(tile.statusText, "controlCenter.unknown")
      compare(tile.action, "refresh")
      verify(!tile.lit)
      compare(glyphOf(tile).text.codePointAt(0), 0xf0ec2, "the recording glyph")
      tile.activate()
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]], "unknown: read again, start or stop nothing")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(ProcessTrap.commands.length, 1)
      compare(tile.status, "off")
      compare(tile.action, "start")
    }

    function test_activeShowsStopAndStops() {
      read(0)
      compare(tile.status, "on")
      compare(tile.action, "stop")
      verify(tile.lit, "the active tile presentation")
      compare(tile.Accessible.name, "controlCenter.screenRecording.stop")
      compare(tile.tooltipText, "controlCenter.screenRecording.stop · controlCenter.screenRecording.active")
      verify(glyphOf(tile) === null || !glyphOf(tile).visible, "the stop symbol replaces the recording glyph")
      verify(find(tile, "tileIcon").icon.fill !== undefined, "a filled stop square")

      verify(adapter.screenRecording.activate())
      compare(tile.status, "pending")
      verify(!adapter.screenRecording.activate(), "no second process while busy")
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]])
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(ProcessTrap.commands[1], ["omarchy-capture-screenrecording", "--stop-recording"])
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(10)
      // The stop's exit code is not the recorder's state: it is read again.
      compare(ProcessTrap.commands[2], ["omarchy-capture-screenrecording", "--status"])
      compare(tile.action, "stop", "still the observed state until the read answers")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.status, "off")
      compare(tile.action, "start")
      compare(glyphOf(tile).text.codePointAt(0), 0xf0ec2, "the recording glyph is back")
      compare(tile.Accessible.name, "controlCenter.screenRecording")
    }

    function test_inactiveOpensTheNativeStartRoute() {
      read(1)
      compare(tile.action, "start")
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(ProcessTrap.commands[1], ["omarchy-menu", "toggle", "trigger.capture.screenrecord"])
      ProcessTrap.lastOf("omarchy-menu").testExit(0)
      wait(0)
      verify(!adapter.screenRecording.busy)
      verify(!adapter.screenRecording.error)
    }

    // Stopped elsewhere between showing Stop and the click: the fresh read
    // shows it, and neither stop nor the start menu runs.
    function test_changedElsewhereActsOnNothing() {
      read(0)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]])
      compare(tile.status, "off")
      verify(!adapter.screenRecording.busy)
    }

    function test_unexpectedStatusFailureIsUnknownAndActsOnNothing() {
      read(1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(2)
      wait(0)
      compare(ProcessTrap.commands.length, 1)
      verify(adapter.screenRecording.error)
      compare(tile.status, "failed")
      compare(adapter.screenRecording.known, false)
      verify(!tile.on, "a failed read is not shown as recording or idle")
    }

    function test_failToStartMarksUnavailable() {
      read(1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testFailToStart()
      wait(0)
      compare(ProcessTrap.commands.length, 1)
      verify(!adapter.screenRecording.busy)
      verify(!adapter.screenRecording.available)
      compare(tile.status, "unavailable")
      compare(tile.action, "none")
    }

    // A click while the opening read runs waits for it and acts on nothing.
    function test_clickDuringFirstReadOnlyReads() {
      adapter.refresh()
      tile.activate()
      compare(commands("omarchy-capture-screenrecording").length, 1)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 1)
      compare(tile.action, "stop")
    }

    // Started or stopped through the bar or any Omarchy route: the native
    // helpers broadcast, the hosted native indicator re-probes, and the
    // tile follows without a probe of its own.
    // CC8.6.5 (review CC8.6.4, finding B, case B): an informational read
    // that began before a newer native observation does not replace it.
    function test_olderRefreshDoesNotReplaceNewerNativeState() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      read(1)
      adapter.readRecording()
      const oldRead = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(oldRead.running)
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      verify(adapter.screenRecording.known && adapter.screenRecording.enabled)
      oldRead.testExit(1)
      wait(0)
      verify(adapter.screenRecording.known && adapter.screenRecording.enabled, "the older idle result replaced the newer active observation")
      compare(tile.action, "stop")
      compare(commands("omarchy-capture-screenrecording").length, 1, "an active observation needs no further read")
    }

    // Finding B, case A: a click during an informational read is not
    // authorised by that read; a read started after the click is.
    function test_pendingRefreshDoesNotAuthorizeAClick() {
      read(1)
      adapter.readRecording()
      const oldRead = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(oldRead.running)
      verify(adapter.screenRecording.activate())
      compare(tile.status, "pending")
      verify(!adapter.screenRecording.activate(), "a repeated click while pending does nothing")
      oldRead.testExit(1)
      wait(0)
      compare(commands("omarchy-menu"), [], "the read that sampled before the click authorised Record")
      const reads = commands("omarchy-capture-screenrecording")
      compare(reads.length, 2, "a fresh read follows the click")
      const check = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(check.running, "the fresh read is running")
      check.testExit(1)
      wait(0)
      compare(commands("omarchy-menu"), [["omarchy-menu", "toggle", "trigger.capture.screenrecord"]], "authorised by the fresh read")
    }

    // The tile showed Record; a click during a refresh whose result says a
    // recording is running: the opposite action never runs, the tile shows
    // Stop, and nothing more is read until a new click.
    function test_contradictingRefreshNeedsANewClick() {
      read(1)
      adapter.readRecording()
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(commands("omarchy-menu"), [], "Record did not run")
      compare(commands("omarchy-capture-screenrecording"), [["omarchy-capture-screenrecording", "--status"]], "no stop either, and no second read")
      compare(tile.action, "stop")
      compare(tile.status, "on")
      wait(300)
      compare(ProcessTrap.commands.length, 1, "nothing reads again on its own")
    }

    // Repeated clicks while the native command runs do nothing more.
    function test_repeatedClickDuringAction() {
      read(0)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 2, "the check and the stop")
      verify(!adapter.screenRecording.activate())
      tile.activate()
      compare(ProcessTrap.commands.length, 2, "nothing more while the stop runs")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 3, "one post-stop read")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(300)
      compare(tile.action, "start")
      compare(ProcessTrap.commands.length, 3, "bounded: no further read")
    }

    // A newer native observation arrives while the click's own read runs:
    // that read is superseded and authorises nothing; the tile shows the
    // newer state and waits for a new click.
    function test_supersededActionReadActsOnNothing() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      read(1)
      verify(adapter.screenRecording.activate())
      const check = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      check.testExit(1)
      wait(0)
      compare(commands("omarchy-menu"), [], "a superseded read authorised Record")
      compare(commands("omarchy-capture-screenrecording").length, 1)
      compare(tile.status, "on", "the newer native state")
      compare(tile.action, "stop", "a new click is needed, for the action the tile now shows")
    }

    // A failed action read authorises nothing and leaves the state unknown;
    // a click then reads again (recovery), and the next click acts.
    function test_failedActionReadAndRecovery() {
      read(1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(2)
      wait(0)
      compare(commands("omarchy-menu"), [])
      compare(tile.status, "failed")
      compare(adapter.screenRecording.known, false)
      compare(tile.action, "refresh")
      tile.activate()
      compare(commands("omarchy-menu"), [], "an unknown tile only reads")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(commands("omarchy-menu").length, 1, "recovered")
      compare(commands("omarchy-capture-screenrecording").length, 3, "one read per click, no retry")
    }

    function test_followsTheNativeIndicators() {
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      compare(tile.status, "unknown", "a hosted indicator's first value proves nothing")
      compare(ProcessTrap.commands, [], "nor does it start a read")
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({ ScreenRecording: true }) })
      wait(0)
      compare(tile.action, "stop")
      compare(ProcessTrap.commands, [], "a change to active confirms itself: no read")
      // From active: a stop or a failed native read; the native contract
      // does not tell them apart, so the tile does not claim "not recording"
      // and reads once, coalesced, to settle it.
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      compare(tile.status, "unknown")
      compare(tile.action, "refresh")
      wait(0)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"]], "one authoritative read")
      // A click meanwhile joins that read rather than starting another.
      tile.activate()
      wait(0)
      compare(ProcessTrap.commands.length, 1, "coalesced with the pending read")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.status, "off", "a confirmed external stop")
      compare(tile.action, "start", "the record glyph is back")
      compare(glyphOf(tile).text.codePointAt(0), 0xf0ec2, "the native record glyph")
      // A later native change from active after that read does not unsettle
      // it, and reads nothing more.
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({ ScreenRecording: true }) })
      wait(0)
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      compare(tile.status, "unknown")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      wait(300)
      compare(commands("omarchy-capture-screenrecording").length, 2, "one read per transition, no retries")
    }

    // The confirming read fails: the tile stays unknown and nothing retries.
    function test_failedConfirmationStaysUnknown() {
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({ ScreenRecording: true }) })
      wait(0)
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 1)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(2)
      wait(0)
      compare(tile.status, "failed")
      compare(adapter.screenRecording.known, false, "unconfirmed: unknown, never off")
      wait(1000)
      compare(commands("omarchy-capture-screenrecording").length, 1, "no retry")
    }

    // A stop from the tile: its own post-action read settles the state, and
    // the native change that the stop broadcasts reads nothing more.
    function test_stopReadsOnceOnly() {
      read(0)
      compare(tile.action, "stop")
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({ ScreenRecording: true }) })
      wait(0)
      ProcessTrap.clear()
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"], ["omarchy-capture-screenrecording", "--stop-recording"]])
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      // The native indicator's own probe reports the stop before or after
      // the tile's read; either way one read follows the stop.
      adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 3, "a single read after the stop")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      wait(300)
      compare(commands("omarchy-capture-screenrecording").length, 3)
    }

    // The native Screen recording indicator excluded or not hosted: the
    // tile reads when the Control Center opens and verifies at the click;
    // nothing reads it in between.
    function test_notHostedReadsOnOpenAndAtActionOnly() {
      adapter.nativeIndicators = ({ hosted: ({ PasswordlessSudo: true }), active: ({}) })
      compare(tile.status, "unknown")
      read(1)
      compare(tile.action, "start")
      wait(1500)
      compare(commands("omarchy-capture-screenrecording").length, 0, "no recurring probe")
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(ProcessTrap.commands, [["omarchy-capture-screenrecording", "--status"], ["omarchy-menu", "toggle", "trigger.capture.screenrecord"]])
      ProcessTrap.lastOf("omarchy-menu").testExit(0)
      wait(1500)
      compare(commands("omarchy-capture-screenrecording").length, 1, "no recurring probe after the action")
    }

    // The inherited Reminder limitation: a failed read is not an empty queue.
    function test_reminderFailedReadIsUnknown() {
      adapter.refresh()
      const proc = ProcessTrap.lastOf("omarchy-reminder")
      proc.testExit(1)
      wait(0)
      compare(reminderTile.status, "unknown")
      compare(reminderTile.statusText, "controlCenter.unknown")
      compare(reminderTile.action, "refresh")
      ProcessTrap.clear()
      reminderTile.activate()
      compare(ProcessTrap.commands, [["omarchy-reminder", "show", "--json"]], "read again; nothing opened")
      compare(Quickshell.detached.length, 0)
    }

    function test_remoteSessionInformsAndNeverActs() {
      remote.available = false
      compare(remoteTile.status, "unavailable")
      remote.available = true
      remote.enabled = false
      compare(remoteTile.status, "off")
      compare(remoteTile.statusText, "controlCenter.remoteSession.none")
      compare(remoteTile.action, "none")
      compare(remoteTile.Accessible.role, Accessible.StaticText)
      remote.enabled = true
      remote.peers = ["peer-a"]
      compare(remoteTile.status, "on")
      verify(remoteTile.warning && !remoteTile.lit, "the warning presentation")
      compare(remoteTile.statusText, "controlCenter.remoteSession.peers peer-a")
      compare(glyphOf(remoteTile).text.codePointAt(0), 0xf08b9, "the native remote-session glyph")
      verify(Qt.colorEqual(glyphOf(remoteTile).color, testTheme.dangerText))
      mouseClick(remoteTile)
      compare(ProcessTrap.commands, [], "no invented disconnect")
      remote.enabled = false
      remote.peers = []
    }

    function test_passwordlessSudoRevokesOnlyAndNeverGrants() {
      const handovers = handoverSpy.createObject(test, { target: sudoTile, signalName: "handedOver" })
      compare(sudoTile.status, "unknown", "not hosted: no native state")
      compare(sudoTile.action, "none")
      mouseClick(sudoTile)
      compare(ProcessTrap.commands, [], "unknown: nothing runs")
      compare(Quickshell.detached.length, 0, "unknown: no route offered from a guess")
      compare(handovers.count, 0)
      adapter.nativeIndicators = ({ hosted: ({ PasswordlessSudo: true }), active: ({}) })
      compare(sudoTile.status, "off")
      compare(sudoTile.action, "setup", "not reported active: the native Setup › Security menu, no quick grant")
      compare(sudoTile.statusText, "controlCenter.passwordlessSudo.inactive")
      mouseClick(sudoTile)
      compare(ProcessTrap.commands, [], "no privilege command runs from the tile")
      compare(Quickshell.detached, [["omarchy-menu", "summon", "setup.security"]], "only the approved native menu")
      compare(handovers.count, 1, "the Control Center closes for the native menu")
      compare(sudoTile.status, "off", "opening the menu changes nothing by itself")
      Quickshell.detached = []

      adapter.nativeIndicators = ({ hosted: ({ PasswordlessSudo: true }), active: ({ PasswordlessSudo: true }) })
      compare(sudoTile.status, "on")
      verify(sudoTile.warning)
      compare(sudoTile.action, "revoke")
      compare(sudoTile.Accessible.name, "controlCenter.passwordlessSudo.revoke")
      compare(glyphOf(sudoTile).text.codePointAt(0), 0xf07f5, "the native sudo glyph")
      mouseClick(sudoTile)
      compare(ProcessTrap.commands, [["omarchy-sudo-passwordless", "--disable"]], "the native revoke command")
      compare(Quickshell.detached, [], "active: revoke only, no menu")
      compare(handovers.count, 1, "revoking keeps the Control Center open")
      compare(sudoTile.status, "pending")
      mouseClick(sudoTile)
      compare(ProcessTrap.commands.length, 1, "serialized")
      ProcessTrap.lastOf("omarchy-sudo-passwordless").testExit(0)
      wait(0)
      compare(sudoTile.status, "pending", "the exit code is not the state: wait for the native indicators")
      adapter.nativeIndicators = ({ hosted: ({ PasswordlessSudo: true }), active: ({}) })
      compare(sudoTile.status, "off")

      // A failed revoke is shown as failed, still granted.
      adapter.nativeIndicators = ({ hosted: ({ PasswordlessSudo: true }), active: ({ PasswordlessSudo: true }) })
      mouseClick(sudoTile)
      ProcessTrap.lastOf("omarchy-sudo-passwordless").testExit(1)
      wait(0)
      compare(sudoTile.status, "failed")
      verify(sudoTile.on)
      adapter.nativeIndicators = ({ hosted: ({}), active: ({}) })
      handovers.destroy()
    }
  }
}
