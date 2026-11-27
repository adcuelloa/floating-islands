pragma Singleton
import QtQuick

// Stands in for Quickshell's Bluetooth singleton: tests set the adapters and devices.
QtObject {
  property QtObject adapters: QtObject { property var values: [] }
  property var defaultAdapter: null
  property QtObject devices: QtObject { property var values: [] }
}
