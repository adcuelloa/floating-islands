import QtQuick
import QtTest
import Quickshell.Services.Pipewire
import "../../plugin/theme"
import "../../plugin/theme/Icons.js" as Icons
import "../../plugin/widgets"

Item {
  id: scene
  width: 900
  height: 900

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) {
      if (key === "controlCenter") return "Control Center"
      if (key === "controlCenter.bluetooth") return "Bluetooth"
      if (key === "controlCenter.wifi") return "Wi-Fi"
      if (key === "controlCenter.batteryAndPower") return "Battery & Power"
      if (key === "controlCenter.audio") return "Audio"
      if (key === "controlCenter.audio.noOutputs") return "No output devices"
      if (key === "controlCenter.audio.noInputs") return "No input devices"
      if (key === "controlCenter.audio.noApps") return "No active playback streams"
      if (key === "controlCenter.audio.selected") return "Selected"
      if (key === "controlCenter.audio.virtual") return "Virtual"
      if (key === "controlCenter.audio.openPanel") return "All audio settings"
      if (key === "controlCenter.muted") return "Muted"
      if (key === "controlCenter.unavailable") return "Unavailable"
      if (key === "controlCenter.media.playing") return "Playing"
      if (key === "controlCenter.media.paused") return "Paused"
      if (key === "controlCenter.media.idle") return "Nothing playing"
      if (key === "media") return "Media"
      if (key === "media.previous") return "Previous track"
      if (key === "media.next") return "Next track"
      if (key === "media.play") return "Play"
      if (key === "media.pause") return "Pause"
      return key
    }
  }

  component FakeNode: QtObject {
    property int nodeId: 1
    property string name: ""
    property string description: ""
    property string nickname: ""
    property bool ready: true
    property bool isSink: false
    property bool isStream: false
    property string type: ""
    property var properties: ({})
    property var audio: null
  }

  component FakeAudio: QtObject {
    property real volume: 0.5
    property bool muted: false
  }

  FakeAudio { id: sink1Audio; volume: 0.6; muted: false }
  FakeAudio { id: sink2Audio; volume: 0.4; muted: false }
  FakeAudio { id: src1Audio; volume: 0.75; muted: false }
  FakeAudio { id: stream1Audio; volume: 0.8; muted: false }

  FakeNode { id: sink1; nodeId: 10; name: "alsa_output.speakers"; description: "Speakers"; isSink: true; audio: sink1Audio }
  FakeNode { id: sink2; nodeId: 11; name: "bluez_output.headphones"; description: "Headphones"; isSink: true; audio: sink2Audio }
  FakeNode { id: src1; nodeId: 20; name: "alsa_input.mic"; description: "Built-in Mic"; type: "Audio/Source"; audio: src1Audio }
  FakeNode { id: srcVirtual; nodeId: 21; name: "easyeffects_source"; description: "EasyEffects Mic"; type: "Audio/Source/Virtual"; audio: null }
  FakeNode { id: stream1; nodeId: 30; name: "firefox-stream"; isSink: true; isStream: true; type: "Stream/Output/Audio"; properties: ({ "application.name": "Firefox" }); audio: stream1Audio }

  QtObject {
    id: fakeAudioManager
    property bool outputAvailable: true
    property real outputVolume: sink1Audio.volume
    property bool outputMuted: sink1Audio.muted
    property string outputName: "Speakers"
    property bool inputAvailable: true
    property real inputVolume: src1Audio.volume
    property bool inputMuted: src1Audio.muted
    property string inputName: "Built-in Mic"
    property var sinks: [
      { id: 10, name: "alsa_output.speakers", label: "Speakers", selected: true, available: true, node: sink1 },
      { id: 11, name: "bluez_output.headphones", label: "Headphones", selected: false, available: true, node: sink2 }
    ]
    property var sources: [
      { id: 20, name: "alsa_input.mic", label: "Built-in Mic", selected: true, available: true, virtual: false, node: src1 },
      { id: 21, name: "easyeffects_source", label: "EasyEffects Mic", selected: false, available: true, virtual: true, node: srcVirtual }
    ]
    property var streams: [
      { id: 30, name: "firefox-stream", label: "Firefox", volume: stream1Audio.volume, muted: stream1Audio.muted, available: true, node: stream1 }
    ]
    property var selectedSinkNode: null
    property var selectedSourceNode: null

    function setOutputVolume(v) { sink1Audio.volume = v; outputVolume = v; return true }
    function toggleOutputMute() { sink1Audio.muted = !sink1Audio.muted; outputMuted = sink1Audio.muted; return true }
    function setInputVolume(v) { src1Audio.volume = v; inputVolume = v; return true }
    function toggleInputMute() { src1Audio.muted = !src1Audio.muted; inputMuted = src1Audio.muted; return true }
    function setDefaultSink(n) { selectedSinkNode = n; return true }
    function setDefaultSource(n) { selectedSourceNode = n; return true }
    function setStreamVolume(n, v) { if (n && n.audio) n.audio.volume = v; return true }
    function toggleStreamMute(n) { if (n && n.audio) n.audio.muted = !n.audio.muted; return true }
  }

  QtObject {
    id: fakePower
    property bool available: true
    property string current: "balanced"
    property var profiles: ["power-saver", "balanced", "performance"]
    property bool onBattery: true
    property bool batteryPresent: true
    property var batteryInfo: ({ present: true, percent: 82, status: "discharging", charging: false, timeSeconds: 7200, rateWatts: 10 })
    function setProfile(p) { current = p; return true }
  }

  QtObject {
    id: fakeMedia
    property var activePlayer: QtObject {
      property string trackTitle: "Midnight City"
      property string trackArtist: "M83"
      property string trackAlbum: "Hurry Up, We're Dreaming"
      property string trackArtUrl: ""
      property string identity: "Spotify"
      property bool canPlay: true
      property bool canPause: true
      property bool canGoNext: true
      property bool canGoPrevious: true
      property int playbackState: 1
      property real position: 42
      property real length: 243
    }
    function playerKey(p) { return "spotify" }
    function runAction(a, b, c) {}
  }

  QtObject {
    id: fakeIndicators
    property int activeCount: 2
    property bool screenRecording: true
    property bool micActive: true
    property bool passwordlessSudo: false
    property bool remoteSession: false
    property var activeItems: [
      { key: "screenRecording", label: "Screen Recording · Active", urgent: false },
      { key: "microphone", label: "Microphone · In use", urgent: false }
    ]
  }

  QtObject {
    id: fakeServices
    property var nightlight: QtObject { property bool available: true; property bool enabled: false; function setNightlight(v) { enabled = v } }
    property var stayAwake: QtObject { property bool available: true; property bool stayAwake: false; function setIdleEnabled(v) { stayAwake = !v } }
    property var doNotDisturb: QtObject { property bool available: true; property bool doNotDisturb: false; function setDoNotDisturb(v) { doNotDisturb = v } }
    property var microphone: QtObject { property bool available: true; property bool enabled: true; function setMicrophoneEnabled(v) { enabled = v } }
  }

  SignalSpy { id: panelSpy; target: view; signalName: "panelRequested" }

  ControlCenterView {
    id: view
    x: 20
    y: 20
    width: Math.max(316, preferredWidth)
    height: Math.min(720, implicitHeight)
    theme: testTheme
    strings: testStrings
    services: fakeServices
    audioSink: sink1
    audioManager: fakeAudioManager
    audioPanelId: "omarchy.audio"
    powerProfile: fakePower
    powerPanelId: "omarchy.power"
    mediaService: fakeMedia
    indicators: fakeIndicators
  }

  TestCase {
    name: "ControlCenterCC6"
    when: windowShown

    function find(item, name) {
      if (!item) return null
      if (item.objectName === name) return item
      for (var i = 0; i < item.children.length; i++) {
        var found = find(item.children[i], name)
        if (found) return found
      }
      return null
    }

    function init() {
      view.dashboardVariant = "modularExpandedMedia"
      view.reset()
      view.audioManager = fakeAudioManager
      view.audioPanelId = "omarchy.audio"
      sink1Audio.volume = 0.6
      sink1Audio.muted = false
      src1Audio.volume = 0.75
      src1Audio.muted = false
      fakeAudioManager.outputAvailable = true
      fakeAudioManager.inputAvailable = true
      fakeAudioManager.selectedSinkNode = null
      fakeAudioManager.selectedSourceNode = null
      panelSpy.clear()
      wait(20)
    }

    // CC8.5: the tile draws the native recording glyph the bar shows.
    function test_screenRecordingIconUpdated() {
      compare(Icons.screenRecord.glyph.codePointAt(0), 0xf0ec2, "screenRecord is Omarchy's native record glyph")
      compare(Icons.screenRecord.stroke, "", "no Lucide camera stroke")
    }

    function test_bluetoothHeadingFixed() {
      view.showBluetooth()
      wait(20)
      compare(view.page, "bluetooth")
      compare(find(view, "pageTitle").text, "Bluetooth")
      keyClick(Qt.Key_Escape)
      wait(20)
      compare(view.page, "main")
    }

    function test_quickSettingsTooltipAnchorsToTrigger() {
      var tip = find(view, "quickSettingsTooltip")
      verify(tip !== null)
      compare(tip.visible, false)

      var groups = view.pageGroups()
      var systemGroup = groups[3]
      var firstTile = systemGroup[0][0]
      var fourthTile = systemGroup[0][3]

      view.keyboardShown = true
      firstTile.forceActiveFocus()
      wait(10)
      compare(tip.visible, true)
      var x1 = tip.x

      fourthTile.forceActiveFocus()
      wait(10)
      compare(tip.visible, true)
      var x4 = tip.x
      verify(x4 > x1, "tooltip x shifts from first tile (" + x1 + ") to fourth tile (" + x4 + ")")

      // Dismissal on page change.
      view.showBluetooth()
      wait(10)
      compare(tip.visible, false)
    }

    function test_audioDetailPageFlowAndControls() {
      var moreAudio = find(view, "moreAudio")
      verify(moreAudio !== null)
      moreAudio.forceActiveFocus()
      mouseClick(moreAudio)
      wait(20)

      compare(view.page, "audio")
      compare(find(view, "pageTitle").text, "Audio")
      verify(view.preferredWidth > 316, "audio detail page widens panel adaptively")

      // Output device selection
      var out2 = find(view, "audioOutputDevice_11")
      verify(out2 !== null)
      mouseClick(out2)
      compare(fakeAudioManager.selectedSinkNode, sink2)

      // Independent output & input mute
      var outMute = find(view, "audioPageOutputMute")
      var inMute = find(view, "audioPageInputMute")
      mouseClick(outMute)
      compare(sink1Audio.muted, true)
      compare(src1Audio.muted, false, "muting output does not mute input")
      mouseClick(inMute)
      compare(src1Audio.muted, true)

      // Input device selection including virtual source
      var virtualSrc = find(view, "audioInputDevice_21")
      verify(virtualSrc !== null)
      mouseClick(virtualSrc)
      compare(fakeAudioManager.selectedSourceNode, srcVirtual)

      // Per-app stream mute
      var stMute = find(view, "audioStreamMute_30")
      verify(stMute !== null)
      mouseClick(stMute)
      compare(stream1Audio.muted, true)

      // Native handover button
      var openPanel = find(view, "audioOpenPanel")
      verify(openPanel.visible)
      mouseClick(openPanel)
      compare(panelSpy.count, 1)
      compare(panelSpy.signalArguments[0][0], "omarchy.audio")

      // Escape returns to main and restores focus to moreAudio
      keyClick(Qt.Key_Escape)
      wait(20)
      compare(view.page, "main")
      verify(moreAudio.activeFocus, "focus restored to originating moreAudio control")
    }

    function test_audioEmptyAndUnavailableStates() {
      fakeAudioManager.outputAvailable = false
      fakeAudioManager.inputAvailable = false
      fakeAudioManager.sinks = []
      fakeAudioManager.sources = []
      fakeAudioManager.streams = []
      view.showAudio()
      wait(20)
      compare(find(view, "audioPageNoOutputs").visible, true)
      compare(find(view, "audioPageNoInputs").visible, true)
      compare(find(view, "audioPageNoApps").visible, true)
    }

    function test_modularDashboardAlternatives() {
      // CC6.2 default: modularExpandedMedia, no visible dashboard heading,
      // no battery pill or reserved header space, side-by-side Connectivity,
      // frameless Quick Settings, expanded artwork media.
      fakeIndicators.activeCount = 0
      wait(20)
      compare(find(view, "pageTitle").visible, false)
      compare(find(view, "groupBattery").visible, false)
      compare(find(view, "groupMediaCompact").visible, false)
      compare(find(view, "groupMedia").visible, true)
      compare(find(view, "groupSystem").frameless, true)
      compare(find(view, "compactBatteryPill"), null, "temporary battery pill removed")
      compare(find(view, "powerAccessButton").visible, false, "no battery/power row on default dashboard when battery is present")
      compare(find(view, "pageScroll").anchors.topMargin, 0, "no reserved header space when header is empty")

      // Desktop without battery keeps fallback Power access row inside Control Center.
      fakePower.batteryPresent = false
      fakePower.batteryInfo = ({ present: false, percent: -1, status: "unavailable", charging: false, timeSeconds: 0, rateWatts: 0 })
      wait(20)
      compare(find(view, "powerAccessButton").visible, true, "desktop fallback Power button shown without battery")
      mouseClick(find(view, "powerAccessButton"))
      wait(20)
      compare(view.page, "power")
      compare(find(view, "pageTitle").visible, true)
      compare(find(view, "pageTitle").text, "Battery & Power")
      keyClick(Qt.Key_Escape)
      wait(20)
      compare(view.page, "main")
      compare(find(view, "pageTitle").visible, false)
      fakePower.batteryPresent = true
      fakePower.batteryInfo = ({ present: true, percent: 82, status: "discharging", charging: false, timeSeconds: 7200, rateWatts: 10 })
      wait(20)

      // Reusable alternative: modularCompactMedia in top row + frameless Quick Settings (no battery pill)
      view.dashboardVariant = "modularCompactMedia"
      wait(20)
      compare(find(view, "groupBattery").visible, false)
      compare(find(view, "groupMediaCompact").visible, true)
      compare(find(view, "groupMedia").visible, false)
      compare(find(view, "groupSystem").frameless, true)
      compare(find(view, "compactBatteryPill"), null)

      // Reusable alternative: default preserves legacy CC5.2 Battery card
      view.dashboardVariant = "default"
      wait(20)
      compare(find(view, "groupBattery").visible, true)
      compare(find(view, "groupMediaCompact").visible, false)
      compare(find(view, "groupMedia").visible, true)
      compare(find(view, "groupSystem").frameless, false)
      fakeIndicators.activeCount = 2
    }

    function test_mediaPausedAndCompactSizing() {
      fakeMedia.activePlayer.playbackState = 2
      wait(10)
      compare(find(view, "mediaStateBadge").text, "Spotify · Paused")

      view.dashboardVariant = "modularCompactMedia"
      fakeMedia.activePlayer.trackTitle = "An Extremely Long Track Title That Must Elide Cleanly Without Expanding Compact Media Width"
      wait(10)
      var compact = find(view, "groupMediaCompact")
      verify(compact.width <= 150, "compact media stays bounded (" + compact.width + ")")

      fakeMedia.activePlayer = null
      wait(10)
      compare(find(view, "mediaIdle").visible, true)
      fakeMedia.activePlayer = Qt.createQmlObject('import QtQuick; QtObject { property string trackTitle: "Midnight City"; property string trackArtist: "M83"; property string trackAlbum: ""; property string trackArtUrl: ""; property string identity: "Spotify"; property bool canPlay: true; property bool canPause: true; property bool canGoNext: true; property bool canGoPrevious: true; property int playbackState: 1; property real position: 42; property real length: 243 }', scene)
    }
  }
}
