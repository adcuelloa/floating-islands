pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../components"
import "../logic/Media.js" as Media
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette

// Samsung-inspired Now Playing module for the Control Center dashboard.
// Reuses Bar.qml's omarchy.media proxy (no separate MPRIS client or background
// polling), shows a compact idle strip when nothing is playing, and uses
// album artwork as a full-bleed visual anchor with a contrast-preserving scrim
// when available.
Rectangle {
  id: root

  required property var theme
  required property var strings
  // Omarchy's media service proxy (firstPartyServiceFor("omarchy.media")), or null.
  property var service: null
  // "expanded" (full artwork module) | "compact" (top-row split alongside Connectivity).
  property string variant: "expanded"
  readonly property bool isCompact: variant === "compact"
  property bool panelOpen: true
  property bool keyboardShown: false
  property real cardPadding: Math.round((isCompact ? 10 : 11) * theme.m.scale)

  readonly property real s: theme.m.scale
  readonly property var player: service ? service.activePlayer : null
  readonly property string mediaState: Media.state(service, player)
  readonly property var track: Media.describe(player)
  readonly property var art: Media.artwork(player)
  readonly property bool hasMedia: mediaState === "playing" || mediaState === "paused"
  readonly property bool playing: mediaState === "playing"
  readonly property bool hasArt: root.hasMedia && artImage.status === Image.Ready
  readonly property color stateAccentText: Palette.readable(theme.accent, theme.foreground, theme.cardGrounds)

  property real progress: -1
  property real positionSec: -1
  property real lengthSec: -1

  function syncProgress() {
    if (!root.hasMedia || !root.player) {
      root.progress = -1
      root.positionSec = -1
      root.lengthSec = -1
      return
    }
    var p = Media.progress(root.player)
    root.progress = p
    if (p >= 0) {
      root.positionSec = Math.max(0, Number(root.player.position) || 0)
      root.lengthSec = Math.max(0, Number(root.player.length) || 0)
    } else {
      root.positionSec = -1
      root.lengthSec = -1
    }
  }

  function act(action) {
    if (root.service && typeof root.service.runAction === "function")
      root.service.runAction(action, false, root.service.playerKey(root.player))
  }

  function controls() {
    if (!root.hasMedia) return []
    var out = []
    var candidates = [prevBtn, playPauseBtn, nextBtn]
    var i
    for (i = 0; i < candidates.length; i++) {
      if (candidates[i].visible && candidates[i].enabled) out.push(candidates[i])
    }
    return out
  }

  onPlayerChanged: syncProgress()
  onHasMediaChanged: syncProgress()
  onMediaStateChanged: syncProgress()
  Component.onCompleted: syncProgress()

  // Position is reported only on request; read once a second only while the
  // panel is open and something is playing.
  Timer {
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.visible && root.panelOpen && root.playing
    onTriggered: {
      if (root.player && typeof root.player.positionChanged === "function") root.player.positionChanged()
      root.syncProgress()
    }
  }

  implicitWidth: Math.round((isCompact ? 136 : 280) * s)
  implicitHeight: isCompact
    ? Math.ceil((hasMedia ? compactCol.implicitHeight : idleRow.implicitHeight) + 2 * root.cardPadding)
    : (root.hasMedia
      ? Math.ceil(activeCol.implicitHeight + 2 * root.cardPadding)
      : Math.ceil(idleRow.implicitHeight + 2 * Math.round(9 * s)))
  radius: Math.round(16 * s)
  clip: true
  color: root.playing ? Palette.mix(root.theme.surface, root.theme.accent, 0.08) : root.theme.surface
  border.width: root.playing ? 1 : 0
  border.color: root.playing ? Palette.mix(root.theme.border, root.theme.accent, 0.28) : "transparent"

  Behavior on color {
    enabled: root.theme.colorChange > 0
    ColorAnimation { duration: root.theme.colorChange }
  }

  Accessible.role: Accessible.Grouping
  Accessible.name: root.strings.t("media")
  Accessible.description: root.hasMedia
    ? (root.track.artist !== "" ? (root.track.title + " — " + root.track.artist) : root.track.title)
    : (root.mediaState === "unavailable" ? root.strings.t("controlCenter.unavailable") : root.strings.t("controlCenter.media.idle"))

  // Full-bleed artwork backdrop clipped to the rounded module shape, with a
  // directional contrast-preserving scrim so album art stays visible on the
  // right while text and transport controls remain legible.
  Item {
    id: artBackdrop

    objectName: "mediaArtBackdrop"
    anchors.fill: parent
    visible: root.hasArt

    Rectangle {
      id: artMask
      anchors.fill: parent
      radius: root.radius
      visible: false
      layer.enabled: true
    }

    Item {
      id: artSource
      anchors.fill: parent
      visible: false
      layer.enabled: true

      Image {
        id: artImage

        objectName: "mediaArtImage"
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        cache: true
        source: root.art.artUrl
      }

      // Horizontal directional scrim (stronger behind left-aligned metadata).
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: Palette.withAlpha(root.theme.card, 0.92) }
          GradientStop { position: 0.58; color: Palette.withAlpha(root.theme.card, 0.78) }
          GradientStop { position: 1.0; color: Palette.withAlpha(root.theme.card, 0.52) }
        }
      }

      // Subtle bottom scrim for progress bar, timestamps, and transport controls.
      Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.round(parent.height * 0.56)
        gradient: Gradient {
          GradientStop { position: 0.0; color: Palette.withAlpha(root.theme.card, 0.0) }
          GradientStop { position: 1.0; color: Palette.withAlpha(root.theme.card, 0.82) }
        }
      }
    }

    MultiEffect {
      anchors.fill: parent
      source: artSource
      maskEnabled: true
      maskSource: artMask
    }
  }

  // Compact idle / unavailable presentation.
  Row {
    id: idleRow

    objectName: "mediaIdle"
    visible: !root.hasMedia
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: root.cardPadding
    anchors.rightMargin: root.cardPadding
    spacing: Math.round(10 * root.s)

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Math.round(28 * root.s)
      height: Math.round(28 * root.s)
      radius: width / 2
      color: root.theme.raised

      StrokeIcon {
        anchors.centerIn: parent
        icon: Icons.music
        size: Math.round(14 * root.s)
        color: root.theme.secondaryText
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(0, parent.width - Math.round(28 * root.s) - parent.spacing)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.mediaState === "unavailable"
        ? root.strings.t("controlCenter.unavailable")
        : root.strings.t("controlCenter.media.idle")
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: Font.Medium
    }
  }

  // Expanded active playback / paused presentation.
  Column {
    id: activeCol

    objectName: "mediaActive"
    visible: root.hasMedia && !root.isCompact
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: root.cardPadding
    spacing: Math.round(10 * root.s)

    Row {
      width: parent.width
      spacing: Math.round(10 * root.s)

      Rectangle {
        id: artBox

        objectName: "mediaArtwork"
        visible: !root.hasArt
        width: Math.round(48 * root.s)
        height: Math.round(48 * root.s)
        radius: Math.round(11 * root.s)
        color: root.theme.raised
        border.width: 0
        border.color: "transparent"
        clip: true

        StrokeIcon {
          objectName: "mediaArtPlaceholder"
          anchors.centerIn: parent
          icon: Icons.music
          size: Math.round(20 * root.s)
          color: root.playing ? root.stateAccentText : root.theme.secondaryText
        }
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - (artBox.visible ? artBox.width + parent.spacing : 0))
        spacing: Math.round(2 * root.s)

        Text {
          objectName: "mediaStateBadge"
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: {
            var stateWord = root.strings.t(root.playing ? "controlCenter.media.playing" : "controlCenter.media.paused")
            return root.art.playerName !== "" ? (root.art.playerName + " · " + stateWord) : stateWord
          }
          color: root.playing ? root.stateAccentText : root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(10 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        Text {
          objectName: "mediaCardTitle"
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.track.title
          color: root.theme.foreground
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(13 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        Text {
          objectName: "mediaCardArtist"
          visible: root.track.artist !== ""
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.track.artist
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
        }
      }
    }

    // Read-only playback progress + timestamps when length/position are reported.
    Column {
      id: progressCol

      objectName: "mediaProgressGroup"
      visible: root.progress >= 0
      width: parent.width
      spacing: Math.round(4 * root.s)

      Rectangle {
        objectName: "mediaProgressTrack"
        width: parent.width
        height: Math.round(4 * root.s)
        radius: height / 2
        color: root.theme.track

        Rectangle {
          objectName: "mediaProgressFill"
          width: Math.max(root.progress > 0 ? parent.height : 0, Math.round(parent.width * Math.max(0, Math.min(1, root.progress))))
          height: parent.height
          radius: parent.radius
          color: root.playing ? root.theme.accent : root.theme.secondaryText
        }
      }

      Item {
        width: parent.width
        height: elapsedText.implicitHeight

        Text {
          id: elapsedText

          objectName: "mediaElapsed"
          anchors.left: parent.left
          textFormat: Text.PlainText
          text: Media.formatTime(root.positionSec)
          color: root.theme.secondaryText
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(10 * root.theme.fontScale)
        }

        Text {
          objectName: "mediaDuration"
          anchors.right: parent.right
          textFormat: Text.PlainText
          text: Media.formatTime(root.lengthSec)
          color: root.theme.secondaryText
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(10 * root.theme.fontScale)
        }
      }
    }

    // Transport controls: only supported actions routed through omarchy.media.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Math.round(10 * root.s)

      IslandButton {
        id: prevBtn

        objectName: "mediaPrev"
        theme: root.theme
        minimumWidth: Math.round(38 * root.s)
        implicitHeight: Math.round(32 * root.s)
        horizontalPadding: 0
        radius: Math.round(11 * root.s)
        restColor: root.theme.raised
        enabled: root.track.canPrevious
        opacity: enabled ? 1 : 0.38
        active: activeFocus && root.keyboardShown
        activeFocusOnTab: enabled
        accessibleName: root.strings.t("media.previous")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("previous") }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.act("previous")
            event.accepted = true
          }
        }

        StrokeIcon {
          icon: Icons.previous
          size: Math.round(16 * root.s)
          color: root.theme.foreground
        }
      }

      IslandButton {
        id: playPauseBtn

        readonly property color pausedFill: Palette.mix(root.theme.surface, root.theme.accent, 0.18)
        readonly property color baseFill: root.playing ? root.theme.accent : pausedFill
        readonly property color hoverFill: Palette.mix(baseFill, root.theme.foreground, 0.12)
        readonly property color pressFill: Palette.mix(baseFill, root.theme.foreground, 0.22)
        readonly property color currentFill: pressed || active ? pressFill : (hovered ? hoverFill : baseFill)

        objectName: "mediaPlayPause"
        theme: root.theme
        minimumWidth: Math.round(52 * root.s)
        implicitHeight: Math.round(32 * root.s)
        horizontalPadding: 0
        radius: Math.round(16 * root.s)
        restColor: baseFill
        hoverColor: hoverFill
        pressedColor: pressFill
        enabled: root.track.canPlayPause
        opacity: enabled ? 1 : 0.38
        active: activeFocus && root.keyboardShown
        activeFocusOnTab: enabled
        accessibleName: root.strings.t(root.playing ? "media.pause" : "media.play")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("playPause") }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.act("playPause")
            event.accepted = true
          }
        }

        StrokeIcon {
          objectName: "mediaPlayPauseIcon"
          icon: root.playing ? Icons.pause : Icons.play
          size: Math.round(16 * root.s)
          color: root.playing
            ? Palette.textOn(playPauseBtn.currentFill, root.theme.background, root.theme.foreground)
            : Palette.readable(root.theme.accent, root.theme.foreground, [playPauseBtn.currentFill])
        }
      }

      IslandButton {
        id: nextBtn

        objectName: "mediaNext"
        theme: root.theme
        minimumWidth: Math.round(38 * root.s)
        implicitHeight: Math.round(32 * root.s)
        horizontalPadding: 0
        radius: Math.round(11 * root.s)
        restColor: root.theme.raised
        enabled: root.track.canNext
        opacity: enabled ? 1 : 0.38
        active: activeFocus && root.keyboardShown
        activeFocusOnTab: enabled
        accessibleName: root.strings.t("media.next")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("next") }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.act("next")
            event.accepted = true
          }
        }

        StrokeIcon {
          icon: Icons.next
          size: Math.round(16 * root.s)
          color: root.theme.foreground
        }
      }
    }
  }

  // Compact top-row variant (occupies the former Battery slot alongside Connectivity).
  Column {
    id: compactCol

    objectName: "mediaCompact"
    visible: root.hasMedia && root.isCompact
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: root.cardPadding
    anchors.rightMargin: root.cardPadding
    spacing: Math.round(6 * root.s)

    Row {
      width: parent.width
      spacing: Math.round(6 * root.s)

      StrokeIcon {
        anchors.verticalCenter: parent.verticalCenter
        icon: Icons.music
        size: Math.round(14 * root.s)
        color: root.playing ? root.stateAccentText : root.theme.secondaryText
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - Math.round(14 * root.s) - parent.spacing)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.art.playerName !== "" ? root.art.playerName : root.strings.t("media")
        color: root.playing ? root.stateAccentText : root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
        font.weight: Font.Medium
      }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.track.title
      color: root.theme.foreground
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: Font.DemiBold
    }

    Text {
      visible: root.track.artist !== ""
      width: parent.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.track.artist
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
    }

    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Math.round(6 * root.s)

      IslandButton {
        theme: root.theme
        minimumWidth: Math.round(28 * root.s)
        implicitHeight: Math.round(26 * root.s)
        horizontalPadding: 0
        radius: Math.round(9 * root.s)
        restColor: root.theme.raised
        enabled: root.track.canPrevious
        opacity: enabled ? 1 : 0.38
        accessibleName: root.strings.t("media.previous")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("previous") }

        StrokeIcon {
          icon: Icons.previous
          size: Math.round(13 * root.s)
          color: root.theme.foreground
        }
      }

      IslandButton {
        theme: root.theme
        minimumWidth: Math.round(36 * root.s)
        implicitHeight: Math.round(26 * root.s)
        horizontalPadding: 0
        radius: Math.round(13 * root.s)
        restColor: root.playing ? root.theme.accent : Palette.mix(root.theme.surface, root.theme.accent, 0.18)
        enabled: root.track.canPlayPause
        opacity: enabled ? 1 : 0.38
        accessibleName: root.strings.t(root.playing ? "media.pause" : "media.play")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("playPause") }

        StrokeIcon {
          icon: root.playing ? Icons.pause : Icons.play
          size: Math.round(13 * root.s)
          color: root.playing ? root.theme.accentForeground : root.theme.foreground
        }
      }

      IslandButton {
        theme: root.theme
        minimumWidth: Math.round(28 * root.s)
        implicitHeight: Math.round(26 * root.s)
        horizontalPadding: 0
        radius: Math.round(9 * root.s)
        restColor: root.theme.raised
        enabled: root.track.canNext
        opacity: enabled ? 1 : 0.38
        accessibleName: root.strings.t("media.next")
        onClicked: function(button) { if (button === Qt.LeftButton) root.act("next") }

        StrokeIcon {
          icon: Icons.next
          size: Math.round(13 * root.s)
          color: root.theme.foreground
        }
      }
    }
  }
}
