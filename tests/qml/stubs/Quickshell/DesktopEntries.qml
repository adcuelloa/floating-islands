pragma Singleton
import QtQuick

// Test double of Quickshell's DesktopEntries: no applications are installed,
// so a window title falls back to its kind's symbol.
QtObject {
  readonly property QtObject applications: QtObject { property var values: [] }
  function heuristicLookup() { return null }
}
