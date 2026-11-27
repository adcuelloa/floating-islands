pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../logic/ControlCenter.js" as Model

// The power profile for the Control Center. State comes from
// power-profiles-daemon:
//   - one read-only call for the profiles it offers, the active one and any
//     degradation (logic/ControlCenter.js PROFILE_READ). It uses
//     --auto-start=no, so it never starts a daemon that is not running;
//     a failed read means unavailable;
//   - Quickshell's PowerProfiles.profileChanged for changes made anywhere
//     (Omarchy's menu or panel, its automatic AC/battery switch, the CLI).
//     The shell's own battery service already uses that singleton, so this
//     adds no activation; it is only touched while active.
// The read runs on activation, when the panel opens, after our command
// exits and when the power source changes; never on a timer.
//
// request(profile, done) runs Omarchy's helper for the current power source
// (logic/ControlCenter.js profileCommand), which also remembers the choice
// for that source, and calls done(exitCode); -1 when it could not start or
// was stopped at commandLimit. It returns the source asked for, or "" when
// nothing was started (unavailable, not offered, or a request running).
// Nothing here stores a preference or a profile of its own.
Scope {
  id: root

  property bool active: false
  property int commandLimit: 20000

  // The last daemon read (ControlCenter.js parseProfiles), or null.
  property var daemon: null
  // The last native `omarchy-battery-status --shell` read (parsed), or null.
  property var batteryDetails: null
  // False briefly after AC connects while chargeRate settles (matches native power/Panel.qml).
  property bool chargeRateFresh: true

  readonly property var upowerStates: ({
    Charging: UPowerDeviceState.Charging,
    Discharging: UPowerDeviceState.Discharging,
    FullyCharged: UPowerDeviceState.FullyCharged,
    PendingCharge: UPowerDeviceState.PendingCharge
  })

  readonly property bool available: root.active && !!root.daemon && root.daemon.available
  readonly property var profiles: root.available ? root.daemon.profiles : []
  readonly property string current: root.available ? root.daemon.active : ""
  readonly property string degraded: root.available ? root.daemon.degraded : ""
  readonly property var batteryDevice: root.active ? UPower.displayDevice : null
  // External power availability and native per-source power-profile policy key
  // (matches Omarchy's battery/Service.qml and omarchy-powerprofiles-set).
  readonly property bool onBattery: root.active && UPower.onBattery === true
  readonly property string source: Model.powerSource(root.onBattery)
  readonly property var batteryInfo: Model.batteryState(batteryDevice, upowerStates, root.onBattery, root.chargeRateFresh)
  readonly property bool batteryPresent: batteryInfo.present === true
  readonly property bool busy: setProcess.running || setProcess.done !== null

  function request(profile, done) {
    if (!root.available || root.busy) return ""
    var command = Model.profileCommand(root.source, profile, root.profiles)
    if (!command.length) return ""
    setProcess.done = typeof done === "function" ? done : function() {}
    setProcess.command = command
    setProcess.running = true
    limit.restart()
    return command[1]
  }

  property bool rereadPending: false
  property int profileSignals: 0
  property int readProfileSignals: 0
  property string latestSignaledProfile: ""
  property bool batteryStatusRereadPending: false
  property int batteryTransitionEpoch: 0
  property int batteryStatusReadEpoch: 0

  function refreshProfile() {
    if (!root.active) return
    if (readProcess.running) { root.rereadPending = true; return }
    root.rereadPending = false
    root.readProfileSignals = root.profileSignals
    readProcess.running = true
    readLimit.restart()
  }

  function refreshBatteryStatus() {
    if (!root.active || !root.batteryPresent) return
    if (batteryStatusProcess.running) { root.batteryStatusRereadPending = true; return }
    root.batteryStatusRereadPending = false
    root.batteryStatusReadEpoch = root.batteryTransitionEpoch
    batteryStatusProcess.running = true
    batteryStatusLimit.restart()
  }

  function refresh() {
    if (!root.active) return
    root.refreshProfile()
    root.refreshBatteryStatus()
  }

  onActiveChanged: {
    if (root.active) Qt.callLater(root.refresh)
    else {
      root.daemon = null
      root.batteryDetails = null
      root.rereadPending = false
      root.batteryStatusRereadPending = false
      root.latestSignaledProfile = ""
      chargeRateSettle.stop()
      readLimit.stop()
      batteryStatusLimit.stop()
      root.chargeRateFresh = true
    }
  }
  onOnBatteryChanged: {
    if (!root.active) return
    root.batteryTransitionEpoch++
    root.chargeRateFresh = root.onBattery
    if (root.onBattery) chargeRateSettle.stop()
    else chargeRateSettle.restart()
    Qt.callLater(root.refresh)
  }

  // Battery device state can update asynchronously after UPower.onBattery on
  // plug/unplug or charge-limit transitions; refresh helper details on change.
  Connections {
    target: root.batteryDevice
    function onStateChanged() {
      if (!root.active) return
      root.batteryTransitionEpoch++
      Qt.callLater(root.refreshBatteryStatus)
    }
  }

  Timer {
    id: chargeRateSettle
    interval: 90000
    onTriggered: root.chargeRateFresh = true
  }

  Process {
    id: batteryStatusProcess

    command: Model.BATTERY_STATUS_READ
    stdout: StdioCollector { id: batteryStatusText }

    onExited: function(exitCode) {
      batteryStatusLimit.stop()
      if (!root.active) return
      if (root.batteryStatusReadEpoch !== root.batteryTransitionEpoch) {
        // A power-source or battery-state transition happened while the helper
        // was running; discard the stale reply and re-read once finished.
        root.batteryStatusRereadPending = true
        return
      }
      if (exitCode !== 0) return
      let parsed = Model.parseBatteryStatus(batteryStatusText.text)
      // Preserve last good details across transient empty replies on AC plug/unplug.
      if (parsed) root.batteryDetails = parsed
    }
    onRunningChanged: {
      if (!running) {
        batteryStatusLimit.stop()
        if (root.active && root.batteryStatusRereadPending) {
          root.batteryStatusRereadPending = false
          Qt.callLater(root.refreshBatteryStatus)
        }
      }
    }
  }

  Timer {
    id: batteryStatusLimit
    interval: root.commandLimit
    onTriggered: if (batteryStatusProcess.running) batteryStatusProcess.running = false
  }

  // A change made anywhere, as the daemon signals it.
  Connections {
    target: root.active ? PowerProfiles : null
    function onProfileChanged() {
      root.profileSignals++
      var name = Model.profileName(PowerProfiles.profile)
      root.latestSignaledProfile = name
      if (!root.daemon || !root.daemon.available) return
      if (root.daemon.profiles.indexOf(name) === -1) return
      root.daemon = { available: true, profiles: root.daemon.profiles, active: name, degraded: root.daemon.degraded }
    }
  }

  Process {
    id: readProcess

    command: Model.PROFILE_READ
    stdout: StdioCollector { id: readText }

    onExited: function(exitCode) {
      readLimit.stop()
      if (!root.active) { root.daemon = null; return }
      var parsed = Model.parseProfiles(exitCode === 0 ? readText.text : "")
      root.daemon = Model.mergeProfileRead(parsed, root.latestSignaledProfile, root.readProfileSignals, root.profileSignals)
    }
    onRunningChanged: {
      if (!running) {
        readLimit.stop()
        if (root.active && root.rereadPending) {
          root.rereadPending = false
          Qt.callLater(root.refreshProfile)
        }
      }
    }
  }

  Timer {
    id: readLimit
    interval: root.commandLimit
    onTriggered: if (readProcess.running) readProcess.running = false
  }

  Process {
    id: setProcess

    // The caller's callback while a request runs.
    property var done: null

    function finish(code) {
      limit.stop()
      var callback = setProcess.done
      setProcess.done = null
      if (callback) callback(code)
      root.refresh()
    }

    onExited: function(exitCode) { setProcess.finish(exitCode) }
    // A command that could not start, or was stopped, ends without an exit
    // status (a stopped one may report one first, which finishes it).
    onRunningChanged: if (!running && setProcess.done !== null) setProcess.finish(-1)
  }

  // A helper that hangs is stopped (SIGTERM) and reported as -1.
  Timer {
    id: limit
    interval: root.commandLimit
    onTriggered: if (setProcess.running) setProcess.running = false
  }
}
