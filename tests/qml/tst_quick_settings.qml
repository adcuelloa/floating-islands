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
      for (const p of ProcessTrap.log) p.testTerminates = false
      for (const p of ProcessTrap.log) if (p.running) p.testExit(1)
      wait(0)
      ProcessTrap.clear()
      Quickshell.detached = []
      adapter.recordingTimeoutInterval = 10000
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

    // ------------------------------------------------ CC8.6.7 ordering
    // Review CC8.6.6, ported as reproduced.

    // B1: a queued Stop must not survive an observed restart that happens
    // after its informational read ended and before its own read starts.
    function test_queuedStopDoesNotSurviveARestartBeforeItsRead() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      read(0)
      adapter.readRecording()
      const refresh = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(adapter.screenRecording.activate())
      refresh.testExit(0)
      compare(commands("omarchy-capture-screenrecording").length, 1)
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      wait(0)
      const check = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      if (check.running) check.testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").filter(function(argv) { return argv[1] !== "--status" }), [],
        "the old queued Stop stopped the newly active recording")
      compare(tile.action, "stop", "the tile shows the later recording and waits for a new click")
    }

    // B1: a restart observed while the click's own read runs.
    function test_restartDuringActionReadCancelsStop() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      read(0)
      verify(adapter.screenRecording.activate())
      const check = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      check.testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").filter(function(argv) { return argv[1] !== "--status" }), [])
      compare(commands("omarchy-capture-screenrecording").length, 1, "an active report needs no follow-up read")
      wait(100)
      compare(ProcessTrap.commands.length, 1, "no retry without another observation")
      verify(adapter.screenRecording.enabled)
    }

    // B2: an active report from a newly hosted indicator, after an unhosted
    // interval, supersedes an older action read.
    function test_newlyHostedActiveSupersedesActionRead() {
      read(1)
      verify(adapter.screenRecording.activate())
      const check = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      adapter.nativeIndicators = ({ hosted: {}, active: {} })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      verify(adapter.screenRecording.enabled)
      check.testExit(1)
      wait(0)
      compare(commands("omarchy-menu"), [], "the older read authorised Record over a newer active report")
      verify(adapter.screenRecording.enabled)
    }

    // B3: an idle sample from before repeated transitions does not confirm
    // the ambiguous inactivity they end in; one fresh read does.
    function test_ambiguousInactivityNeedsAFreshRead() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      read(1)
      adapter.readRecording()
      const olderRead = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(olderRead.running)
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      verify(!adapter.screenRecording.known)
      olderRead.testExit(1)
      wait(0)
      verify(!adapter.screenRecording.known, "a pre-transition idle sample confirmed the ambiguous inactivity")
      compare(commands("omarchy-capture-screenrecording").length, 2, "one coalesced fresh confirmation")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(100)
      verify(adapter.screenRecording.enabled)
      compare(commands("omarchy-capture-screenrecording").length, 2)
    }

    // The transition matrix. Steps: "a" / "i" / "u" the native indicator
    // reports active / not active / is not hosted; "R" an informational
    // read; "C" a click (accepted), "c" a click refused as busy; "0" / "1" /
    // "2" the running status read exits so; "T" the event loop turns.
    // Each row: the native command that runs (or none), the status reads,
    // the tile's final status and action. Where the intent was dropped, a
    // new explicit click then works (recover: what the recorder reports).
    function test_transitionMatrix_data() {
      return [
        { tag: "click during a refresh", init: "i1", steps: "RC1T1T", runs: "menu", reads: 2, status: "off", action: "start" },
        { tag: "transition while queued", init: "a0", steps: "RCia0T", runs: "", reads: 1, status: "on", action: "stop", recover: 0 },
        { tag: "transition between refresh and check", init: "a0", steps: "RC0iaT", runs: "", reads: 1, status: "on", action: "stop", recover: 0 },
        { tag: "transition during the check", init: "a0", steps: "Cia0T", runs: "", reads: 1, status: "on", action: "stop", recover: 0 },
        { tag: "inactive-active-inactive while Record pends", init: "i1", steps: "Cai1T", runs: "", reads: 2, status: "unknown", action: "refresh", recover: 1 },
        { tag: "unhosted then a newer active report", init: "-1", steps: "Ciua1T", runs: "", reads: 1, status: "on", action: "stop", recover: 0 },
        { tag: "repeated transitions to ambiguous inactivity", init: "i1", steps: "Raiai1T", runs: "", reads: 2, status: "unknown", action: "refresh", recover: 1 },
        { tag: "old idle agreeing with newer ambiguous inactivity", init: "i1", steps: "Rai1T", runs: "", reads: 2, status: "unknown", action: "refresh", recover: 1 },
        { tag: "newer active, then an older idle result", init: "i1", steps: "Ra1T", runs: "", reads: 1, status: "on", action: "stop" },
        { tag: "failed action read", init: "-1", steps: "C2T", runs: "", reads: 1, status: "failed", action: "refresh", recover: 1 },
        { tag: "contradicting fresh action read", init: "-1", steps: "C0T", runs: "", reads: 1, status: "on", action: "stop", recover: 0 },
        { tag: "repeated click while busy", init: "-1", steps: "Cc1Tc", runs: "menu", reads: 1, status: "off", action: "start" }
      ]
    }
    function test_transitionMatrix(data) {
      const hosted = { ScreenRecording: true }
      function native(step) {
        adapter.nativeIndicators = step === "u" ? ({ hosted: {}, active: {} })
          : ({ hosted: hosted, active: step === "a" ? { ScreenRecording: true } : {} })
      }
      // Initial state: the native indicator (or none), then a read's result.
      if (data.init[0] === "a" || data.init[0] === "i") native(data.init[0])
      read(Number(data.init[1]))
      for (const step of data.steps) {
        if (step === "a" || step === "i" || step === "u") native(step)
        else if (step === "R") adapter.readRecording()
        else if (step === "C") verify(adapter.screenRecording.activate(), data.tag + ": click accepted")
        else if (step === "c") verify(!adapter.screenRecording.activate(), data.tag + ": click refused while busy")
        else if (step === "T") wait(0)
        else {
          const proc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
          verify(proc && proc.running, data.tag + ": a status read is running for step " + step)
          proc.testExit(Number(step))
        }
      }
      wait(0)
      // A dispatched native command finishes.
      for (const proc of ProcessTrap.log) if (proc.running && proc.command[1] !== "--status") proc.testExit(0)
      wait(0)
      const ran = commands("omarchy-menu").length > 0 ? "menu"
        : (commands("omarchy-capture-screenrecording").some(function(a) { return a[1] === "--stop-recording" }) ? "stop" : "")
      const reads = commands("omarchy-capture-screenrecording").filter(function(a) { return a[1] === "--status" }).length
      console.log("cc867-matrix " + JSON.stringify({ tag: data.tag, ran: ran, reads: reads, status: tile.status, action: tile.action }))
      compare(ran, data.runs, data.tag + ": native command")
      compare(reads, data.reads, data.tag + ": status reads")
      compare(tile.status, data.status, data.tag + ": final status")
      compare(tile.action, data.action, data.tag + ": final action")
      wait(200)
      compare(commands("omarchy-capture-screenrecording").filter(function(a) { return a[1] === "--status" }).length, reads, data.tag + ": no further autonomous read")
      if (data.recover === undefined) return
      // Recovery: a pending confirmation answers (or an unknown tile's click
      // reads), then a new explicit click works, for the action it shows.
      const pending = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      if (pending && pending.running) {
        pending.testExit(data.recover)
        wait(0)
      } else if (tile.action === "refresh") {
        tile.activate()
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(data.recover)
        wait(0)
      }
      ProcessTrap.clear()
      const expected = data.recover === 0 ? "stop" : "start"
      compare(tile.action, expected, data.tag + ": recovered")
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(data.recover)
      wait(0)
      if (expected === "stop") verify(commands("omarchy-capture-screenrecording").some(function(a) { return a[1] === "--stop-recording" }), data.tag + ": a new click stops")
      else compare(commands("omarchy-menu").length, 1, data.tag + ": a new click opens the start menu")
    }

    // ---- Terminal read ordering (CC8.6.9) ----
    // Every way a recorder read (or the command it authorised) ends without
    // a usable answer, failure, timeout, failure to start, keeps observation
    // order: an outcome older than a native observation changes nothing that
    // observation set, and newer confirmation work runs once afterwards.
    function nativeRec(on) {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: on ? { ScreenRecording: true } : {} })
    }
    function statusReads() { return commands("omarchy-capture-screenrecording").filter(function(c) { return c[1] === "--status" }).length }
    function noAction() {
      compare(commands("omarchy-menu"), [], "no start route")
      compare(commands("omarchy-capture-screenrecording").filter(function(c) { return c[1] !== "--status" }), [], "no stop")
    }
    function settleTerminal(proc) {
      if (proc) proc.testTerminates = false
      adapter.recordingTimeoutInterval = 10000
    }

    // End `proc` (a read or command) as `outcome` says. A timeout is either
    // the stub's immediate stop or, as Quickshell does it, a SIGTERM whose
    // exit (here one claiming "recording") is delivered late.
    function endAs(proc, outcome) {
      if (outcome === "failure") proc.testExit(2)
      else if (outcome === "crash") proc.testExitStatus(0, 1)
      else if (outcome === "startFailure") proc.testFailToStart()
      else if (outcome === "timeout") wait(150)
      else if (outcome === "timeoutLate") {
        tryVerify(function() { return proc.testTerminating }, 1000, "the timeout sent SIGTERM")
        verify(proc.running, "a terminating process is still running")
      }
    }

    function test_terminalOrdering_data() {
      const rows = []
      for (const newer of ["active", "ambiguous"])
        for (const outcome of ["failure", "crash", "timeout", "timeoutLate", "startFailure"])
          rows.push({ tag: newer + "-" + outcome, newer: newer, outcome: outcome })
      return rows
    }
    function test_terminalOrdering(data) {
      nativeRec(false)
      read(1)
      adapter.recordingTimeoutInterval = 100
      adapter.readRecording()
      const older = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      older.testTerminates = data.outcome === "timeoutLate"
      nativeRec(true)
      if (data.newer === "ambiguous") nativeRec(false)
      endAs(older, data.outcome)
      wait(0)
      noAction()
      const record = { phase: "ended" }
      if (data.outcome === "timeoutLate") {
        // Still terminating: nothing else starts (reads stay serialised).
        record.whileTerminating = { reads: statusReads(), status: tile.status, action: tile.action }
        compare(statusReads(), 1, "no read starts while the older one terminates")
        older.testExit(0)
        wait(0)
      }
      record.reads = statusReads(); record.status = tile.status; record.action = tile.action
      record.busy = adapter.screenRecording.busy; record.queued = adapter._actionQueued; record.pending = adapter._confirmPending
      // A start failure (no binary) shows the tile unavailable whatever the
      // state; the observed state underneath still keeps its order.
      const unavailable = data.outcome === "startFailure"
      if (unavailable) compare(tile.status, "unavailable")
      if (data.newer === "active") {
        verify(adapter.screenRecording.known && adapter.screenRecording.enabled, "the newer active observation stays")
        if (!unavailable) { compare(tile.status, "on"); compare(tile.action, "stop") }
        compare(statusReads(), 1, "nothing to confirm: no read")
      } else {
        compare(adapter.screenRecording.known, false, "the newer ambiguous observation is not confirmed by an older read")
        if (!unavailable) compare(tile.status, "unknown")
        compare(statusReads(), 2, "one fresh confirmation after the older read ended")
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
        wait(0)
        compare(tile.status, "off", "confirmed by the fresh read")
        compare(tile.action, "start")
      }
      verify(!adapter.screenRecording.busy && !adapter._actionQueued && !adapter._confirmPending, "no work left")
      wait(250)
      record.final = { reads: statusReads(), status: tile.status, action: tile.action }
      console.log("cc869-terminal " + data.tag + " " + JSON.stringify(record))
      compare(statusReads(), data.newer === "active" ? 1 : 2, "no further autonomous read")
      noAction()
      settleTerminal(older)
      adapter.recordingAvailable = true
      // A normal explicit click still works.
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(data.newer === "active" ? 0 : 1)
      wait(0)
      if (data.newer === "active") compare(commands("omarchy-capture-screenrecording").slice(-1)[0], ["omarchy-capture-screenrecording", "--stop-recording"])
      else compare(commands("omarchy-menu").length, 1, "recovered")
    }

    // The same outcomes for the current read (no newer observation): failed
    // and unknown, no retry; a late exit after a timeout changes nothing.
    function test_currentTerminalOutcome_data() {
      const rows = []
      for (const kind of ["refresh", "confirmation", "action"])
        for (const outcome of ["failure", "crash", "timeout", "timeoutLate", "startFailure"])
          rows.push({ tag: kind + "-" + outcome, kind: kind, outcome: outcome })
      return rows
    }
    function test_currentTerminalOutcome(data) {
      if (data.kind === "confirmation") {
        nativeRec(false); wait(0); nativeRec(true); wait(0)
        adapter.recordingTimeoutInterval = 100
        nativeRec(false)
        wait(0)
      } else {
        read(1)
        adapter.recordingTimeoutInterval = 100
        if (data.kind === "refresh") adapter.readRecording()
        else verify(adapter.screenRecording.activate())
      }
      const proc = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      compare(statusReads(), 1)
      proc.testTerminates = data.outcome === "timeoutLate"
      endAs(proc, data.outcome)
      wait(0)
      const record = {}
      if (data.outcome === "timeoutLate") {
        record.whileTerminating = { reads: statusReads(), status: tile.status }
        // Late, and claiming "recording": not taken.
        proc.testExit(0)
        wait(0)
      }
      record.reads = statusReads(); record.status = tile.status; record.action = tile.action
      compare(tile.status, data.outcome === "startFailure" ? "unavailable" : "failed", "a failed current read is unknown")
      compare(adapter.screenRecording.known, false)
      compare(adapter.screenRecording.error, true)
      verify(!adapter.screenRecording.busy && !adapter._actionQueued && !adapter._confirmPending, "no work left")
      wait(250)
      record.final = { reads: statusReads(), status: tile.status }
      console.log("cc869-current " + data.tag + " " + JSON.stringify(record))
      compare(statusReads(), 1, "no retry")
      noAction()
      settleTerminal(proc)
      adapter.recordingAvailable = true
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(commands("omarchy-menu").length, 1, "recovered by explicit clicks")
    }

    // The authorised command times out after a newer observation: the same
    // rule. Its late exit changes nothing and starts no extra read.
    function test_commandTimeoutKeepsNewerObservation_data() {
      return [{ tag: "active", newer: "active" }, { tag: "ambiguous", newer: "ambiguous" }]
    }
    function test_commandTimeoutKeepsNewerObservation(data) {
      nativeRec(false)
      read(1)
      adapter.recordingTimeoutInterval = 100
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      const menu = ProcessTrap.lastOf("omarchy-menu")
      verify(menu && menu.running)
      menu.testTerminates = true
      nativeRec(true)
      if (data.newer === "ambiguous") nativeRec(false)
      tryVerify(function() { return menu.testTerminating }, 1000)
      wait(0)
      compare(statusReads(), 1, "nothing starts while the command terminates")
      menu.testExit(0)
      wait(0)
      const record = { reads: statusReads(), status: tile.status, action: tile.action }
      if (data.newer === "active") {
        compare(tile.status, "on")
        compare(statusReads(), 1)
      } else {
        compare(tile.status, "unknown")
        compare(statusReads(), 2, "one confirmation")
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
        wait(0)
        compare(tile.action, "start")
      }
      wait(250)
      record.final = { reads: statusReads(), status: tile.status }
      console.log("cc869-command " + data.tag + " " + JSON.stringify(record))
      compare(statusReads(), data.newer === "active" ? 1 : 2)
      compare(commands("omarchy-menu").length, 1)
      settleTerminal(menu)
    }

    // A click while a superseded read terminates waits for its exit, then
    // gets its own read; the late exit authorises nothing itself.
    function test_clickWhileTerminatingGetsItsOwnRead() {
      nativeRec(false)
      read(1)
      adapter.recordingTimeoutInterval = 100
      adapter.readRecording()
      const older = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      older.testTerminates = true
      nativeRec(true)
      tryVerify(function() { return older.testTerminating }, 1000)
      compare(tile.action, "stop")
      verify(adapter.screenRecording.activate())
      compare(statusReads(), 1, "queued behind the terminating read")
      older.testExit(1)
      wait(0)
      noAction()
      compare(statusReads(), 2, "the click's own read")
      settleTerminal(older)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording")[2], ["omarchy-capture-screenrecording", "--stop-recording"])
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(0)
      wait(0)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(250)
      compare(statusReads(), 3, "bounded")
      compare(tile.action, "start")
    }

    // Deactivation drops pending confirmation; a late exit afterwards
    // starts nothing and changes nothing.
    function test_deactivationWithPendingConfirmation() {
      nativeRec(false)
      read(1)
      adapter.readRecording()
      const older = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      older.testTerminates = true
      nativeRec(true)
      nativeRec(false)
      verify(adapter._confirmPending)
      adapter.active = false
      verify(older.testTerminating)
      older.testExit(0)
      wait(100)
      compare(statusReads(), 1)
      verify(!adapter.screenRecording.known && !adapter.screenRecording.busy && !adapter._confirmPending)
      settleTerminal(older)
      adapter.active = true
      wait(100)
      compare(statusReads(), 1, "nothing reads on its own")
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      noAction()
    }

    // The reviewer's (CC8.6.8) reproductions, as written there.
    function test_reviewSupersededFailurePreservesNativeActive() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      read(1)
      adapter.readRecording()
      const oldRead = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      compare(tile.action, "stop")
      oldRead.testExit(2)
      wait(0)
      compare(commands("omarchy-menu"), [])
      compare(commands("omarchy-capture-screenrecording"), [["omarchy-capture-screenrecording", "--status"]])
      verify(adapter.screenRecording.known && adapter.screenRecording.enabled,
        "an obsolete read failure must leave the newer authoritative active state intact")
    }

    function test_reviewObsoleteTerminalPath_data() {
      return [
        {tag:"error-after-ambiguous", failure:"exit", ambiguous:true},
        {tag:"timeout-after-active", failure:"timeout", ambiguous:false},
        {tag:"timeout-after-ambiguous", failure:"timeout", ambiguous:true}
      ]
    }

    function test_reviewObsoleteTerminalPath(data) {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      read(1)
      adapter.recordingTimeoutInterval = 80
      adapter.readRecording()
      const readStartedBeforeObservation = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      if (data.ambiguous) adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      if (data.failure === "exit") readStartedBeforeObservation.testExit(2)
      else wait(100)
      adapter.recordingTimeoutInterval = 10000
      wait(0)
      const reads = commands("omarchy-capture-screenrecording").length
      console.log("review terminal", data.tag, JSON.stringify({reads:reads, tile:tile.status, action:tile.action}))
      compare(commands("omarchy-menu"), [])
      if (!data.ambiguous) {
        verify(adapter.screenRecording.known && adapter.screenRecording.enabled)
        compare(reads, 1)
        return
      }
      verify(!adapter.screenRecording.known)
      compare(reads, 2, "an obsolete failure did not service the pending confirmation")
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(150)
      compare(tile.action, "start")
      compare(commands("omarchy-capture-screenrecording").length, 2)
    }

    function test_reviewDeactivationDropsPendingConfirmation() {
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      read(0)
      verify(adapter.screenRecording.activate())
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      adapter.active = false
      wait(100)
      compare(commands("omarchy-capture-screenrecording"), [["omarchy-capture-screenrecording", "--status"]])
      verify(!adapter.screenRecording.known && !adapter.screenRecording.busy)
      adapter.active = true
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      compare(commands("omarchy-menu"), [])
    }

    function test_reviewPendingConfirmationAfterMenu() {
      read(1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      const menu = ProcessTrap.lastOf("omarchy-menu")
      verify(menu && menu.running)
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: { ScreenRecording: true } })
      adapter.nativeIndicators = ({ hosted: { ScreenRecording: true }, active: {} })
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 1)
      verify(!adapter.screenRecording.known)
      menu.testExit(0)
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 2)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(100)
      compare(tile.action, "start")
      compare(commands("omarchy-capture-screenrecording").length, 2)
      compare(commands("omarchy-menu").length, 1)
    }

    // ---- Command terminal ordering (CC8.6.11) ----
    // The tile's displayed and accessible status agree.
    function presented(status) {
      compare(tile.status, status)
      const text = { failed: "controlCenter.failed", unknown: "controlCenter.unknown", unavailable: "controlCenter.unavailable" }[status]
      if (text) compare(tile.Accessible.description, text, "accessible status")
      else verify(["controlCenter.failed", "controlCenter.unknown", "controlCenter.pending"].indexOf(tile.Accessible.description) === -1, "accessible status " + tile.Accessible.description)
      if (status === "on") compare(tile.Accessible.name, "controlCenter.screenRecording.stop", "accessible action")
    }

    // Every way the authorised command ends (success, nonzero, abnormal,
    // failure to start, timeout, timeout with a late exit), for the start
    // route and Stop, with no newer observation, a newer active one, or
    // newer ambiguous inactivity.
    function test_commandTerminal_data() {
      const rows = []
      for (const phase of ["menu", "stop"])
        for (const newer of ["none", "active", "ambiguous"])
          for (const outcome of ["success", "failure", "crash", "startFailure", "timeout", "timeoutLate"])
            rows.push({ tag: phase + "-" + newer + "-" + outcome, phase: phase, newer: newer, outcome: outcome })
      return rows
    }
    function test_commandTerminal(data) {
      const stop = data.phase === "stop"
      nativeRec(stop)
      read(stop ? 0 : 1)
      adapter.recordingTimeoutInterval = 100
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(stop ? 0 : 1)
      const program = stop ? "omarchy-capture-screenrecording" : "omarchy-menu"
      const cmd = ProcessTrap.lastOf(program)
      verify(cmd && cmd.running && cmd.command[0] === program && (stop ? cmd.command[1] === "--stop-recording" : true))
      cmd.testTerminates = data.outcome === "timeoutLate"
      // Newer observations while the command runs.
      if (data.newer === "active") { if (stop) nativeRec(false); nativeRec(true) }
      if (data.newer === "ambiguous") { if (!stop) nativeRec(true); nativeRec(false) }
      wait(0)
      compare(statusReads(), 1, "nothing reads while the command runs")
      if (data.outcome === "success") cmd.testExit(0)
      else endAs(cmd, data.outcome)
      wait(0)
      const record = {}
      if (data.outcome === "timeoutLate") {
        compare(statusReads(), 1, "nothing starts while the command terminates")
        record.whileTerminating = { reads: statusReads(), status: tile.status }
        cmd.testExit(0)
        wait(0)
      }
      const timeout = data.outcome.indexOf("timeout") === 0
      const failed = data.outcome !== "success"
      // Post-stop verification after a stop that ran and exited (one that
      // failed to start changed nothing); one confirmation for newer
      // ambiguity; coalesced, never more.
      const exitedNormally = ["success", "failure", "crash"].indexOf(data.outcome) !== -1
      const expectReads = 1 + ((data.newer === "ambiguous" || (stop && exitedNormally)) ? 1 : 0)
      record.reads = statusReads(); record.status = tile.status; record.action = tile.action; record.a11y = tile.Accessible.description
      if (data.newer === "active") presented("on")
      else if (data.newer === "ambiguous") presented("unknown")
      else if (failed) presented("failed")
      else if (!stop) presented("off")
      compare(statusReads(), expectReads, "reads")
      compare(commands(program).filter(function(c) { return c[0] === "omarchy-menu" || c[1] === "--stop-recording" }).length, 1, "the command ran once")
      // Answer the pending read (post-stop or confirmation) with the newer truth.
      if (expectReads === 2) {
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(data.newer === "active" ? 0 : 1)
        wait(0)
        presented(data.newer === "active" ? "on" : "off")
      }
      verify(!adapter.screenRecording.busy && !adapter._actionQueued && !adapter._confirmPending, "no work left")
      wait(250)
      record.final = { reads: statusReads(), status: tile.status, a11y: tile.Accessible.description }
      console.log("cc8611-command " + data.tag + " " + JSON.stringify(record))
      compare(statusReads(), expectReads, "no further autonomous read")
      compare(commands("omarchy-menu").length + commands("omarchy-capture-screenrecording").filter(function(c) { return c[1] === "--stop-recording" }).length, 1, "no other command")
      settleTerminal(cmd)
      // Recovery by a new explicit click.
      const on = adapter.screenRecording.known && adapter.screenRecording.enabled
      tile.activate()
      if (adapter.screenRecording.known) {
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(on ? 0 : 1)
      } else {
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
        wait(0)
        tile.activate()
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      }
      wait(0)
      const last = ProcessTrap.log[ProcessTrap.log.length - 1]
      verify(last.command[0] === "omarchy-menu" || last.command[1] === "--stop-recording", "recovered: " + JSON.stringify(last.command))
    }

    // The reviewer's (CC8.6.10) reproductions, as written there.
    function test_reviewCommandTerminalAfterNewObservation_data() {
      const cases = []
      for (const outcome of ["failure", "crash", "startFailure"])
        for (const ambiguous of [false, true])
          cases.push({tag: outcome + (ambiguous ? "-ambiguous" : "-active"), outcome: outcome, ambiguous: ambiguous})
      return cases
    }

    function test_reviewCommandTerminalAfterNewObservation(data) {
      nativeRec(false)
      read(1)
      verify(adapter.screenRecording.activate())
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      const menu = ProcessTrap.lastOf("omarchy-menu")
      verify(menu && menu.running)
      nativeRec(true)
      if (data.ambiguous) nativeRec(false)
      wait(0)
      compare(statusReads(), 1)
      endAs(menu, data.outcome)
      wait(0)
      console.log("review command", data.tag, JSON.stringify({reads:statusReads(), status:tile.status, action:tile.action}))
      compare(commands("omarchy-menu").length, 1)
      if (data.ambiguous) {
        compare(statusReads(), 2)
        verify(!adapter.screenRecording.known)
        const intermediate = tile.status
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
        wait(100)
        compare(statusReads(), 2)
        compare(tile.action, "start")
        compare(intermediate, "unknown", "an obsolete command failure must not replace the newer ambiguous state")
      } else {
        compare(statusReads(), 1)
        verify(adapter.screenRecording.enabled)
        compare(tile.status, "on", "an obsolete command failure must not replace the newer active presentation")
      }
    }

    function test_reviewStartFailureRecoversViaExplicitRefresh() {
      nativeRec(false)
      read(1)
      adapter.readRecording()
      nativeRec(true)
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testFailToStart()
      wait(0)
      compare(tile.status, "unavailable")
      verify(adapter.screenRecording.enabled)
      verify(!adapter.screenRecording.activate())
      noAction()
      compare(statusReads(), 1)
      adapter.refresh()
      const probe = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      verify(probe.running)
      probe.testExit(0)
      wait(0)
      compare(tile.status, "on")
      compare(tile.action, "stop")
      compare(statusReads(), 2)
      noAction()
    }

    function test_reviewObservationVoidsClickWhileTerminating() {
      nativeRec(false)
      read(1)
      adapter.recordingTimeoutInterval = 80
      adapter.readRecording()
      const old = ProcessTrap.lastOf("omarchy-capture-screenrecording")
      old.testTerminates = true
      nativeRec(true)
      tryVerify(function() { return old.testTerminating }, 1000)
      verify(adapter.screenRecording.activate())
      nativeRec(false)
      nativeRec(true)
      old.testExit(0)
      wait(100)
      settleTerminal(old)
      compare(statusReads(), 1)
      noAction()
      compare(tile.status, "on")
    }

    // A status read that never answers times out: unknown, nothing runs,
    // no retry; the next click reads again and works.
    function test_timeoutAndRecovery() {
      adapter.recordingTimeoutInterval = 100
      read(1)
      verify(adapter.screenRecording.activate())
      tryCompare(tile, "status", "failed", 1000)
      compare(adapter.screenRecording.known, false)
      compare(commands("omarchy-menu"), [])
      wait(300)
      compare(commands("omarchy-capture-screenrecording").length, 1, "no retry")
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      tile.activate()
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(commands("omarchy-menu").length, 1, "recovered")
      adapter.recordingTimeoutInterval = 10000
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
    // A stop from the tile, then the native indicator's own report of it.
    // Reported before the post-stop read starts, that read confirms it;
    // reported while it runs, the read predates the report and one more
    // read confirms it (CC8.6.7). Bounded either way, no retry.
    function test_stopReadsOnceOnly_data() {
      return [{ tag: "reported before the post-stop read", during: false, reads: 3 },
        { tag: "reported during the post-stop read", during: true, reads: 4 }]
    }
    function test_stopReadsOnceOnly(data) {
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
      if (!data.during) adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
      wait(0)
      compare(commands("omarchy-capture-screenrecording").length, 3, "one read after the stop")
      if (data.during) {
        adapter.nativeIndicators = ({ hosted: ({ ScreenRecording: true }), active: ({}) })
        ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
        wait(0)
        compare(tile.action, "refresh", "a read that predates the report does not confirm it")
        compare(commands("omarchy-capture-screenrecording").length, 4, "one confirmation, coalesced")
      }
      ProcessTrap.lastOf("omarchy-capture-screenrecording").testExit(1)
      wait(0)
      compare(tile.action, "start")
      wait(300)
      compare(commands("omarchy-capture-screenrecording").length, data.reads, "bounded, no retry")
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
