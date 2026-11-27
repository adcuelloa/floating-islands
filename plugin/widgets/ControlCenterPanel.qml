pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui
import "../logic/ControlCenter.js" as Model

// The Control Center popover: Omarchy's KeyboardPanel, as the calendar uses
// it. It grows out of the entry button on that button's output, takes
// keyboard focus only while open, keeps to the screen edges, closes on
// Escape or an outside click, and hands over to another panel opening from
// the bar. Its content is built on first open.
KeyboardPanel {
  id: panel

  // Set by ControlCenterButton right after loading (a URL-loaded item cannot
  // take required properties).
  property var theme: null
  property var strings: null
  property var services: ({})
  property var links: []
  property var audioSink: null
  property var audioManager: null
  property string audioPanelId: ""
  property var wifi: null
  property var bluetooth: null
  property string wifiPanelId: ""
  property string bluetoothPanelId: ""
  property string powerPanelId: ""
  property var displays: null
  property string displaysPanelId: ""
  property var powerProfile: null
  property var brightness: null
  property var mediaService: null
  property var indicators: null
  // Opens a hosted widget's full panel (the bar's routing); the hand-over
  // closes this one.
  property var summon: null

  readonly property real s: theme ? theme.m.scale : 1

  centerOnBar: false
  margin: theme ? theme.m.sideMargin : 12
  gap: theme ? theme.m.panelGap : 8
  padding: Math.round(12 * s)
  borderSpec: panel.theme ? Commons.Border.flat(panel.theme.border, 1) : Commons.Border.none()
  // Adaptive dimensions: compact dashboard width, expanding smoothly when a
  // detail page requests more width/height (leftward for right-anchored bars).
  contentWidth: panel.fittedContentWidth(
    panel.loadedContent && panel.loadedContent.preferredWidth > 0
      ? panel.loadedContent.preferredWidth
      : Model.cardWidth(panel.screenW, s))
  contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
  focusTarget: panel.loadedContent

  Behavior on contentWidth {
    enabled: panel.open && panel.heightLive && panel.morph >= 1 && Commons.Style.duration(210) > 0
    NumberAnimation {
      duration: Commons.Style.duration(210)
      easing.type: Easing.Bezier
      easing.bezierCurve: Commons.Style.easeOut
    }
  }

  // Back to the first control on every open. Called by name: the content is
  // built from a Component, so its type is only known at run time.
  onOpenChanged: {
    var view = panel.loadedContent
    var name = "reset"
    if (open && view && typeof view[name] === "function") view[name]()
  }

  content: panel.theme && panel.strings ? panel.mainView : null

  readonly property Component mainView: Component {
    ControlCenterView {
      theme: panel.theme
      strings: panel.strings
      services: panel.services
      links: panel.links
      audioSink: panel.audioSink
      audioManager: panel.audioManager
      audioPanelId: panel.audioPanelId
      wifi: panel.wifi
      bluetooth: panel.bluetooth
      wifiPanelId: panel.wifiPanelId
      bluetoothPanelId: panel.bluetoothPanelId
      powerPanelId: panel.powerPanelId
      displays: panel.displays
      displaysPanelId: panel.displaysPanelId
      powerProfile: panel.powerProfile
      brightness: panel.brightness
      mediaService: panel.mediaService
      indicators: panel.indicators
      screenWidth: panel.screenW
      panelOpen: panel.open
      width: parent ? parent.width : implicitWidth
      onCloseRequested: panel.close()
      onPanelRequested: function(id) { if (typeof panel.summon === "function") panel.summon(id) }
      Component.onCompleted: reset()
    }
  }
}
