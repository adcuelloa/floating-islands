pragma Singleton
import QtQuick

// Test double of Quickshell.Hyprland: widget hosting and workspace adapter tests.
QtObject {
  id: root

  property var focusedMonitor: null
  property var monitorMap: ({})
  property var workspaces: ({ values: [] })
  readonly property QtObject monitors: QtObject { property var values: [] }
  property var dispatched: []

  signal rawEvent(var event)

  function monitorFor(screen) {
    if (!screen) return null
    var name = screen.name || ""
    return monitorMap[name] || null
  }

  function dispatch(expression) {
    dispatched.push(String(expression))
  }

  function refreshMonitors() {}
  function refreshWorkspaces() {}

  function reset() {
    focusedMonitor = null
    monitorMap = ({})
    workspaces = ({ values: [] })
    monitors.values = []
    dispatched = []
  }
}
