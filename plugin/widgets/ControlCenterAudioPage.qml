pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette
import "../logic/ControlCenter.js" as Model

// Internal Audio detail page for the Control Center.
// Backed by AudioManager.qml (Pipewire + wpctl fallback for virtual sources):
// provides default output & input volume/mute, output & input device selection,
// per-application playback stream volume/mute, and native handover to
// omarchy.audio for advanced routing, DSP, or hardware-specific controls.
Column {
  id: root

  required property var theme
  required property var strings
  property var provider: null
  property string panelId: ""
  property bool keyboardShown: false

  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property real cardPadding: Math.round(12 * s)
  readonly property real preferredWidth: Math.round(352 * s)

  readonly property bool outputAvailable: !!provider && provider.outputAvailable === true
  readonly property real outputVolume: provider ? Number(provider.outputVolume || 0) : 0
  readonly property bool outputMuted: !!provider && provider.outputMuted === true
  readonly property string outputStatus: !outputAvailable ? strings.t("controlCenter.unavailable")
    : (outputMuted ? strings.t("controlCenter.muted") : Model.percent(outputVolume) + "%")

  readonly property bool inputAvailable: !!provider && provider.inputAvailable === true
  readonly property real inputVolume: provider ? Number(provider.inputVolume || 0) : 0
  readonly property bool inputMuted: !!provider && provider.inputMuted === true
  readonly property string inputStatus: !inputAvailable ? strings.t("controlCenter.unavailable")
    : (inputMuted ? strings.t("controlCenter.muted") : Model.percent(inputVolume) + "%")

  readonly property var sinks: provider && Array.isArray(provider.sinks) ? provider.sinks : []
  readonly property var sources: provider && Array.isArray(provider.sources) ? provider.sources : []
  readonly property var streams: provider && Array.isArray(provider.streams) ? provider.streams : []

  function controls() {
    var out = []
    var i
    if (outputMuteButton.enabled) out.push(outputMuteButton)
    if (outputSlider.enabled) out.push(outputSlider)
    for (i = 0; i < sinkRepeater.count; i++) {
      var sItem = sinkRepeater.itemAt(i)
      if (sItem && sItem.visible && sItem.enabled) out.push(sItem)
    }
    if (inputMuteButton.enabled) out.push(inputMuteButton)
    if (inputSlider.enabled) out.push(inputSlider)
    for (i = 0; i < sourceRepeater.count; i++) {
      var srcItem = sourceRepeater.itemAt(i)
      if (srcItem && srcItem.visible && srcItem.enabled) out.push(srcItem)
    }
    for (i = 0; i < streamRepeater.count; i++) {
      var st = streamRepeater.itemAt(i)
      if (st && st.visible) {
        if (st.muteBtn && st.muteBtn.enabled) out.push(st.muteBtn)
        if (st.volSlider && st.volSlider.enabled) out.push(st.volSlider)
      }
    }
    if (moreButton.visible && moreButton.enabled) out.push(moreButton)
    return out
  }

  component DeviceOption: IslandButton {
    id: opt

    required property var deviceData
    required property var iconGlyph
    required property string badgeText
    signal chosen()

    width: parent ? parent.width : 0
    theme: root.theme
    restColor: deviceData.selected ? root.theme.accentSoft : root.theme.raised
    radius: Math.round(10 * root.s)
    horizontalPadding: Math.round(10 * root.s)
    reachSide: 0
    contentSpacing: Math.round(8 * root.s)
    implicitHeight: Math.round(36 * root.s)
    active: activeFocus && root.keyboardShown
    activeFocusOnTab: enabled
    enabled: deviceData.available !== false
    opacity: enabled ? 1 : 0.45
    accessibleName: deviceData.label + (badgeText !== "" ? (" · " + badgeText) : "")
    onClicked: function(button) { if (button === Qt.LeftButton) opt.chosen() }
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        opt.chosen()
        event.accepted = true
      }
    }

    StrokeIcon {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      icon: opt.deviceData.selected ? Icons.check : opt.iconGlyph
      size: Math.round(14 * root.s)
      color: opt.deviceData.selected ? root.theme.accent : root.theme.secondaryText
    }

    Text {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      width: Math.max(0, opt.width - 2 * opt.horizontalPadding - Math.round(14 * root.s) - opt.contentSpacing * (opt.badgeText !== "" ? 2 : 1) - badgeLabel.implicitWidth)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: opt.deviceData.label
      color: root.theme.foreground
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: opt.deviceData.selected ? Font.DemiBold : Font.Medium
    }

    Text {
      id: badgeLabel
      visible: opt.badgeText !== ""
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      textFormat: Text.PlainText
      text: opt.badgeText
      color: opt.deviceData.selected ? root.theme.accent : root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
    }
  }

  spacing: Math.round(8 * s)

  // Output card: default sink volume, mute, and device selection.
  Rectangle {
    width: parent.width
    implicitHeight: outputCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: outputCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Item {
        width: parent.width
        height: Math.max(outputTitle.implicitHeight, outputMuteButton.implicitHeight, outputStatusLabel.implicitHeight)

        Text {
          id: outputTitle
          anchors.left: parent.left
          anchors.right: outputMuteButton.left
          anchors.rightMargin: Math.round(8 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.strings.t("controlCenter.audio.output")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        IslandButton {
          id: outputMuteButton
          objectName: "audioPageOutputMute"
          anchors.right: outputStatusLabel.left
          anchors.rightMargin: Math.round(6 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          theme: root.theme
          minimumWidth: Math.round(24 * root.s)
          implicitHeight: Math.round(24 * root.s)
          radius: Math.round(12 * root.s)
          horizontalPadding: 0
          restColor: root.theme.raised
          active: root.outputMuted
          showFocus: activeFocus && root.keyboardShown
          enabled: root.outputAvailable
          activeFocusOnTab: enabled
          opacity: enabled ? 1 : 0.45
          accessibleName: root.strings.t("controlCenter.mute")
          Accessible.role: Accessible.CheckBox
          Accessible.checkable: enabled
          Accessible.checked: root.outputMuted
          onClicked: function(button) { if (button === Qt.LeftButton && root.provider) root.provider.toggleOutputMute() }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              if (root.provider) root.provider.toggleOutputMute()
              event.accepted = true
            }
          }

          StrokeIcon {
            icon: root.outputMuted ? Icons.speakerMuted : Icons.speaker
            size: Math.round(14 * root.s)
            color: root.outputMuted ? root.theme.accentForeground : (root.outputAvailable ? root.theme.foreground : root.theme.muted)
          }
        }

        Text {
          id: outputStatusLabel
          objectName: "audioPageOutputStatus"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.outputStatus
          color: root.outputAvailable ? root.theme.foreground : root.theme.muted
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
        }
      }

      ControlCenterSlider {
        id: outputSlider
        objectName: "audioPageOutputSlider"
        width: parent.width
        theme: root.theme
        icon: root.outputMuted ? Icons.speakerMuted : Icons.speaker
        value: root.outputVolume
        mutedFill: root.outputMuted
        enabled: root.outputAvailable
        keyboardShown: root.keyboardShown
        accessibleName: root.strings.t("controlCenter.volume")
        valueText: root.outputStatus
        onMoved: function(value) { if (root.provider) root.provider.setOutputVolume(value) }
      }

      Text {
        objectName: "audioPageNoOutputs"
        visible: root.sinks.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.strings.t("controlCenter.audio.noOutputs")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
      }

      Column {
        width: parent.width
        spacing: Math.round(4 * root.s)
        visible: root.sinks.length > 0

        Repeater {
          id: sinkRepeater
          model: root.sinks

          DeviceOption {
            required property var modelData
            objectName: "audioOutputDevice_" + modelData.id
            deviceData: modelData
            iconGlyph: Icons.speaker
            badgeText: modelData.selected
              ? root.strings.t("controlCenter.audio.selected")
              : (modelData.available === false ? root.strings.t("controlCenter.unavailable") : "")
            onChosen: if (root.provider) root.provider.setDefaultSink(modelData.node)
          }
        }
      }
    }
  }

  // Input card: default source volume, independent mute, and device selection.
  Rectangle {
    width: parent.width
    implicitHeight: inputCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: inputCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Item {
        width: parent.width
        height: Math.max(inputTitle.implicitHeight, inputMuteButton.implicitHeight, inputStatusLabel.implicitHeight)

        Text {
          id: inputTitle
          anchors.left: parent.left
          anchors.right: inputMuteButton.left
          anchors.rightMargin: Math.round(8 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.strings.t("controlCenter.audio.input")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
          font.weight: Font.DemiBold
        }

        IslandButton {
          id: inputMuteButton
          objectName: "audioPageInputMute"
          anchors.right: inputStatusLabel.left
          anchors.rightMargin: Math.round(6 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          theme: root.theme
          minimumWidth: Math.round(24 * root.s)
          implicitHeight: Math.round(24 * root.s)
          radius: Math.round(12 * root.s)
          horizontalPadding: 0
          restColor: root.theme.raised
          active: root.inputMuted
          showFocus: activeFocus && root.keyboardShown
          enabled: root.inputAvailable
          activeFocusOnTab: enabled
          opacity: enabled ? 1 : 0.45
          accessibleName: root.strings.t("controlCenter.audio.muteInput")
          Accessible.role: Accessible.CheckBox
          Accessible.checkable: enabled
          Accessible.checked: root.inputMuted
          onClicked: function(button) { if (button === Qt.LeftButton && root.provider) root.provider.toggleInputMute() }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              if (root.provider) root.provider.toggleInputMute()
              event.accepted = true
            }
          }

          StrokeIcon {
            icon: root.inputMuted ? Icons.microphoneOff : Icons.microphone
            size: Math.round(14 * root.s)
            color: root.inputMuted ? root.theme.accentForeground : (root.inputAvailable ? root.theme.foreground : root.theme.muted)
          }
        }

        Text {
          id: inputStatusLabel
          objectName: "audioPageInputStatus"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.inputStatus
          color: root.inputAvailable ? root.theme.foreground : root.theme.muted
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
        }
      }

      ControlCenterSlider {
        id: inputSlider
        objectName: "audioPageInputSlider"
        width: parent.width
        theme: root.theme
        icon: root.inputMuted ? Icons.microphoneOff : Icons.microphone
        value: root.inputVolume
        mutedFill: root.inputMuted
        enabled: root.inputAvailable
        keyboardShown: root.keyboardShown
        accessibleName: root.strings.t("controlCenter.audio.inputVolume")
        valueText: root.inputStatus
        onMoved: function(value) { if (root.provider) root.provider.setInputVolume(value) }
      }

      Text {
        objectName: "audioPageNoInputs"
        visible: root.sources.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.strings.t("controlCenter.audio.noInputs")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
      }

      Column {
        width: parent.width
        spacing: Math.round(4 * root.s)
        visible: root.sources.length > 0

        Repeater {
          id: sourceRepeater
          model: root.sources

          DeviceOption {
            required property var modelData
            objectName: "audioInputDevice_" + modelData.id
            deviceData: modelData
            iconGlyph: Icons.microphone
            badgeText: {
              if (modelData.selected) return root.strings.t("controlCenter.audio.selected")
              if (modelData.virtual) return root.strings.t("controlCenter.audio.virtual")
              if (modelData.available === false) return root.strings.t("controlCenter.unavailable")
              return ""
            }
            onChosen: if (root.provider) root.provider.setDefaultSource(modelData.node)
          }
        }
      }
    }
  }

  // Per-application playback streams card.
  Rectangle {
    width: parent.width
    implicitHeight: appsCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: appsCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.strings.t("controlCenter.audio.apps")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(11 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }

      Text {
        objectName: "audioPageNoApps"
        visible: root.streams.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.strings.t("controlCenter.audio.noApps")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
      }

      Repeater {
        id: streamRepeater
        model: root.streams

        Column {
          id: streamRow

          required property var modelData
          readonly property alias muteBtn: streamMute
          readonly property alias volSlider: streamSlider
          readonly property string streamStatus: modelData.muted
            ? root.strings.t("controlCenter.muted")
            : Model.percent(modelData.volume) + "%"

          width: appsCol.width
          spacing: Math.round(4 * root.s)

          Item {
            width: parent.width
            height: Math.max(streamName.implicitHeight, streamMute.implicitHeight, streamPct.implicitHeight)

            Text {
              id: streamName
              anchors.left: parent.left
              anchors.right: streamMute.left
              anchors.rightMargin: Math.round(8 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: streamRow.modelData.label
              color: root.theme.foreground
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(12 * root.theme.fontScale)
              font.weight: Font.Medium
            }

            IslandButton {
              id: streamMute
              objectName: "audioStreamMute_" + streamRow.modelData.id
              anchors.right: streamPct.left
              anchors.rightMargin: Math.round(6 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              theme: root.theme
              minimumWidth: Math.round(22 * root.s)
              implicitHeight: Math.round(22 * root.s)
              radius: Math.round(11 * root.s)
              horizontalPadding: 0
              restColor: root.theme.raised
              active: streamRow.modelData.muted
              showFocus: activeFocus && root.keyboardShown
              enabled: streamRow.modelData.available !== false
              activeFocusOnTab: enabled
              accessibleName: streamRow.modelData.label + " · " + root.strings.t("controlCenter.mute")
              Accessible.role: Accessible.CheckBox
              Accessible.checkable: enabled
              Accessible.checked: streamRow.modelData.muted
              onClicked: function(button) { if (button === Qt.LeftButton && root.provider) root.provider.toggleStreamMute(streamRow.modelData.node) }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  if (root.provider) root.provider.toggleStreamMute(streamRow.modelData.node)
                  event.accepted = true
                }
              }

              StrokeIcon {
                icon: streamRow.modelData.muted ? Icons.speakerMuted : Icons.speaker
                size: Math.round(13 * root.s)
                color: streamRow.modelData.muted ? root.theme.accentForeground : root.theme.foreground
              }
            }

            Text {
              id: streamPct
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: streamRow.streamStatus
              color: root.theme.secondaryText
              font.family: root.theme.monoFamily
              font.pixelSize: Math.round(11 * root.theme.fontScale)
            }
          }

          ControlCenterSlider {
            id: streamSlider
            objectName: "audioStreamSlider_" + streamRow.modelData.id
            width: parent.width
            theme: root.theme
            icon: streamRow.modelData.muted ? Icons.speakerMuted : Icons.speaker
            value: streamRow.modelData.volume
            mutedFill: streamRow.modelData.muted
            enabled: streamRow.modelData.available !== false
            keyboardShown: root.keyboardShown
            accessibleName: streamRow.modelData.label
            valueText: streamRow.streamStatus
            onMoved: function(value) { if (root.provider) root.provider.setStreamVolume(streamRow.modelData.node, value) }
          }
        }
      }
    }
  }

  // Native handover to omarchy.audio for DSP, advanced routing, and hardware controls.
  IslandButton {
    id: moreButton

    objectName: "audioOpenPanel"
    visible: root.panelId !== ""
    width: parent.width
    theme: root.theme
    restColor: root.theme.surface
    radius: Math.round(16 * root.s)
    horizontalPadding: root.cardPadding
    contentSpacing: Math.round(10 * root.s)
    implicitHeight: Math.round(38 * root.s)
    active: activeFocus && root.keyboardShown
    activeFocusOnTab: visible
    accessibleName: root.strings.t("controlCenter.audio.openPanel")
    onClicked: function(button) { if (button === Qt.LeftButton) root.panelRequested(root.panelId) }
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        root.panelRequested(root.panelId)
        event.accepted = true
      }
    }

    Text {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      width: Math.max(0, moreButton.width - 2 * moreButton.horizontalPadding - Math.round(16 * root.s) - moreButton.contentSpacing)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.strings.t("controlCenter.audio.openPanel")
      color: root.theme.foreground
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(12 * root.theme.fontScale)
      font.weight: Font.Medium
    }

    StrokeIcon {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      icon: Icons.chevron
      size: Math.round(15 * root.s)
      color: root.theme.secondaryText
    }
  }
}
