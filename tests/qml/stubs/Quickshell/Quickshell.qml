pragma Singleton
import QtQuick

// Test double of Quickshell global singleton.
QtObject {
  property var detached: []
  function execDetached(argv) { detached = detached.concat([argv]) }
  property var envMap: ({
    "XDG_STATE_HOME": "/tmp/islands-test-state",
    "HOME": "/tmp/islands-test-home"
  })

  function env(name) {
    return envMap[name] || ""
  }
}
