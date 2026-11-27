import QtQuick
import QtTest
import qs.Commons
import qs.Commons as Commons
import "../../plugin/theme"
import "../../plugin/theme/Palette.js" as Palette
import "../../plugin/widgets"

// ControlCenterMedia, ControlCenterIndicators, and shared-service parity with
// MediaIsland: idle/unavailable states, playing/paused transitions, artwork
// placeholder & backdrop, read-only progress & timestamps, supported action
// routing, active-only indicators strip, long metadata, narrow width,
// keyboard activation, contrast, and reduced motion.
Item {
  id: scene
  width: 600
  height: 520

  Theme { id: theme }

  QtObject {
    id: strings
    function t(key) {
      var map = {
        "media": "Media",
        "media.previous": "Previous track",
        "media.next": "Next track",
        "media.play": "Play",
        "media.pause": "Pause",
        "media.show": "Show media controls: %1",
        "media.hide": "Hide media controls: %1",
        "controlCenter.unavailable": "Unavailable",
        "controlCenter.media.idle": "Nothing playing",
        "controlCenter.media.playing": "Playing",
        "controlCenter.media.paused": "Paused",
        "controlCenter.indicator.mic": "Microphone in use",
        "controlCenter.indicator.recording": "Screen recording active",
        "controlCenter.indicator.remote": "Remote session active",
        "controlCenter.indicator.remotePeers": "Remote session: %1",
        "controlCenter.indicator.sudo": "Passwordless sudo active"
      }
      return map[key] !== undefined ? map[key] : key
    }
  }

  Component {
    id: playerComponent
    QtObject {
      property string trackTitle: "Midnight Drift"
      property string trackArtist: "Kaito Nakamura"
      property string trackAlbum: "Neon Rain"
      property string trackArtUrl: ""
      property string identity: "Spotify"
      property bool isPlaying: true
      property bool canGoNext: true
      property bool canGoPrevious: true
      property bool canTogglePlaying: true
      property bool canPlay: true
      property bool canPause: true
      property bool positionSupported: true
      property bool lengthSupported: true
      property real position: 75
      property real length: 225
      property int positionRequests: 0
      onPositionChanged: positionRequests++
    }
  }

  QtObject {
    id: service
    property var activePlayer: null
    property var actions: []
    function runAction(action, feedback, key) { actions = actions.concat([action + ":" + key + ":" + feedback]) }
    function playerKey(player) { return player ? "mpris:shared" : "" }
  }

  QtObject {
    id: indicatorsProvider
    property bool micInUse: false
    property bool recording: false
    property bool remoteActive: false
    property bool sudoGranted: false
    property var remotePeers: []
    property var actions: []
    function toggleMicMute() { actions = actions.concat(["mic"]); micInUse = false }
    function stopRecording() { actions = actions.concat(["recording"]); recording = false }
    function disableSudo() { actions = actions.concat(["sudo"]); sudoGranted = false }
  }

  MediaIsland {
    id: barMedia
    theme: theme
    strings: strings
    service: service
    tier: "full"
  }

  ControlCenterMedia {
    id: card
    y: 80
    width: 320
    theme: theme
    strings: strings
    service: service
    panelOpen: true
    keyboardShown: true
  }

  ControlCenterMedia {
    id: unavailableCard
    y: 300
    width: 320
    theme: theme
    strings: strings
    service: null
    panelOpen: false
  }

  ControlCenterIndicators {
    id: indicators
    x: 200
    y: 420
    theme: theme
    strings: strings
    provider: indicatorsProvider
    keyboardShown: true
  }

  TestCase {
    name: "ControlCenterMedia"
    when: windowShown

    function findNamed(root, name) {
      if (!root) return null
      if (root.objectName === name) return root
      var children = root.children || []
      var i
      for (i = 0; i < children.length; i++) {
        var hit = findNamed(children[i], name)
        if (hit) return hit
      }
      return null
    }

    function init() {
      service.activePlayer = playerComponent.createObject(scene)
      service.actions = []
      card.width = 320
      card.panelOpen = true
      card.keyboardShown = true
      Style.reduceMotion = false
      indicatorsProvider.micInUse = false
      indicatorsProvider.recording = false
      indicatorsProvider.remoteActive = false
      indicatorsProvider.sudoGranted = false
      indicatorsProvider.remotePeers = []
      indicatorsProvider.actions = []
    }

    function cleanup() {
      var p = service.activePlayer
      service.activePlayer = null
      if (p) p.destroy()
      Style.reduceMotion = false
    }

    function test_sharedServiceParityAndTransitions() {
      compare(card.mediaState, "playing")
      compare(barMedia.mediaState, "playing")
      verify(card.hasMedia)
      verify(findNamed(card, "mediaActive").visible)
      verify(!findNamed(card, "mediaIdle").visible)
      compare(findNamed(card, "mediaStateBadge").text, "Spotify · Playing")
      compare(findNamed(card, "mediaCardTitle").text, "Midnight Drift")
      compare(findNamed(card, "mediaCardArtist").text, "Kaito Nakamura")

      service.activePlayer.isPlaying = false
      compare(card.mediaState, "paused")
      compare(barMedia.mediaState, "paused")
      compare(findNamed(card, "mediaStateBadge").text, "Spotify · Paused")

      var p = service.activePlayer
      service.activePlayer = null
      p.destroy()
      compare(card.mediaState, "empty")
      compare(barMedia.mediaState, "empty")
      verify(!card.hasMedia)
      verify(findNamed(card, "mediaIdle").visible)
      verify(!findNamed(card, "mediaActive").visible)
      compare(card.controls().length, 0)
    }

    function test_unavailableState() {
      compare(unavailableCard.mediaState, "unavailable")
      verify(!unavailableCard.hasMedia)
      verify(findNamed(unavailableCard, "mediaIdle").visible)
    }

    function test_supportedActionsAndCapabilityGating() {
      var prev = findNamed(card, "mediaPrev")
      var playPause = findNamed(card, "mediaPlayPause")
      var next = findNamed(card, "mediaNext")

      mouseClick(prev)
      mouseClick(playPause)
      mouseClick(next)
      compare(service.actions, ["previous:mpris:shared:false", "playPause:mpris:shared:false", "next:mpris:shared:false"])

      service.activePlayer.canGoPrevious = false
      service.activePlayer.canGoNext = false
      verify(!prev.enabled)
      verify(!next.enabled)
      verify(playPause.enabled)
      compare(card.controls().length, 1)
      compare(card.controls()[0], playPause)
    }

    function test_missingArtworkAndLongMetadataStability() {
      var artBox = findNamed(card, "mediaArtwork")
      var placeholder = findNamed(card, "mediaArtPlaceholder")
      verify(placeholder.visible)
      verify(!findNamed(card, "mediaArtBackdrop").visible)
      var baseHeight = card.implicitHeight
      var baseArtW = artBox.width
      var baseArtH = artBox.height

      service.activePlayer.trackTitle = "A Very Long Symphony Track Name That Would Overflow Any Narrow Card Without Proper Elision"
      service.activePlayer.trackArtist = "An Equally Long Orchestra and Featured Ensemble Name That Must Elide Cleanly"
      compare(card.implicitHeight, baseHeight, "card height stays stable across long metadata")
      compare(artBox.width, baseArtW)
      compare(artBox.height, baseArtH)
      verify(findNamed(card, "mediaCardTitle").implicitWidth > findNamed(card, "mediaCardTitle").width)
    }

    function test_progressReadOnlyAndPollingScoped() {
      var pg = findNamed(card, "mediaProgressGroup")
      verify(pg.visible)
      compare(findNamed(card, "mediaElapsed").text, "1:15")
      compare(findNamed(card, "mediaDuration").text, "3:45")
      verify(Math.abs(card.progress - (75 / 225)) < 0.01)

      service.activePlayer.positionSupported = false
      card.syncProgress()
      verify(!pg.visible)

      service.activePlayer.positionSupported = true
      card.syncProgress()
      verify(pg.visible)

      card.panelOpen = false
      var before = service.activePlayer.positionRequests
      wait(1100)
      compare(service.activePlayer.positionRequests, before, "no position polling while panel is closed")
    }

    function test_narrowGeometryAndKeyboardActivation() {
      card.width = 250
      verify(findNamed(card, "mediaActive").width <= card.width)
      verify(findNamed(card, "mediaNext").x + findNamed(card, "mediaNext").width <= card.width)

      var playPause = findNamed(card, "mediaPlayPause")
      playPause.forceActiveFocus()
      verify(playPause.active)
      keyClick(Qt.Key_Space)
      compare(service.actions, ["playPause:mpris:shared:false"])
    }

    function test_indicatorsActiveOnlyAndActions() {
      compare(indicators.visible, false)
      compare(indicators.implicitWidth, 0)
      compare(indicators.controls().length, 0)

      indicatorsProvider.micInUse = true
      indicatorsProvider.recording = true
      indicatorsProvider.remoteActive = true
      indicatorsProvider.remotePeers = ["10.0.0.2"]
      indicatorsProvider.sudoGranted = true
      tryVerify(function() {
        var c = findNamed(indicators, "indicatorChip_mic")
        return c && c.visible && c.width > 0 && c.height > 0
      })
      wait(50)
      compare(indicators.visible, true)
      compare(indicators.activeCount, 4)
      compare(indicators.controls().length, 4)

      var micChip = findNamed(indicators, "indicatorChip_mic")
      var remoteChip = findNamed(indicators, "indicatorChip_remote")
      compare(remoteChip.accessibleName, "Remote session: 10.0.0.2")

      mouseClick(micChip)
      compare(indicatorsProvider.actions, ["mic"])
      tryVerify(function() {
        var oldMic = findNamed(indicators, "indicatorChip_mic")
        var rec = findNamed(indicators, "indicatorChip_recording")
        return (!oldMic || !oldMic.visible) && !!rec && rec.visible && rec.width > 0
      })
      wait(50)
      mouseClick(findNamed(indicators, "indicatorChip_recording"))
      compare(indicatorsProvider.actions, ["mic", "recording"])
      tryVerify(function() {
        var oldRec = findNamed(indicators, "indicatorChip_recording")
        var sudo = findNamed(indicators, "indicatorChip_sudo")
        return (!oldRec || !oldRec.visible) && !!sudo && sudo.visible && sudo.width > 0
      })
      wait(50)
      mouseClick(findNamed(indicators, "indicatorChip_sudo"))
      compare(indicatorsProvider.actions, ["mic", "recording", "sudo"])
      compare(indicators.activeCount, 1)
    }

    function test_contrastAndReducedMotion() {
      verify(Palette.contrast(theme.foreground, card.color) >= 4.5)
      verify(Palette.contrast(theme.secondaryText, card.color) >= 4.5)
      verify(Palette.contrast(card.stateAccentText, card.color) >= 4.5)
      verify(Palette.contrast(theme.accentForeground, theme.accent) >= 4.5)

      Style.reduceMotion = true
      compare(theme.colorChange, 0)
      compare(theme.fast, 0)
      compare(theme.widget, 0)
    }

    function test_playPauseContrastAcrossStatesAndThemes() {
      var origBg = Commons.Color.background
      var origBarBg = Commons.Color.bar.background
      var origBarText = Commons.Color.bar.text
      var origMuted = Commons.Color.muted
      var origAccent = Commons.Color.accent
      var origPopupsBg = Commons.Color.popups.background

      var palettes = [
        { name: "dark-bright-accent", bg: "#121212", barBg: "#121212", fg: "#f0f0f0", muted: "#8c8c8c", accent: "#59d85b", popups: "#181818" },
        { name: "light-accent", bg: "#f4f4f6", barBg: "#f4f4f6", fg: "#18181b", muted: "#64646e", accent: "#1d4ed8", popups: "#ffffff" }
      ]
      var artUrls = [
        "",
        "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
      ]

      var playPause = findNamed(card, "mediaPlayPause")
      var icon = findNamed(card, "mediaPlayPauseIcon")
      verify(!!playPause && !!icon)
      Style.reduceMotion = true

      for (var p = 0; p < palettes.length; p++) {
        var pal = palettes[p]
        Commons.Color.background = pal.bg
        Commons.Color.bar.background = pal.barBg
        Commons.Color.bar.text = pal.fg
        Commons.Color.muted = pal.muted
        Commons.Color.accent = pal.accent
        Commons.Color.popups.background = pal.popups

        for (var a = 0; a < artUrls.length; a++) {
          service.activePlayer.trackArtUrl = artUrls[a]
          if (artUrls[a] !== "") tryVerify(function() { return card.hasArt })
          else verify(!card.hasArt)

          for (var playingState = 0; playingState < 2; playingState++) {
            service.activePlayer.isPlaying = (playingState === 0)
            service.activePlayer.canTogglePlaying = true
            service.activePlayer.canPlay = true
            service.activePlayer.canPause = true

            // Rest
            card.forceActiveFocus()
            verify(Palette.contrast(icon.color, playPause.currentFill) >= 4.5, pal.name + " rest playing=" + service.activePlayer.isPlaying)
            verify(Palette.contrast(icon.color, playPause.backgroundColor) >= 4.5, pal.name + " bg rest playing=" + service.activePlayer.isPlaying)

            // Hovered
            mouseMove(playPause, playPause.width / 2, playPause.height / 2)
            verify(playPause.hovered)
            verify(Palette.contrast(icon.color, playPause.backgroundColor) >= 4.5, pal.name + " hover playing=" + service.activePlayer.isPlaying)

            // Pressed
            mousePress(playPause, playPause.width / 2, playPause.height / 2)
            verify(playPause.pressed)
            verify(Palette.contrast(icon.color, playPause.backgroundColor) >= 4.5, pal.name + " pressed playing=" + service.activePlayer.isPlaying)
            mouseRelease(playPause, playPause.width / 2, playPause.height / 2)
            mouseMove(card, 0, 0)

            // Keyboard focused
            playPause.forceActiveFocus()
            verify(playPause.active)
            verify(Palette.contrast(icon.color, playPause.backgroundColor) >= 4.5, pal.name + " focus playing=" + service.activePlayer.isPlaying)

            // Disabled
            service.activePlayer.canTogglePlaying = false
            service.activePlayer.canPlay = false
            service.activePlayer.canPause = false
            verify(!playPause.enabled)
            verify(Palette.contrast(icon.color, playPause.backgroundColor) >= 4.5, pal.name + " disabled playing=" + service.activePlayer.isPlaying)
          }
        }
      }

      Commons.Color.background = origBg
      Commons.Color.bar.background = origBarBg
      Commons.Color.bar.text = origBarText
      Commons.Color.muted = origMuted
      Commons.Color.accent = origAccent
      Commons.Color.popups.background = origPopupsBg
    }
  }
}
