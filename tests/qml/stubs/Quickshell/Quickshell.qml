pragma Singleton
import QtQuick

// Test double of Quickshell global singleton.
QtObject {
  property var envMap: ({
    "XDG_STATE_HOME": "/tmp/islands-test-state",
    "HOME": "/tmp/islands-test-home"
  })

  function env(name) {
    return envMap[name] || ""
  }
}
