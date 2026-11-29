import QtQuick

// Stands in for Quickshell's Process: nothing is run. Starting one hands it
// to ProcessTrap, where a test reads its command and ends it with testExit()
// (an exit status) or testFailToStart() (stops with no exit status, as a
// missing binary does, or one stopped with `running = false`).
//
// With testTerminates set, stopping behaves as Quickshell documents it:
// `running = false` only sends SIGTERM, the process keeps running until it
// exits, and its exit is still delivered (testExit / testExitStatus), late.
QtObject {
  id: proc

  property var command: []
  property bool running: false
  property QtObject stdout: null

  property bool testTerminates: false
  // A stop was requested and the process has not exited yet.
  property bool testTerminating: false
  property bool _ending: false

  signal exited(int exitCode, int exitStatus)

  function testExit(code) { testExitStatus(code, 0) }

  function testExitStatus(code, status) {
    proc._ending = true
    proc.testTerminating = false
    proc.exited(code, status)
    proc.running = false
    proc._ending = false
  }

  function testFailToStart() {
    proc._ending = true
    proc.testTerminating = false
    proc.running = false
    proc._ending = false
  }

  onRunningChanged: {
    if (running) {
      if (!testTerminating) ProcessTrap.started(proc)
    } else if (testTerminates && !_ending) {
      // A stop request (SIGTERM): still running until it exits.
      testTerminating = true
      running = true
    }
  }
}
