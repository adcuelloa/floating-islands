pragma ComponentBehavior: Bound
import QtQuick
import "../logic/ControlCenter.js" as Model

// Standalone Battery & Power view for the independent bar battery widget.
// Reuses ControlCenterPowerPage directly so battery stats, power profiles, and
// native omarchy.power handover stay single-sourced with zero duplicated state.
FocusScope {
  id: root

  required property var theme
  required property var strings
  // adapters/PowerProfileAdapter.qml (or stub), or null.
  property var provider: null
  // Hosted native omarchy.power id when available, or "".
  property string panelId: ""
  property real screenWidth: 0
  property bool keyboardShown: false

  signal closeRequested()
  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property real mainWidth: screenWidth > 0 ? Model.cardWidth(screenWidth, s) : Math.round(340 * s)
  readonly property real preferredWidth: Math.round(Math.max(mainWidth, Math.min(Math.round(460 * s), powerPage.preferredWidth)))
  property var memory: ({})

  function pageGroups() {
    let pControls = powerPage.controls()
    let profileSegs = pControls.filter(function(c) { return c.objectName && c.objectName.indexOf("profile:") === 0 })
    let otherPower = pControls.filter(function(c) { return !c.objectName || c.objectName.indexOf("profile:") !== 0 })
    let out = []
    if (profileSegs.length) out.push([profileSegs])
    for (let i = 0; i < otherPower.length; i++) out.push([[otherPower[i]]])
    return out
  }

  function controls() {
    let out = []
    let groups = root.pageGroups()
    for (let g = 0; g < groups.length; g++)
      for (let r = 0; r < groups[g].length; r++) out = out.concat(groups[g][r])
    return out
  }

  function shapeOf(groups) {
    return groups.map(function(g) { return g.map(function(r) { return r.length }) })
  }

  function positionOf(groups, item) {
    for (let g = 0; g < groups.length; g++)
      for (let r = 0; r < groups[g].length; r++) {
        let c = groups[g][r].indexOf(item)
        if (c !== -1) return { group: g, row: r, col: c }
      }
    return null
  }

  function focusedControl() {
    let list = root.controls()
    for (let i = 0; i < list.length; i++) if (list[i].activeFocus) return list[i]
    return null
  }

  function move(direction) {
    let groups = root.pageGroups()
    let at = root.positionOf(groups, root.focusedControl())
    if (at) root.memory[at.group] = at
    let mem = {}
    for (let g = 0; g < groups.length; g++) mem[g] = root.memory[g]
    let lit = root.positionOf(groups, powerPage.selectedProfileControl())
    if (lit && !mem[lit.group]) mem[lit.group] = lit
    let next = Model.navigate(root.shapeOf(groups), at, direction, mem)
    if (!next) { root.forceActiveFocus(); return }
    groups[next.group][next.row][next.col].forceActiveFocus()
  }

  function first() {
    let selected = powerPage.selectedProfileControl()
    if (selected) { selected.forceActiveFocus(); return }
    let list = root.controls()
    if (list.length > 0) list[0].forceActiveFocus()
    else root.forceActiveFocus()
  }

  function reset() {
    root.keyboardShown = false
    root.memory = {}
    if (root.provider && typeof root.provider.refresh === "function") root.provider.refresh()
    root.first()
  }

  implicitWidth: Math.round(316 * s)
  implicitHeight: Math.ceil(powerPage.implicitHeight)
  focus: true
  Accessible.name: root.strings.t("controlCenter.batteryAndPower")

  Keys.onPressed: function(event) {
    let mirrored = LayoutMirroring.enabled
    if (event.key === Qt.Key_Escape) {
      root.closeRequested()
      event.accepted = true
      return
    }
    let direction = ""
    if (event.key === Qt.Key_Left) direction = mirrored ? "right" : "left"
    else if (event.key === Qt.Key_Right) direction = mirrored ? "left" : "right"
    else if (event.key === Qt.Key_Up) direction = "up"
    else if (event.key === Qt.Key_Down) direction = "down"
    if (direction === "") return
    root.keyboardShown = true
    root.move(direction)
    event.accepted = true
  }

  Shortcut {
    sequences: ["Tab"]
    enabled: root.activeFocus
    onActivated: { root.keyboardShown = true; root.move("tab") }
  }
  Shortcut {
    sequences: ["Backtab", "Shift+Tab"]
    enabled: root.activeFocus
    onActivated: { root.keyboardShown = true; root.move("backtab") }
    onActivatedAmbiguously: { root.keyboardShown = true; root.move("backtab") }
  }

  ControlCenterPowerPage {
    id: powerPage

    objectName: "batteryPowerPage"
    width: root.width
    theme: root.theme
    strings: root.strings
    provider: root.provider
    panelId: root.panelId
    keyboardShown: root.keyboardShown
    onPanelRequested: function(id) { root.panelRequested(id) }
  }
}
