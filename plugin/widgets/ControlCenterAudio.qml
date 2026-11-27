import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../logic/ControlCenter.js" as Model

// The default output's volume and mute. Everything shown is read from the
// Pipewire node (`sink`, which follows the default device); a change asked
// here is written to the node and shows once the node reports it.
Column {
  id: root

  required property var theme
  required property var strings
  property var sink: null
  property bool hasPanel: false
  property int confirmTimeout: 3000
  property bool keyboardShown: false

  signal panelRequested()

  readonly property real s: theme.m.scale
  readonly property bool available: Model.outputAvailable(sink)
  readonly property real volume: available ? sink.audio.volume : 0
  readonly property bool muted: available ? sink.audio.muted === true : false
  property var pendingVolume: null
  property var pendingMute: null
  property bool failed: false
  readonly property bool pending: pendingVolume !== null || pendingMute !== null

  readonly property string statusText: !available ? strings.t("controlCenter.noOutput")
    : (failed ? strings.t("controlCenter.failed")
    : (muted ? strings.t("controlCenter.muted") : Model.percent(volume) + "%"))

  // The focusable controls, in order, for the view's arrow keys.
  function controls() {
    // From `available`, not activeFocusOnTab: Qt keeps that set on the item
    // holding focus when the device goes away.
    var out = root.available ? [muteButton, slider] : []
    if (moreButton.visible) out.push(moreButton)
    return out
  }

  function moreControl() {
    return moreButton
  }

  function setVolume(value) {
    if (!root.available) return
    var target = Model.clampVolume(value)
    root.failed = false
    root.sink.audio.volume = target
    if (Math.abs(root.volume - target) < 0.005) { root.pendingVolume = null; return }
    root.pendingVolume = target
    confirm.restart()
  }

  function toggleMute() {
    if (!root.available || root.pendingMute !== null) return
    var target = !root.muted
    root.failed = false
    root.sink.audio.muted = target
    if (root.muted === target) return
    root.pendingMute = target
    confirm.restart()
  }

  function settle() {
    if (root.pendingVolume !== null && Math.abs(root.volume - root.pendingVolume) < 0.005) root.pendingVolume = null
    if (root.pendingMute !== null && root.muted === root.pendingMute) root.pendingMute = null
    if (!root.pending) confirm.stop()
  }

  onVolumeChanged: { root.settle(); if (!root.pending) root.failed = false }
  onMutedChanged: { root.settle(); if (!root.pending) root.failed = false }
  // A new default device: nothing asked of the old one still applies.
  onSinkChanged: {
    root.pendingVolume = null
    root.pendingMute = null
    root.failed = false
    confirm.stop()
  }

  Timer {
    id: confirm
    interval: root.confirmTimeout
    onTriggered: if (root.pending) { root.pendingVolume = null; root.pendingMute = null; root.failed = true }
  }

  spacing: Math.round(6 * s)

  // Header row: output device name on the left, compact mute toggle +
  // percentage/status on the right above the full-width slider track.
  Item {
    width: parent.width
    height: Math.max(deviceLabel.implicitHeight, percentLabel.implicitHeight, muteButton.implicitHeight)

    Text {
      id: deviceLabel
      objectName: "audioDevice"
      anchors.left: parent.left
      anchors.right: muteButton.left
      anchors.rightMargin: Math.round(8 * root.s)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: Model.outputName(root.sink)
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
    }

    IslandButton {
      id: muteButton

      anchors.right: percentLabel.left
      anchors.rightMargin: Math.round(6 * root.s)
      anchors.verticalCenter: parent.verticalCenter
      theme: root.theme
      minimumWidth: Math.round(24 * root.s)
      implicitHeight: Math.round(24 * root.s)
      radius: Math.round(12 * root.s)
      horizontalPadding: 0
      restColor: root.theme.raised
      active: root.muted
      showFocus: activeFocus && root.keyboardShown
      enabled: root.available
      activeFocusOnTab: true
      opacity: root.available ? 1 : 0.55
      accessibleName: root.strings.t("controlCenter.mute")
      Accessible.role: Accessible.CheckBox
      Accessible.checkable: root.available
      Accessible.checked: root.muted
      onClicked: function(button) { if (button === Qt.LeftButton) root.toggleMute() }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.toggleMute()
          event.accepted = true
        }
      }

      StrokeIcon {
        icon: root.muted ? Icons.speakerMuted : Icons.speaker
        size: Math.round(14 * root.s)
        color: root.muted ? root.theme.accentForeground : (root.available ? root.theme.foreground : root.theme.muted)
      }
    }

    Text {
      id: percentLabel

      objectName: "audioStatus"
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: root.statusText
      // Ordinary text on the card: muted stays for the unavailable state only.
      color: root.failed ? root.theme.dangerText : (root.available ? root.theme.foreground : root.theme.muted)
      font.family: root.theme.monoFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
    }
  }

  // Full-width thick capsule slider with integrated speaker icon, matching
  // Brightness slider geometry.
  Item {
    id: levelRow

    objectName: "audioLevelRow"
    width: parent.width
    height: slider.implicitHeight

    ControlCenterSlider {
      id: slider

      width: parent.width
      theme: root.theme
      icon: root.muted ? Icons.speakerMuted : Icons.speaker
      value: root.pendingVolume !== null ? root.pendingVolume : root.volume
      mutedFill: root.muted
      enabled: root.available
      keyboardShown: root.keyboardShown
      accessibleName: root.strings.t("controlCenter.volume")
      valueText: root.statusText
      onMoved: function(value) { root.setVolume(value) }
    }
  }

  Rectangle {
    visible: root.hasPanel
    width: parent.width
    height: 1
    color: root.theme.border
  }

  IslandButton {
    id: moreButton

    objectName: "moreAudio"

    width: parent.width
    visible: root.hasPanel
    theme: root.theme
    restColor: "transparent"
    radius: Math.round(8 * root.s)
    horizontalPadding: Math.round(4 * root.s)
    contentSpacing: Math.round(8 * root.s)
    implicitHeight: Math.round(26 * root.s)
    active: activeFocus && root.keyboardShown
    activeFocusOnTab: true
    accessibleName: root.strings.t("controlCenter.moreAudio")
    onClicked: function(button) { if (button === Qt.LeftButton) root.panelRequested() }
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        root.panelRequested()
        event.accepted = true
      }
    }

    Text {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      width: moreButton.width - 2 * moreButton.horizontalPadding - Math.round(14 * root.s) - moreButton.contentSpacing
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.strings.t("controlCenter.moreAudio")
      color: root.theme.foreground
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: Font.Medium
    }

    StrokeIcon {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      icon: Icons.chevron
      size: Math.round(14 * root.s)
      color: root.theme.secondaryText
    }
  }
}
