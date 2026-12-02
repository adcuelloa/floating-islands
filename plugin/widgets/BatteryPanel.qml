pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import qs.Ui
import "../logic/ControlCenter.js" as Model

// Direct Battery & Power popover opened from the independent bar battery
// widget. Uses Omarchy's KeyboardPanel so focus is scoped while open, Escape
// and outside clicks dismiss cleanly, and one-panel-at-a-time handover works
// seamlessly with Control Center, Calendar, Agents, and hosted widgets.
KeyboardPanel {
  id: panel

  // Set by BatteryButton right after loading (a URL-loaded item cannot take
  // required properties).
  property var theme: null
  property var strings: null
  property var powerProfile: null
  property string powerPanelId: ""
  property var summon: null

  readonly property real s: theme ? theme.m.scale : 1

  centerOnBar: false
  margin: theme ? theme.m.sideMargin : 12
  gap: theme ? theme.m.panelGap : 8
  padding: Math.round(12 * s)
  borderSpec: panel.theme ? Commons.Border.flat(panel.theme.border, 1) : Commons.Border.none()
  contentWidth: {
    const view = panel.loadedContent as BatteryPowerView
    return panel.fittedContentWidth(view && view.preferredWidth > 0
      ? view.preferredWidth
      : Model.cardWidth(panel.screenW, s))
  }
  contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
  focusTarget: panel.loadedContent

  onOpenChanged: {
    let view = panel.loadedContent
    let name = "reset"
    if (panel.open && view && typeof view[name] === "function") view[name]()
  }

  content: panel.theme && panel.strings ? panel.mainView : null

  readonly property Component mainView: Component {
    BatteryPowerView {
      theme: panel.theme
      strings: panel.strings
      provider: panel.powerProfile
      panelId: panel.powerPanelId
      screenWidth: panel.screenW
      width: parent ? parent.width : implicitWidth
      onCloseRequested: panel.close()
      onPanelRequested: function(id) { if (typeof panel.summon === "function") panel.summon(id) }
      Component.onCompleted: reset()
    }
  }
}
