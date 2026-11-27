pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette

// Compact icon-only strip for active critical privacy/security indicators
// (microphone in use, screen recording, remote session, passwordless sudo).
// Appears only when at least one indicator is active; reserves 0 px when idle.
Item {
  id: root

  required property var theme
  required property var strings
  // adapters/IndicatorsAdapter.qml (or stub), or null.
  property var provider: null
  property bool keyboardShown: false

  readonly property real s: theme.m.scale
  readonly property bool micActive: !!provider && provider.micInUse === true
  readonly property bool recordingActive: !!provider && provider.recording === true
  readonly property bool remoteActive: !!provider && provider.remoteActive === true
  readonly property bool sudoActive: !!provider && provider.sudoGranted === true
  readonly property var remotePeers: provider && Array.isArray(provider.remotePeers) ? provider.remotePeers : []

  readonly property var items: {
    var list = []
    if (micActive) list.push({
      key: "mic",
      icon: Icons.mic,
      urgent: false,
      label: strings.t("controlCenter.indicator.mic")
    })
    if (recordingActive) list.push({
      key: "recording",
      icon: Icons.screenRecord,
      urgent: true,
      label: strings.t("controlCenter.indicator.recording")
    })
    if (remoteActive) list.push({
      key: "remote",
      icon: Icons.remoteSession,
      urgent: true,
      label: remotePeers.length > 0
        ? strings.t("controlCenter.indicator.remotePeers").arg(remotePeers.join(", "))
        : strings.t("controlCenter.indicator.remote")
    })
    if (sudoActive) list.push({
      key: "sudo",
      icon: Icons.sudoUnlocked,
      urgent: true,
      label: strings.t("controlCenter.indicator.sudo")
    })
    return list
  }

  function activateIndicator(key) {
    if (!root.provider) return
    if (key === "mic" && typeof root.provider.toggleMicMute === "function") root.provider.toggleMicMute()
    else if (key === "recording" && typeof root.provider.stopRecording === "function") root.provider.stopRecording()
    else if (key === "sudo" && typeof root.provider.disableSudo === "function") root.provider.disableSudo()
  }

  readonly property int activeCount: items.length
  property var hoveredChip: null
  property var focusedChip: null
  property bool tipShown: false
  readonly property var activeChip: (focusedChip && keyboardShown) ? focusedChip : (tipShown ? hoveredChip : null)
  readonly property string hoveredLabel: activeChip && activeChip.modelData ? activeChip.modelData.label : ""

  function clearTip() {
    tipDelay.stop()
    hoveredChip = null
    focusedChip = null
    tipShown = false
  }

  onVisibleChanged: if (!visible) clearTip()

  Timer {
    id: tipDelay
    interval: 400
    onTriggered: root.tipShown = root.hoveredChip !== null
  }

  function controls() {
    var out = []
    var i
    if (!visible) return out
    for (i = 0; i < chipRepeater.count; i++) {
      var chip = chipRepeater.itemAt(i)
      if (chip && chip.visible && chip.enabled && chip.activeFocusOnTab) out.push(chip)
    }
    return out
  }

  visible: activeCount > 0
  width: implicitWidth
  height: implicitHeight
  implicitWidth: visible ? chipRow.implicitWidth : 0
  implicitHeight: visible ? chipRow.implicitHeight : 0

  Accessible.role: Accessible.Grouping
  Accessible.name: items.map(function(it) { return it.label }).join(", ")

  Row {
    id: chipRow

    spacing: Math.round(6 * root.s)

    Repeater {
      id: chipRepeater

      model: root.items

      IslandButton {
        id: chip

        required property var modelData

        objectName: "indicatorChip_" + modelData.key
        theme: root.theme
        minimumWidth: Math.round(28 * root.s)
        implicitHeight: Math.round(28 * root.s)
        horizontalPadding: 0
        radius: Math.round(14 * root.s)
        restColor: modelData.urgent
          ? Palette.withAlpha(root.theme.dangerText, 0.16)
          : root.theme.accentSoft
        active: activeFocus && root.keyboardShown
        activeFocusOnTab: true
        accessibleName: modelData.label
        Accessible.description: modelData.label
        onClicked: function(button) {
          if (button === Qt.LeftButton) root.activateIndicator(chip.modelData.key)
        }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activateIndicator(chip.modelData.key)
            event.accepted = true
          }
        }
        onHoveredChanged: {
          if (hovered) {
            root.hoveredChip = chip
            if (!root.tipShown) tipDelay.restart()
          } else if (root.hoveredChip === chip) {
            root.hoveredChip = null
            if (!root.focusedChip || !root.keyboardShown) {
              tipDelay.stop()
              root.tipShown = false
            }
          }
        }
        onActiveFocusChanged: {
          if (activeFocus && root.keyboardShown) root.focusedChip = chip
          else if (root.focusedChip === chip) root.focusedChip = null
        }

        StrokeIcon {
          icon: chip.modelData.icon
          size: Math.round(14 * root.s)
          color: chip.modelData.urgent ? root.theme.dangerText : root.theme.accent
        }
      }
    }
  }

  // Lightweight inline tooltip anchored below the active chip, clamped to panel bounds.
  Rectangle {
    id: tip

    readonly property point triggerPoint: root.activeChip
      ? root.activeChip.mapToItem(root, root.activeChip.width / 2, root.activeChip.height)
      : Qt.point(root.width / 2, chipRow.height)
    readonly property real minX: -root.x + Math.round(2 * root.s)
    readonly property real maxX: Math.max(minX, root.width - width)

    objectName: "indicatorTooltip"
    visible: root.visible && root.activeChip !== null && root.hoveredLabel !== ""
    z: 10
    x: Math.max(minX, Math.min(maxX, Math.round(triggerPoint.x - width / 2)))
    y: Math.round(triggerPoint.y + 6 * root.s)
    width: Math.min(tipLabel.implicitWidth + 2 * Math.round(8 * root.s), Math.round(240 * root.s))
    height: tipLabel.implicitHeight + 2 * Math.round(4 * root.s)
    radius: Math.round(8 * root.s)
    color: root.theme.tooltipBackground
    border.width: 1
    border.color: root.theme.tooltipBorder

    Text {
      id: tipLabel

      anchors.centerIn: parent
      width: Math.min(implicitWidth, Math.round(224 * root.s))
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.hoveredLabel
      color: root.theme.tooltipText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
    }
  }
}
