import QtQuick
import "../components"
import "../logic/ControlCenter.js" as Model

// A thick, accessible horizontal 0-1 capsule slider inspired by One UI and
// macOS desktop controls. It shows `value` (set from outside, never kept here)
// and emits moved() with the value asked for: pointer drag or click, Left/Right
// by a step, Page keys by two, Home and End to the ends. Optionally hosts an
// integrated icon inside the left end of the capsule.
Item {
  id: root

  required property var theme
  property real value: 0
  property bool keyboardShown: false
  property string accessibleName: ""
  property string valueText: ""
  // Optional stroke icon (from theme/Icons.js) rendered inside the left end
  // of the thick capsule track.
  property var icon: null
  // Dim the active fill (e.g. while audio is muted) without disabling drag.
  property bool mutedFill: false

  signal moved(real value)

  readonly property real s: theme.m.scale
  readonly property real shown: Model.clampVolume(value)
  readonly property real focusPad: Math.round(2 * s)
  readonly property real trackHeight: Math.round(32 * s)

  function ask(v) { if (root.enabled) root.moved(Model.clampVolume(v)) }

  implicitHeight: trackHeight + 2 * focusPad
  // Disabled (no device), Qt drops its focus and skips it on Tab.
  activeFocusOnTab: true
  opacity: root.enabled ? 1 : 0.55

  Accessible.role: Accessible.Slider
  Accessible.name: root.accessibleName
  Accessible.description: root.valueText
  Accessible.onIncreaseAction: root.ask(root.shown + Model.VOLUME_STEP)
  Accessible.onDecreaseAction: root.ask(root.shown - Model.VOLUME_STEP)

  Keys.onPressed: function(event) {
    var mirrored = LayoutMirroring.enabled
    var step = Model.VOLUME_STEP
    var delta = 0
    if (event.key === Qt.Key_Right) delta = mirrored ? -step : step
    else if (event.key === Qt.Key_Left) delta = mirrored ? step : -step
    else if (event.key === Qt.Key_PageUp) delta = 2 * step
    else if (event.key === Qt.Key_PageDown) delta = -2 * step
    else if (event.key === Qt.Key_Home) { root.ask(0); event.accepted = true; return }
    else if (event.key === Qt.Key_End) { root.ask(1); event.accepted = true; return }
    if (delta === 0) return
    root.ask(root.shown + delta)
    event.accepted = true
  }

  // Outer keyboard focus halo around the thick capsule track; fits cleanly
  // within root.height so it is never clipped.
  Rectangle {
    objectName: "sliderFocusRing"
    anchors.centerIn: track
    width: track.width + 2 * root.focusPad
    height: track.height + 2 * root.focusPad
    radius: height / 2
    color: "transparent"
    border.width: Math.max(1, Math.round(2 * root.s))
    border.color: root.theme.accent
    visible: root.activeFocus && root.keyboardShown
  }

  Rectangle {
    id: track

    x: root.focusPad
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, parent.width - 2 * root.focusPad)
    height: root.trackHeight
    radius: height / 2
    color: root.theme.raised
    border.width: 0

    // Thick capsule fill growing from the left edge. Empty at 0 % so zero
    // is visually distinct; at >0 %, minimum width equals trackHeight so the
    // rounded cap stays intact.
    Rectangle {
      id: fill

      width: (!root.enabled || root.shown <= 0.005)
        ? 0
        : Math.min(parent.width, Math.max(parent.height, Math.round(parent.width * root.shown)))
      height: parent.height
      radius: parent.radius
      color: root.mutedFill ? root.theme.track : root.theme.accent

      Behavior on color { ColorAnimation { duration: root.theme.fast; easing.type: Easing.OutCubic } }
    }

    // Integrated icon inside the left circular end of the capsule; stays
    // legible on the neutral track at 0 % and on the accent fill above 0 %.
    StrokeIcon {
      visible: root.icon !== null && root.icon !== undefined
      anchors.left: parent.left
      anchors.leftMargin: Math.round((parent.height - size) / 2)
      anchors.verticalCenter: parent.verticalCenter
      icon: root.icon ? root.icon : ({ stroke: "" })
      size: Math.round(17 * root.s)
      color: !root.enabled ? root.theme.muted
        : (fill.width === 0 || root.mutedFill ? root.theme.foreground : root.theme.accentForeground)
    }
  }

  MouseArea {
    anchors.fill: parent
    enabled: root.enabled
    cursorShape: Qt.PointingHandCursor
    preventStealing: true
    function at(mx) {
      var usable = track.width
      return usable > 0 ? (mx - track.x) / usable : 0
    }
    onPressed: function(mouse) { root.ask(at(mouse.x)) }
    onPositionChanged: function(mouse) { if (pressed) root.ask(at(mouse.x)) }
  }
}
