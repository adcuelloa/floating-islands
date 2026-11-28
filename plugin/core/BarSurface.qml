pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import QtQuick
import "Identity.js" as Identity
import "../components"

// The bar on one output. Like the stock bar's surface it spans its whole
// screen, transparent, reserving only `exclusiveZone` along its edge: Omarchy's
// KeyboardPanel maps its anchor through this window and assumes it covers the
// screen. Only the islands (and their reach to the screen edge) take input;
// every other pixel passes clicks through to what is below. The islands and
// their layout are BarLayout's.
PanelWindow {
  id: surface

  required property var bar

  readonly property var theme: bar.theme
  readonly property var m: theme.m
  readonly property string edge: bar.position
  readonly property string screenName: layout.screenName

  color: "transparent"
  surfaceFormat.opaque: false

  WlrLayershell.namespace: Identity.layerNamespace
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  exclusionMode: bar.barHidden ? ExclusionMode.Ignore : ExclusionMode.Normal
  exclusiveZone: bar.barSize

  anchors {
    top: surface.edge === "top"
    bottom: surface.edge === "bottom"
    left: true
    right: true
  }

  implicitHeight: screen ? screen.height : bar.barSize

  // Hidden (`omarchy toggle bar`) parks the surface past its edge rather than
  // unmapping it, so showing it again is only a margin change.
  margins {
    top: surface.bar.barHidden && surface.edge === "top" ? -surface.implicitHeight : 0
    bottom: surface.bar.barHidden && surface.edge === "bottom" ? -surface.implicitHeight : 0
  }

  BarLayout {
    id: layout

    anchors.fill: parent
    bar: surface.bar
    screen: surface.screen
  }

  // `floating-islands toggleControlCenter` (logic/ControlCenter.js ipcToggle).
  function toggleControlCenter() { return layout.toggleControlCenter() }
  function toggleBattery() { return layout.toggleBattery() }
  function toggleCalendar() { layout.toggleCalendar() }

  // The shell's summon/hide of omarchy.clock (logic/Routes.js).
  readonly property bool calendarOpened: layout.calendarOpened
  function openCalendar() { return layout.openCalendar() }
  function closeCalendar() { layout.closeCalendar() }
  function refreshClock() { layout.refreshClock() }
  function toggleMedia() { return layout.toggleMedia() }

  // A hosted widget's tooltip, when its target is on this surface.
  TooltipBubble {
    id: tooltip

    readonly property var target: surface.bar.tooltipTarget
    // QsWindow.window is Quickshell's window interface, not the PanelWindow
    // object; like the stock bar's sameWindow(), match by screen.
    readonly property var targetWindow: target && target.QsWindow ? target.QsWindow.window : null
    readonly property bool here: !!targetWindow && !!targetWindow.screen && String(targetWindow.screen.name || "") === surface.screenName
    property point lastAnchorPoint: Qt.point(0, 0)

    function syncAnchor() {
      if (here && target) lastAnchorPoint = target.mapToItem(null, target.width / 2, 0)
    }
    onHereChanged: syncAnchor()
    onTargetChanged: syncAnchor()

    theme: surface.theme
    text: surface.bar.tooltipText
    shown: surface.bar.tooltipShown && here
    surfaceWidth: surface.width
    anchorPoint: here && target ? target.mapToItem(null, target.width / 2, 0) : lastAnchorPoint
    // The same distance from the islands as every panel.
    y: surface.edge === "bottom"
      ? layout.islandY - height - surface.m.panelGap
      : layout.islandY + surface.m.islandHeight + surface.m.panelGap
  }

  // ------------------------------------------------------------ input mask

  mask: Region {
    Region { item: layout.launcherHitArea }
    Region { item: layout.titleHitArea }
    Region { item: layout.clockHitArea }
    Region { item: layout.mediaHitArea }
    Region { item: layout.hostedHitArea }
  }

  // ------------------------------------------------------------ diagnostics

  // Per-slot state of the hosted island, for `floating-islands slots`.
  function describeSlots() { return layout.describeSlots() }

  function describe() {
    const out = layout.describe()
    out.exclusiveZone = surface.exclusiveZone
    return out
  }

  Component.onCompleted: surface.bar.registerSurface(surface)
  Component.onDestruction: surface.bar.unregisterSurface(surface)
}
