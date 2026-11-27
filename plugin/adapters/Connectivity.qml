pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import "../logic/ControlCenter.js" as Model

// Wi-Fi and Bluetooth for the Control Center's tiles. State is read from
// Quickshell's Networking (NetworkManager) and Bluetooth (BlueZ) services,
// whose properties change on their own when anything else (a panel, nmcli,
// rfkill, a hardware switch) changes them. Each provider gives a tile
// { available, blocked, on, connected, detail, count }, request(on, done)
// and refresh(). request runs the command that asks for that state
// (logic/ControlCenter.js radioCommand) and calls done(ok) with its exit
// status; a command still running after commandLimit is stopped and fails.
//
// Switching a radio off can take its device out of both services (see
// ControlCenter.js absent()), so the rfkill switches are read too: one
// read-only `rfkill --json` run, only when something changes (the services'
// devices or radio state, a command's exit, the panel opening), never on a
// timer. Nothing is read while inactive.
Scope {
  id: root

  property bool active: false
  property int commandLimit: 20000

  // The last rfkill read: { wlan, bluetooth } of rfkillState, or nulls.
  property var rfkill: ({ wlan: null, bluetooth: null })
  property bool wifiScanning: false
  property var scannerDevice: null
  property bool bluetoothScanning: false
  property bool owesBluetoothDiscoveryStop: false

  function updateScanner() {
    var nextDevice = null
    if (root.active && root.wifiScanning && root.wifi.on) {
      var devices = Networking.devices ? Networking.devices.values : []
      for (var i = 0; i < devices.length; i++) {
        if (devices[i] && devices[i].type === DeviceType.Wifi) { nextDevice = devices[i]; break }
      }
    }
    if (root.scannerDevice && root.scannerDevice !== nextDevice) {
      root.scannerDevice.scannerEnabled = false
    }
    root.scannerDevice = nextDevice
    if (root.scannerDevice) {
      root.scannerDevice.scannerEnabled = true
    }
  }

  onWifiScanningChanged: updateScanner()
  onWifiDevicesChanged: updateScanner()
  Component.onDestruction: {
    if (root.scannerDevice) root.scannerDevice.scannerEnabled = false
    if (root.owesBluetoothDiscoveryStop && root.defaultBluetoothAdapter && root.defaultBluetoothAdapter.discovering) {
      root.defaultBluetoothAdapter.discovering = false
    }
  }

  readonly property var wifiDevices: {
    if (!root.active) return []
    var devices = Networking.devices ? Networking.devices.values : []
    var out = []
    for (var i = 0; i < devices.length; i++) {
      var d = devices[i]
      if (!d || d.type !== DeviceType.Wifi) continue
      out.push({ connected: d.connected === true, network: Model.connectedNetwork(d.networks ? d.networks.values : []) })
    }
    return out
  }
  readonly property var wifiNetworks: {
    if (!root.active) return []
    var devices = Networking.devices ? Networking.devices.values : []
    var seen = ({})
    var out = []
    for (var i = 0; i < devices.length; i++) {
      var d = devices[i]
      if (!d || d.type !== DeviceType.Wifi || !d.networks) continue
      var nets = d.networks.values || []
      for (var j = 0; j < nets.length; j++) {
        var n = nets[j]
        if (!n || typeof n.name !== "string" || n.name === "" || seen[n.name]) continue
        seen[n.name] = true
        out.push({
          name: n.name,
          connected: n.connected === true,
          known: n.known === true,
          signalStrength: typeof n.signalStrength === "number" ? n.signalStrength : -1,
          secured: n.security !== undefined && n.security !== null && String(n.security) !== "" && String(n.security) !== "Open" && n.security !== 0
        })
      }
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.known !== b.known) return a.known ? -1 : 1
      return (b.signalStrength || 0) - (a.signalStrength || 0)
    })
    return out
  }
  readonly property var bluetoothAdapters: {
    if (!root.active) return []
    var adapters = Bluetooth.adapters ? Bluetooth.adapters.values : []
    var out = []
    for (var i = 0; i < adapters.length; i++) if (adapters[i]) out.push({ enabled: adapters[i].enabled === true })
    return out
  }
  readonly property var defaultBluetoothAdapter: root.active ? Bluetooth.defaultAdapter : null
  readonly property var bluetoothDeviceList: root.active && Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var bluetoothGroups: Model.btDeviceLists(root.bluetoothDeviceList)

  function bluetoothDeviceByAddress(address) {
    var addr = String(address || "")
    if (!addr) return null
    var devs = root.bluetoothDeviceList || []
    for (var i = 0; i < devs.length; i++) {
      if (devs[i] && String(devs[i].address || "") === addr) return devs[i]
    }
    return null
  }

  readonly property var wifi: QtObject {
    readonly property var state: root.active
      ? Model.wifi(Networking.backend === NetworkBackendType.NetworkManager, root.wifiDevices,
          Networking.wifiEnabled, Networking.wifiHardwareEnabled, root.rfkill.wlan)
      : Model.wifi(false, [], false, true, null)
    readonly property bool available: state.available
    readonly property bool blocked: state.blocked
    readonly property bool on: state.on
    readonly property bool connected: state.connected
    readonly property string detail: state.detail
    readonly property int count: state.count
    readonly property var networks: root.wifiNetworks
    readonly property bool scanning: root.wifiScanning && root.scannerDevice !== null

    function setScanning(enabled) { root.wifiScanning = !!enabled }
    function request(on, done) { return wifiRequest.ask(on, done) }
    function connectNetwork(ssid, done) {
      if (!ssid) return false
      return wifiNetAction.run(["omarchy-network-wifi", "connect", "--ssid", "--", String(ssid)], done)
    }
    function disconnectNetwork(done) {
      return wifiNetAction.run(["omarchy-network-wifi", "disconnect"], done)
    }
    // Deferred: both providers ask on every panel open; one read serves both.
    function refresh() { Qt.callLater(root.refresh) }
  }

  readonly property var bluetooth: QtObject {
    readonly property var state: Model.bluetooth(root.bluetoothAdapters, root.active ? root.rfkill.bluetooth : null, root.bluetoothDeviceList)
    readonly property bool available: state.available
    readonly property bool blocked: state.blocked
    readonly property bool on: state.on
    readonly property bool connected: state.connected
    readonly property string detail: state.detail
    readonly property int count: state.count
    readonly property var connectedDevices: root.bluetoothGroups.connected
    readonly property var knownDevices: root.bluetoothGroups.known
    readonly property var discoveredDevices: root.bluetoothGroups.discovered
    readonly property bool scanning: root.bluetoothScanning && !!root.defaultBluetoothAdapter && root.defaultBluetoothAdapter.enabled === true && root.defaultBluetoothAdapter.discovering === true

    function setScanning(enabled) { root.bluetoothScanning = !!enabled }
    function request(on, done) { return bluetoothRequest.ask(on, done) }
    function connectDevice(address, done) {
      if (!address) return false
      return btDeviceAction.run(["omarchy-bluetooth", "connect", "--", String(address)], done)
    }
    function pairDevice(address, done) {
      if (!address) return false
      return btDeviceAction.run(["omarchy-bluetooth", "pair", "--", String(address)], done)
    }
    function disconnectDevice(address, done) {
      if (!address) return false
      var dev = root.bluetoothDeviceByAddress(address)
      if (dev && typeof dev.disconnect === "function") dev.disconnect()
      return btDeviceAction.run(["omarchy-bluetooth", "disconnect", "--", String(address)], done)
    }
    function forgetDevice(address, done) {
      if (!address) return false
      return btDeviceAction.run(["omarchy-bluetooth", "forget", "--", String(address)], done)
    }
    // Deferred: both providers ask on every panel open; one read serves both.
    function refresh() { Qt.callLater(root.refresh) }
  }

  // Re-reads rfkill once, after the current read if one is running.
  property bool rereadRfkill: false
  function refresh() {
    if (!root.active) return
    if (rfkillRead.running) { root.rereadRfkill = true; return }
    rfkillRead.running = true
  }

  // What changes rfkill's meaning for the tiles: devices coming and going,
  // the radios' state, activation. Each schedules one read.
  readonly property string watched: root.active
    ? [root.wifiDevices.length, root.bluetoothAdapters.length, Networking.wifiEnabled,
       Networking.wifiHardwareEnabled, root.bluetooth.on].join(",")
    : ""
  onWatchedChanged: if (root.active) Qt.callLater(root.refresh)
  onActiveChanged: {
    if (!root.active) root.rfkill = { wlan: null, bluetooth: null }
    root.updateScanner()
  }

  Process {
    id: rfkillRead

    command: Model.RFKILL_READ
    stdout: StdioCollector { id: rfkillText }

    onExited: function(exitCode) {
      var text = exitCode === 0 ? rfkillText.text : ""
      root.rfkill = root.active
        ? { wlan: Model.rfkillState(text, "wlan"), bluetooth: Model.rfkillState(text, "bluetooth") }
        : { wlan: null, bluetooth: null }
    }
    onRunningChanged: if (!running && root.rereadRfkill) { root.rereadRfkill = false; Qt.callLater(root.refresh) }
  }

  component Request: Process {
    id: proc

    required property string kind
    // The caller's callback while a request runs.
    property var done: null

    // One request at a time; false when one is already running.
    function ask(on, callback) {
      if (proc.running || proc.done !== null) return false
      proc.done = typeof callback === "function" ? callback : function() {}
      proc.command = Model.radioCommand(proc.kind, on)
      proc.running = true
      limit.restart()
      return true
    }

    function finish(ok) {
      limit.stop()
      var callback = proc.done
      proc.done = null
      if (callback) callback(ok)
      root.refresh()
    }

    onExited: function(exitCode) { proc.finish(exitCode === 0) }
    // A command that could not start, or was stopped, ends without an exit
    // status (a stopped one may report one first, which finishes it).
    onRunningChanged: if (!proc.running && proc.done !== null) proc.finish(false)

    // A command that hangs is stopped (SIGTERM) and fails, so the radio's
    // tile is not refused forever.
    readonly property Timer limit: Timer {
      interval: root.commandLimit
      onTriggered: if (proc.running) proc.running = false
    }
  }

  Request { id: wifiRequest; kind: "wifi" }
  Request { id: bluetoothRequest; kind: "bluetooth" }

  Process {
    id: wifiNetAction
    property var done: null
    function run(cmd, callback) {
      if (running || done !== null || !cmd || !cmd.length) return false
      done = typeof callback === "function" ? callback : function() {}
      command = cmd
      running = true
      netLimit.restart()
      return true
    }
    function finish(ok) {
      netLimit.stop()
      var cb = done
      done = null
      if (cb) cb(ok)
      root.refresh()
    }
    onExited: function(exitCode) { finish(exitCode === 0) }
    onRunningChanged: if (!running && done !== null) finish(false)
    readonly property Timer netLimit: Timer {
      interval: root.commandLimit
      onTriggered: if (wifiNetAction.running) wifiNetAction.running = false
    }
  }

  Process {
    id: btDeviceAction
    property var done: null
    function run(cmd, callback) {
      if (running || done !== null || !cmd || !cmd.length) return false
      done = typeof callback === "function" ? callback : function() {}
      command = cmd
      running = true
      btLimit.restart()
      return true
    }
    function finish(ok) {
      btLimit.stop()
      var cb = done
      done = null
      if (cb) cb(ok)
      root.refresh()
    }
    onExited: function(exitCode) { finish(exitCode === 0) }
    onRunningChanged: if (!running && done !== null) finish(false)
    readonly property Timer btLimit: Timer {
      interval: root.commandLimit
      onTriggered: if (btDeviceAction.running) btDeviceAction.running = false
    }
  }

  // Scoped Bluetooth discovery lifecycle (mirrors stock omarchy.bluetooth):
  // keeps nudging discovery on while the Bluetooth page is open and adapter is
  // powered, and settles StopDiscovery when leaving the page or closing.
  Timer {
    id: btDiscoveryRetry
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.active && root.bluetoothScanning && root.defaultBluetoothAdapter !== null && root.defaultBluetoothAdapter.enabled === true && root.defaultBluetoothAdapter.discovering !== true
    onTriggered: {
      if (!root.defaultBluetoothAdapter) return
      root.owesBluetoothDiscoveryStop = true
      root.defaultBluetoothAdapter.discovering = true
    }
  }

  Timer {
    id: btDiscoveryStop
    interval: 1000
    repeat: true
    property int attempts: 0
    running: (!root.active || !root.bluetoothScanning) && root.owesBluetoothDiscoveryStop && root.defaultBluetoothAdapter !== null && root.defaultBluetoothAdapter.discovering === true
    onRunningChanged: if (running) attempts = 0
    onTriggered: {
      if (!root.defaultBluetoothAdapter) { root.owesBluetoothDiscoveryStop = false; return }
      attempts += 1
      if (attempts > 3) { root.owesBluetoothDiscoveryStop = false; return }
      root.defaultBluetoothAdapter.discovering = false
    }
  }

  Connections {
    target: root.defaultBluetoothAdapter
    function onDiscoveringChanged() {
      if (root.defaultBluetoothAdapter && !root.defaultBluetoothAdapter.discovering) {
        root.owesBluetoothDiscoveryStop = false
      }
    }
  }
}
