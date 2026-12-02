import QtQuick
import QtTest
import "../../plugin/theme"
import "../../plugin/widgets"

Item {
  id: scene
  width: 480
  height: 760

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) {
      return key === "controlCenter.bluetooth.forgetDevice" ? "Forget %1" : key
    }
  }

  function findByObjectName(rootItem, name) {
    if (!rootItem) return null
    if (rootItem.objectName === name) return rootItem
    var children = rootItem.children || []
    for (var i = 0; i < children.length; i++) {
      var found = findByObjectName(children[i], name)
      if (found) return found
    }
    return null
  }

  QtObject {
    id: fakeBluetooth
    property bool available: true
    property bool blocked: false
    property bool on: true
    property bool connected: true
    property string detail: "WH-1000XM5"
    property int count: 1
    property bool scanning: false
    property var scanCalls: []
    property var radioCalls: []
    property var actionCalls: []
    property bool failNextPair: false
    property var connectedDevices: [
      { address: "AA:BB:CC:DD:EE:01", label: "WH-1000XM5", connected: true, paired: true, batteryAvailable: true, battery: 80 }
    ]
    property var knownDevices: [
      { address: "AA:BB:CC:DD:EE:02", label: "Keychron K2", connected: false, paired: true, batteryAvailable: false, battery: -1 }
    ]
    property var discoveredDevices: [
      { address: "AA:BB:CC:DD:EE:03", label: "MX Master 3", connected: false, paired: false, batteryAvailable: false, battery: -1 }
    ]

    function setScanning(enabled) {
      scanning = !!enabled
      scanCalls = scanCalls.concat([!!enabled])
    }
    function request(target, done) {
      radioCalls = radioCalls.concat([target])
      done(true)
      return true
    }
    function connectDevice(addr, done) {
      actionCalls = actionCalls.concat(["connect:" + addr])
      done(true)
      return true
    }
    function disconnectDevice(addr, done) {
      actionCalls = actionCalls.concat(["disconnect:" + addr])
      done(true)
      return true
    }
    function pairDevice(addr, done) {
      actionCalls = actionCalls.concat(["pair:" + addr])
      var ok = !failNextPair
      failNextPair = false
      done(ok)
      return true
    }
    function forgetDevice(addr, done) {
      actionCalls = actionCalls.concat(["forget:" + addr])
      done(true)
      return true
    }
    function refresh() {}
  }

  QtObject {
    id: fakeWifi
    property bool available: true
    property bool blocked: false
    property bool on: false
    property bool connected: false
    property string detail: ""
    property int count: 0
    property bool scanning: false
    property var networks: []
    function setScanning(enabled) { scanning = !!enabled }
    function request(on, done) { done(true); return true }
    function refresh() {}
  }

  property var activatedActions: []

  QtObject {
    id: micProxy
    property bool available: true
    property bool enabled: false
    function setMicrophoneEnabled(on) {
      enabled = !!on
      return true
    }
  }

  QtObject {
    id: reminderProxy
    property bool available: true
    property bool enabled: true
    property string detail: "1 reminder in 10m"
    function activate() { scene.activatedActions = scene.activatedActions.concat(["reminder"]) }
  }

  QtObject {
    id: recordingProxy
    property bool available: true
    property bool enabled: false
    function activate() { scene.activatedActions = scene.activatedActions.concat(["screenRecording"]) }
  }

  QtObject {
    id: displaysProxy
    property bool available: true
    function activate() { scene.activatedActions = scene.activatedActions.concat(["displays"]) }
  }

  QtObject {
    id: updateProxy
    property bool available: true
    property bool enabled: true
    property bool checked: true
    function activate() { scene.activatedActions = scene.activatedActions.concat(["systemUpdate"]) }
  }

  SignalSpy { id: panelSpy; target: view; signalName: "panelRequested" }

  ControlCenterView {
    id: view
    width: 360
    height: 720
    screenWidth: 1920
    theme: testTheme
    strings: testStrings
    wifi: fakeWifi
    bluetooth: fakeBluetooth
    bluetoothPanelId: "omarchy.bluetooth"
    services: ({
      microphone: micProxy,
      reminder: reminderProxy,
      screenRecording: recordingProxy,
      displays: displaysProxy,
      systemUpdate: updateProxy
    })
  }

  TestCase {
    name: "ControlCenterCC5"
    when: windowShown

    function init() {
      view.reset()
      fakeBluetooth.scanCalls = []
      fakeBluetooth.radioCalls = []
      fakeBluetooth.actionCalls = []
      fakeBluetooth.failNextPair = false
      scene.activatedActions = []
      panelSpy.clear()
      wait(0)
    }

    function test_bluetoothCardOpensInternalPageAndIconTogglesIndependently() {
      var btCard = scene.findByObjectName(view, "radioCard_bluetooth")
      verify(btCard !== null)
      var btToggle = scene.findByObjectName(btCard.parent, "radioIconBadge")
      verify(btToggle !== null)

      mouseClick(btToggle)
      compare(fakeBluetooth.radioCalls, [false])
      compare(view.page, "main")

      mouseClick(btCard)
      compare(view.page, "bluetooth")
      compare(view.preferredWidth, view.mainWidth)
      verify(fakeBluetooth.scanCalls.indexOf(true) !== -1)
      wait(0)

      var btPage = scene.findByObjectName(view, "bluetoothPage")
      verify(btPage !== null)
      verify(btPage.visible)

      var connRow = scene.findByObjectName(btPage, "btDevice_connected_AA:BB:CC:DD:EE:01")
      var knownRow = scene.findByObjectName(btPage, "btDevice_known_AA:BB:CC:DD:EE:02")
      var discRow = scene.findByObjectName(btPage, "btDevice_discovered_AA:BB:CC:DD:EE:03")
      var forgetBtn = scene.findByObjectName(btPage, "btForget_AA:BB:CC:DD:EE:02")
      verify(connRow !== null && knownRow !== null && discRow !== null && forgetBtn !== null)
      verify(forgetBtn.width > 0)
      verify(forgetBtn.x >= knownRow.x + knownRow.width)

      mouseClick(connRow)
      mouseClick(knownRow)
      mouseClick(forgetBtn)
      mouseClick(discRow)
      compare(fakeBluetooth.actionCalls, [
        "disconnect:AA:BB:CC:DD:EE:01",
        "connect:AA:BB:CC:DD:EE:02",
        "forget:AA:BB:CC:DD:EE:02",
        "pair:AA:BB:CC:DD:EE:03"
      ])

      fakeBluetooth.failNextPair = true
      mouseClick(discRow)
      compare(panelSpy.count, 1)
      compare(panelSpy.signalArguments[0][0], "omarchy.bluetooth")

      view.showMain()
      compare(view.page, "main")
      compare(fakeBluetooth.scanCalls[fakeBluetooth.scanCalls.length - 1], false)
    }

    function test_quickSettingsSecondRowAndSemantics() {
      compare(view.systemColumns, 5)
      var tileGrid = scene.findByObjectName(view, "groupSystem")
      verify(tileGrid !== null)

      // Displays is an action button (not CheckBox), Reminder/SystemUpdate/ScreenRecording are statusActions.
      var children = view.controls()
      var hasMic = false
      var hasDisplays = false
      for (var i = 0; i < children.length; i++) {
        if (children[i].Accessible && children[i].Accessible.name === "controlCenter.microphone") {
          hasMic = true
          compare(children[i].Accessible.role, Accessible.CheckBox)
          compare(children[i].Accessible.checked, false)
        }
        if (children[i].Accessible && children[i].Accessible.name === "controlCenter.displays") {
          hasDisplays = true
          compare(children[i].Accessible.role, Accessible.Button)
          compare(children[i].Accessible.checkable, false)
        }
      }
      verify(hasMic)
      verify(hasDisplays)

      displaysProxy.activate()
      reminderProxy.activate()
      recordingProxy.activate()
      updateProxy.activate()
      compare(scene.activatedActions, ["displays", "reminder", "screenRecording", "systemUpdate"])
    }
  }
}
