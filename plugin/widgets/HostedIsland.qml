pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../logic/Hosted.js" as Hosted
import "../logic/Settings.js" as Settings

// Bar widgets this bar does not draw itself (network, power, a user's audio
// plugin, ...), each loaded from the shell's widget registry and given the
// public PluginBarApi facade, in one island on the right.
Island {
  id: root

  // [{ id, settings }] from logic/Settings.js hostedEntries().
  required property var entries
  required property var hosting
  required property var registry
  required property string screenName

  // Empty while no hosted widget takes up room. It stays `visible` either way:
  // widths here come from the widgets' effective visibility, so hiding the
  // island for being empty would keep it empty. It fades out instead, and the
  // surface leaves it out of the input mask and the layout.
  readonly property bool empty: implicitWidth <= paddingLeft + paddingRight + 2 * borderWidth + 0.5
  opacity: empty ? 0 : 1
  // As in the other islands: buttons sit buttonInset from the island's edge.
  // Spacing is managed per occupied slot. Collapsed widgets stay alive.
  paddingLeft: theme.m.buttonInset
  paddingRight: theme.m.buttonInset
  spacing: 0

  // One slot per configured widget, kept across configuration changes: each
  // shell.json change brings this model to the new order (logic/Hosted.js)
  // instead of rebuilding every widget.
  readonly property var settingsById: Hosted.settingsById(entries)
  // The entries in the order drawn: the dynamic indicators move next to the
  // anchored right edge while the leading placement would not fit (below).
  // Moving slots keeps every widget instance and its native monitoring.
  readonly property var placedEntries: dynamicIndicators && indicatorsTrailing ? Settings.indicatorsLast(entries) : entries
  onPlacedEntriesChanged: root.reconcile()
  Component.onCompleted: {
    root.reconcile()
    placementCheck.restart()
  }

  function reconcile() {
    var current = []
    for (var i = 0; i < slotModel.count; i++) current.push(slotModel.get(i).wid)
    var ops = Hosted.reconcile(current, Hosted.uniqueIds(root.placedEntries))
    for (var j = 0; j < ops.length; j++) {
      var op = ops[j]
      if (op.op === "remove") slotModel.remove(op.index)
      else if (op.op === "move") slotModel.move(op.from, op.to, 1)
      else slotModel.insert(op.index, { wid: op.id })
    }
    if (ops.length > 0) root.slotOrder++
  }
  // Bumped once a reconcile has reordered the slots: a slot's view of its
  // neighbours (itemAt, which does not notify) is read again then, not
  // only when its own index changes mid-reorder.
  property int slotOrder: 0

  // Each slot's state, for `floating-islands slots`.
  function describeSlots() {
    var out = []
    for (var i = 0; i < slots.count; i++) {
      var cell = slots.itemAt(i)
      out.push(cell ? cell.describe() : null)
    }
    return out
  }

  // A native control after the hosted widgets (the Control Center entry), or
  // nothing. It is not a hosted widget, so it takes no hotkey number.
  property Component control: null
  readonly property Item controlItem: controlLoader.item as Item
  // A native control at the end of the island (the independent Battery widget),
  // or nothing. Also unnumbered.
  property Component trailing: null
  readonly property Item trailingItem: trailingLoader.item as Item
  // Hosted widget ids whose ordinary bar button is replaced by a native
  // Floating Islands control while staying mounted for native panel handover.
  property var replacedIds: []
  // The Control Center's dynamic presentation of the native indicators: no
  // idle hover strip, so an idle indicator instance takes no room and no
  // hover; while one shows, a little extra space sets it apart, and its slot
  // grows and shrinks with a short animation. Off, the native presentation
  // (including the idle hover strip) is kept as is.
  property bool dynamicIndicators: false

  // The width the island may take on its output (BarSurface), or -1 when
  // unknown. The island is anchored by its right edge; past this width its
  // leading edge, where the dynamic indicators lead, would leave the output.
  property real availableWidth: -1
  // The dynamic indicators sit next to the Control Center instead of where
  // the configuration puts them only when, there, an active warning would
  // reach past `availableWidth` (off the output or over the workspaces).
  // Decided on where the warnings would be drawn in the configured order,
  // not on the island's whole width, so an explicit order whose warnings
  // already fit is kept even when a wide widget ahead of them does not. A
  // status slot of hysteresis keeps a width near the limit from flipping the
  // order; the configured placement returns once it fits again.
  property bool indicatorsTrailing: false
  readonly property string indicatorPlacement: dynamicIndicators ? (indicatorsTrailing ? "trailing" : "leading") : "native"

  // A slot delegate by index, untyped: the Repeater only knows it as an Item.
  function slotAt(index) {
    const value = slots.itemAt(index)
    return value ? value : null
  }

  function slotFor(wid) {
    for (let i = 0; i < slots.count; i++) {
      const value = root.slotAt(i)
      if (value && value.wid === wid) return value
    }
    return null
  }

  // How far from the island's right edge the first active indicator would
  // begin in the configured order (0 while none is active), from each
  // slot's settled content width.
  function indicatorReach(): real {
    const ids = Hosted.uniqueIds(root.entries)
    const m = root.theme.m
    let tail = 0
    let reach = 0
    let afterIndicator = false
    for (let k = ids.length - 1; k >= 0; k--) {
      const value = root.slotFor(ids[k])
      if (!value || value.contentWidth <= 0) continue
      const isIndicator = root.isIndicatorSlot(value)
      tail += value.contentWidth + m.itemGap + (isIndicator && !afterIndicator ? m.buttonInset : 0)
      afterIndicator = isIndicator
      if (isIndicator) reach = tail
    }
    return reach > 0 ? reach + root.paddingRight + root.borderWidth + controlSlot.width + trailingSlot.width : 0
  }

  function updatePlacement() {
    if (!root.dynamicIndicators || root.availableWidth < 0) {
      root.indicatorsTrailing = false
      return
    }
    const reach = root.indicatorReach()
    if (!root.indicatorsTrailing && reach > root.availableWidth) root.indicatorsTrailing = true
    else if (root.indicatorsTrailing && reach + root.theme.m.statusSlot <= root.availableWidth) root.indicatorsTrailing = false
  }
  onImplicitWidthChanged: placementCheck.restart()
  onAvailableWidthChanged: placementCheck.restart()
  onDynamicIndicatorsChanged: placementCheck.restart()
  // After the row has laid out, never from inside a width binding.
  Timer { id: placementCheck; interval: 0; onTriggered: root.updatePlacement() }

  // The width a hosted widget (every instance of it) adds when it is drawn,
  // whether or not it is now, for the layout to know what showing a hidden
  // one costs.
  function presentedWidth(id): real {
    let total = 0
    for (let i = 0; i < slots.count; i++) {
      const value = root.slotAt(i)
      if (!value || Hosted.moduleId(value.wid) !== id) continue
      const visual = value.visualItem
      if (visual && visual.visible && visual.implicitWidth > 0)
        total += Math.max(visual.implicitWidth, root.theme.m.statusSlot) + root.theme.m.itemGap
    }
    return total
  }

  // The island's settled width with exactly the widgets in `hidden` (module
  // ids) not drawn: each slot's natural content and the gaps the slots and
  // the native controls would then take, as the row lays them out once every
  // transition has ended. It reads no laid-out position, so a layout can ask
  // what a presentation would need before choosing it, and the answer does
  // not depend on a pending relayout.
  function settledWidth(hidden): real {
    const m = root.theme.m
    const off = Array.isArray(hidden) ? hidden : []
    const count = slots.count
    const content = []
    const indicator = []
    const dynamic = []
    for (let i = 0; i < count; i++) {
      const value = root.slotAt(i)
      let width = 0
      if (value && off.indexOf(Hosted.moduleId(value.wid)) === -1) {
        const visual = value.visualItem
        if (visual && visual.visible && visual.implicitWidth > 0) width = Math.max(visual.implicitWidth, m.statusSlot)
        else if (value.idleReveal === true) width = value.revealWidth
      }
      content.push(width)
      indicator.push(root.isIndicatorSlot(value))
      dynamic.push(!!value && value.dynamicIndicator === true)
    }
    let total = 0
    let before = false
    for (let i = 0; i < count; i++) {
      if (content[i] <= 0) continue
      let nextIndicator = false
      for (let k = i + 1; k < count; k++) {
        if (content[k] > 0) { nextIndicator = indicator[k]; break }
      }
      total += (before ? m.itemGap : 0) + content[i] + (dynamic[i] && !nextIndicator ? m.buttonInset : 0)
      before = true
    }
    if (controlSlot.shown) total += (before ? m.itemGap : 0) + root.controlItem.width
    if (trailingSlot.shown) total += (controlSlot.shown || before ? m.itemGap : 0) + trailingSlot.contentWidth
    return total + root.paddingLeft + root.paddingRight + 2 * root.borderWidth
  }

  // The hosted widget an item belongs to (its module id), or "".
  function moduleOf(item): string {
    for (let p = item; p; p = p.parent) {
      const value = p
      if (value.objectName === "hostedSlot" && typeof value.wid === "string") return Hosted.moduleId(value.wid)
      if (value === root) break
    }
    return ""
  }

  // The active native indicator buttons on this output, for `floating-islands
  // geometry`. Configured coverage says what is hosted; this says what is
  // drawn and where it takes the pointer, from the mapped geometry: the
  // native button as drawn (scaled while its slot opens) inside the slot's
  // clip, which bounds both painting and input, then cut to the window.
  // `complete` counts warnings drawn whole, settled and inside the window.
  function describeIndicators() {
    const win = root.Window.window
    const limit = win ? win.width : -1
    const out = { placement: root.indicatorPlacement, shown: 0, complete: 0, transitioning: 0, offscreen: 0, buttons: [] }
    for (let i = 0; i < slots.count; i++) {
      const value = root.slotAt(i)
      // Drawn warnings only: not the idle hover strip of a native widget.
      if (!root.isIndicatorSlot(value) || !value.shown) continue
      const geometry = value.geometry(limit)
      out.shown++
      if (geometry.transitioning) out.transitioning++
      if (geometry.offscreen) out.offscreen++
      if (!geometry.transitioning && !geometry.offscreen && geometry.natural > 0 && geometry.drawn.width + 0.5 >= geometry.natural) out.complete++
      out.buttons.push(geometry)
    }
    return out
  }

  // Whether a slot (Repeater delegate, typed only as Item) holds a native
  // indicator widget.
  function isIndicatorSlot(slot): bool {
    const value = slot
    return !!value && value.indicator === true
  }

  ListModel { id: slotModel }

  Repeater {
    id: slots

    model: slotModel

    // One hosted widget in a slot of the islands' button height, at least
    // statusSlot wide, with the islands' hover and pressed fills. The handlers
    // are passive: the widget's own MouseArea still takes every event.
    Item {
      id: cell

      required property int index
      required property string wid
      readonly property alias fill: fill
      readonly property Item visualItem: slot.visual
      readonly property bool replaced: Array.isArray(root.replacedIds) && root.replacedIds.indexOf(slot.moduleName) !== -1
      readonly property bool indicator: slot.moduleName === "omarchy.indicators"
        && !!(slot.registered && slot.registered.metadata && slot.registered.metadata.firstParty === true)
      readonly property bool shown: !replaced && slot.visual !== null && slot.visual.visible && slot.visual.implicitWidth > 0
      // Keep a narrow native hover strip inside the existing input region.
      readonly property bool idleReveal: indicator && !root.dynamicIndicators && !replaced && slot.visual !== null && slot.visual.visible
        && slot.visual.implicitWidth === 0 && slot.visual.implicitHeight > 0 && slot.settings.alwaysShow !== true
        && Settings.indicatorItems(slot.settings).some(function(id) { return id !== "RemoteSession" })
      readonly property real revealWidth: 2 * root.theme.m.buttonInset
      readonly property bool hasPrecedingVisible: {
        // itemAt() does not notify when a slot ahead of this one is created
        // later (slots inserted before it); the count does, and slotOrder
        // after a reorder.
        void root.slotOrder
        const count = slots.count
        for (let k = 0; k < Math.min(index, count); k++) {
          const prev = slots.itemAt(k)
          if (prev && prev.implicitWidth > 0) return true
        }
        return false
      }
      // Dynamic indicators are one native instance per indicator, each its
      // own status button. The last one shown stands a little apart from the
      // widgets that follow: no divider, just space.
      readonly property bool dynamicIndicator: root.dynamicIndicators && indicator
      readonly property bool nextVisibleIsIndicator: {
        void root.slotOrder
        for (let k = index + 1; k < slots.count; k++) {
          const next = slots.itemAt(k)
          if (next && next.implicitWidth > 0) return root.isIndicatorSlot(next)
        }
        return false
      }
      readonly property real gap: contentWidth > 0 && hasPrecedingVisible ? root.theme.m.itemGap : 0
      readonly property real trailingGap: dynamicIndicator && contentWidth > 0 && !nextVisibleIsIndicator
        ? root.theme.m.buttonInset : 0
      readonly property real contentWidth: shown ? Math.max(slot.visual.implicitWidth, root.theme.m.statusSlot)
        : (idleReveal ? revealWidth : 0)
      property var indicatorTooltipTarget: null
      // The slot's hover: its own blocking handler for a dynamic indicator,
      // else the passive one around the widget.
      readonly property bool pointerHovered: dynamicIndicator ? dynamicHover.hovered : hover.hovered
      readonly property point pointerScene: dynamicIndicator ? dynamicHover.point.scenePosition : hover.point.scenePosition

      // The installed 4.6 native reveal zone is above the buttons. It takes
      // hover while presses still reach the native button. Use the button's
      // registered hit box and native tooltip text when its hover is covered.
      // With dynamic indicators the slot's own hover handler blocks hover from
      // the native widget (see below), so the native tooltip is always shown
      // from here.
      function updateIndicatorTooltip() {
        const widget = slot.registeredItem
        const api = widget ? widget.bar : null
        if (!api) return
        let target = null
        if (cell.indicator && shown && cell.pointerHovered && !cell.pressWithdrawn && (cell.dynamicIndicator || !("centerSectionRevealHeld" in api))) {
          const point = cell.pointerScene
          const targets = api.clickTargets
          for (let k = 0; k < targets.length; k++) {
            const button = targets[k]
            if (!button || !button.visible || !button.enabled || button.concealed || !button.tooltipText) continue
            let ancestor = button.parent
            while (ancestor && ancestor !== widget) ancestor = ancestor.parent
            if (!ancestor) continue
            const local = button.mapFromItem(null, point.x, point.y)
            if (local.x >= 0 && local.x < button.width && local.y >= 0 && local.y < button.height) {
              target = button
              break
            }
          }
        }
        if (indicatorTooltipTarget === target) return
        if (indicatorTooltipTarget) api.hideTooltip(indicatorTooltipTarget)
        indicatorTooltipTarget = target
        if (target) api.showTooltip(target, target.tooltipText)
      }

      onContentWidthChanged: if (indicator && pointerHovered) indicatorTooltipSettle.restart()

      objectName: "hostedSlot"

      // ------------------------------------------------ held press safety
      //
      // A press stays with the item it began on (Qt's grab), and the native
      // MouseArea decides `clicked` from its own hover state, which only a
      // pointer move updates. So a button moved away under a stationary held
      // pointer (a neighbour grows, the layout compacts or re-orders) would
      // still run its action on release, wherever the pointer then is. While
      // a press is held its drawn box is checked each frame; once the box has
      // moved and no longer holds the pointer, the press is withdrawn: the
      // widget is disabled until the release, which makes Qt cancel its grab
      // (MouseArea.canceled, never clicked), and its tooltip and pressed fill
      // are cleared. The widget now under the pointer never had the press.
      // The layout itself is never held back. A pointer the user drags off
      // and back keeps the native semantics; only relocation withdraws.
      property bool pressWithdrawn: false
      property rect pressBox: Qt.rect(0, 0, 0, 0)

      function sceneBox(item: Item): rect {
        const a = item.mapToItem(null, 0, 0)
        const b = item.mapToItem(null, item.width, item.height)
        return Qt.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y))
      }

      // The widget as drawn: its mapped (scaled) box inside the slot's clip,
      // which also bounds where it takes the pointer.
      function drawnBox(): rect {
        const box = cell.sceneBox(contentBox)
        const visual = slot.visual
        if (!visual) return Qt.rect(box.x, box.y, 0, box.height)
        const button = cell.sceneBox(visual)
        const left = Math.max(box.x, button.x)
        const right = Math.min(box.x + box.width, button.x + button.width)
        const top = Math.max(box.y, button.y)
        const bottom = Math.min(box.y + box.height, button.y + button.height)
        return Qt.rect(left, top, Math.max(0, right - left), Math.max(0, bottom - top))
      }

      // The whole drawn rectangle: a move or resize on either axis (the
      // layout, the output's width, the bar's edge) counts.
      function checkPress() {
        if (!press.active || cell.pressWithdrawn) return
        const box = cell.drawnBox()
        const was = cell.pressBox
        if (Math.abs(box.x - was.x) <= 0.5 && Math.abs(box.y - was.y) <= 0.5
            && Math.abs(box.width - was.width) <= 0.5 && Math.abs(box.height - was.height) <= 0.5) return
        const p = press.point.scenePosition
        if (p.x >= box.x && p.x < box.x + box.width && p.y >= box.y && p.y < box.y + box.height) return
        cell.withdrawPress()
      }

      function withdrawPress() {
        cell.pressWithdrawn = true
        const widget = slot.registeredItem
        const api = widget ? widget.bar : null
        if (api) {
          const targets = api.clickTargets || []
          for (let k = 0; k < targets.length; k++) {
            let ancestor = targets[k] ? targets[k].parent : null
            while (ancestor && ancestor !== widget) ancestor = ancestor.parent
            if (ancestor) api.hideTooltip(targets[k])
          }
        }
        cell.updateIndicatorTooltip()
      }

      // While a press is held, every item whose geometry places the pressed
      // widget (it and each ancestor up to the window) reports its moves at
      // once: a relocation withdraws the press synchronously, as the layout
      // changes, so a release that arrives before the next frame is already
      // delivered to a disabled widget whose grab Qt has cancelled. The
      // frame check below stays for any transform no signal reports.
      readonly property var watchedSignals: ["xChanged", "yChanged", "widthChanged", "heightChanged", "scaleChanged"]
      property var pressWatch: []

      function watchPress(on: bool) {
        for (const item of cell.pressWatch) {
          for (const name of cell.watchedSignals) if (item && item[name]) item[name].disconnect(cell.checkPress)
        }
        cell.pressWatch = []
        if (!on) return
        const chain = []
        for (let p = slot.visual ? slot.visual : contentBox; p; p = p.parent) chain.push(p)
        for (const item of chain) {
          for (const name of cell.watchedSignals) if (item[name]) item[name].connect(cell.checkPress)
        }
        cell.pressWatch = chain
      }

      Connections {
        target: press
        function onActiveChanged() {
          cell.pressWithdrawn = false
          if (press.active) {
            cell.pressBox = cell.drawnBox()
            cell.watchPress(true)
          } else {
            cell.watchPress(false)
            if (cell.indicator) indicatorTooltipSettle.restart()
          }
        }
      }
      Component.onDestruction: cell.watchPress(false)

      FrameAnimation {
        running: press.active && !cell.pressWithdrawn
        onTriggered: cell.checkPress()
      }

      // This slot's active warning as drawn and as it takes the pointer, in
      // window coordinates (see describeIndicators).
      function geometry(limit: real): var {
        const visual = slot.visual
        const box = cell.drawnBox()
        const left = box.x
        const right = box.x + box.width
        const drawn = { x: left, width: box.width }
        const hitLeft = limit >= 0 ? Math.max(0, left) : left
        const hitRight = limit >= 0 ? Math.min(limit, right) : right
        const hit = { x: hitLeft, width: Math.max(0, hitRight - hitLeft) }
        return {
          id: cell.wid.indexOf("#") !== -1 ? cell.wid.slice(cell.wid.indexOf("#") + 1) : cell.wid,
          // The native button's own width (its MouseArea), unscaled.
          natural: visual ? visual.width : 0,
          drawn: drawn,
          hit: hit,
          scale: cell.contentScale,
          transitioning: cell.growDeficit > 0 || cell.shrinkExtra > 0,
          offscreen: hit.width + 0.5 < drawn.width || drawn.width <= 0,
          pressWithdrawn: cell.pressWithdrawn
        }
      }

      function describe() {
        return {
          id: slot.moduleName,
          key: cell.wid,
          registered: slot.registered !== null,
          live: slot.registered !== null && !!slot.registered.component,
          loader: slot.status,
          visible: cell.shown,
          replaced: cell.replaced,
          pressWithdrawn: cell.pressWithdrawn,
          idleReveal: cell.idleReveal,
          width: cell.contentWidth,
          drawnWidth: cell.width,
          loads: slot.loads
        }
      }

      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      // Never hidden: `shown` reads the widget's effective visibility, which a
      // hidden cell would force to false. An absent widget takes no width.
      // A dynamic indicator's slot opens and closes with a short transition;
      // every other slot follows its content at once. The island is anchored
      // by its right edge, so the slot grows and shrinks on its left and the
      // widgets to its right never move.
      //  - Opening from nothing (200 ms): the slot widens from zero while the
      //    native button is drawn whole, scaled to the width already open. The
      //    warning is drawn from the first frame and never clipped or drawn
      //    over a neighbour; its legibility and its hit box (which scales with
      //    it) grow with the transition, reaching full size at its end.
      //  - Closing (160 ms): the native button is already gone; only the
      //    emptied space shrinks.
      //  - Any other change, or an interrupted transition, continues from the
      //    drawn width without ever drawing the content smaller than the slot
      //    allows. With animations off, every change is immediate.
      readonly property real targetWidth: gap + contentWidth + trailingGap
      property real settledTarget: 0
      property real shrinkExtra: 0
      property real growDeficit: 0
      width: Math.max(0, targetWidth + shrinkExtra - growDeficit)
      implicitWidth: contentWidth
      height: root.theme.m.islandHeight - 2 * root.theme.m.buttonInset
      // The content width the slot currently has room for, and the scale that
      // fits the native button into it while opening.
      readonly property real drawnContent: Math.max(0, Math.min(contentWidth, width - gap - trailingGap))
      readonly property real contentScale: growDeficit > 0 && contentWidth > 0 ? drawnContent / contentWidth : 1

      Component.onCompleted: settledTarget = targetWidth
      onTargetWidthChanged: {
        const drawn = settledTarget + shrinkExtra - growDeficit
        settledTarget = targetWidth
        shrink.stop()
        grow.stop()
        const extra = drawn - targetWidth
        if (dynamicIndicator && root.theme.contract > 0 && extra > 0.5) {
          growDeficit = 0
          shrinkExtra = extra
          shrink.start()
        } else if (dynamicIndicator && root.theme.expand > 0 && extra < -0.5 && drawn < 0.5) {
          shrinkExtra = 0
          growDeficit = -extra
          grow.start()
        } else {
          shrinkExtra = 0
          growDeficit = 0
        }
      }

      NumberAnimation {
        id: shrink
        target: cell
        property: "shrinkExtra"
        to: 0
        duration: root.theme.contract
        easing.type: Easing.OutCubic
      }

      NumberAnimation {
        id: grow
        target: cell
        property: "growDeficit"
        to: 0
        duration: root.theme.expand
        easing.type: Easing.OutCubic
      }

      Item {
        id: contentBox

        // Against the slot's right edge; it equals gap whenever the slot is
        // not closing, and is never less than gap.
        x: cell.width - cell.trailingGap - cell.drawnContent
        width: cell.drawnContent
        height: parent.height
        clip: true

        Rectangle {
          id: fill

          anchors.fill: parent
          radius: root.theme.m.buttonRadius
          color: cell.pressWithdrawn ? "transparent"
            : (press.active ? root.theme.pressed : (cell.pointerHovered ? root.theme.hover : "transparent"))

          Behavior on color { ColorAnimation { duration: root.theme.fast; easing.type: Easing.OutCubic } }
        }


        // A Loader, as the stock bar uses: the registry's widget components can be
        // handed to a Loader but not instantiated from JavaScript in a plugin
        // (createObject on them fails in the live shell). So bar, moduleName and
        // settings are injected right after construction, as the stock bar does.
        Loader {
          id: slot

          readonly property string moduleName: Hosted.moduleId(cell.wid)
          readonly property var settings: root.settingsById[cell.wid] || ({})
          // Reading `widgets` (and the revision) keeps this following the registry
          // as plugins are enabled, disabled or reloaded.
          readonly property var registered: {
            var revision = root.registry ? root.registry.revision : 0
            var widgets = root.registry ? root.registry.widgets : null
            return widgets && widgets[moduleName] ? widgets[moduleName] : null
          }
          readonly property var widgetComponent: Hosted.componentFor(moduleName, registered, !!(root.registry && root.registry.widgets))

          // The item handed to the hosting registry, kept so it can be withdrawn
          // after the Loader has already let go of it.
          property var registeredItem: null
          property int loads: 0

          anchors.verticalCenter: parent.verticalCenter
          // A multi-indicator native widget keeps its fixed end at the slot's
          // edge; a single dynamic indicator is centred like any status button
          // (on a whole pixel, as a centring anchor would place it). Placed by
          // x rather than by swapping right and horizontalCenter anchors: when
          // the Control Center turns on after the slot exists, both anchors
          // are briefly set together, Qt sizes the Loader from them, and that
          // write drops the width binding below for good.
          x: cell.indicator && !cell.dynamicIndicator ? parent.width - width : Math.floor((parent.width - width) / 2)
          scale: cell.contentScale
          transformOrigin: Item.Center
          active: widgetComponent !== null
          sourceComponent: widgetComponent
          // Bar widgets are Items; anything else is not drawn.
          readonly property Item visual: item as Item

          // Visibility must not depend on width: the width reads the widget's
          // effective visibility, which a hidden Loader would force to false.
          visible: status === Loader.Ready
          // Disabled only between a withdrawn press and its release (above).
          enabled: !cell.pressWithdrawn
          // The 4.5 widget also has a HoverHandler on its root Item. Give
          // that root the strip's width. Newer widgets reach left of the
          // zero-width origin with their own out-of-bounds handler.
          width: cell.idleReveal && registeredItem && registeredItem.bar && ("centerSectionRevealHeld" in registeredItem.bar)
            ? cell.revealWidth : (visual && visual.visible ? visual.implicitWidth : 0)
          height: visual ? visual.implicitHeight : 0

          function withdraw() {
            if (!slot.registeredItem) return
            root.hosting.unregisterItem(slot.registeredItem)
            slot.registeredItem = null
          }

          function inject() {
            // Widgets declare these optionally, so they are set by name, as the
            // stock bar does, and only when the widget has them.
            var target = slot.item
            if (!target) return
            var values = {
              fixedEdge: "end",
              bar: root.hosting.facadeFor(slot.moduleName),
              moduleName: slot.moduleName,
              settings: slot.settings
            }
            // The native indicators build their inventory from `settings`
            // and probe their state once they have a `bar` (Sudo and Screen
            // recording wait for it). Settings first, so they probe the
            // configured indicators rather than the default inventory the
            // widget starts with. Other widgets get the stock bar's order.
            var order = slot.moduleName === "omarchy.indicators"
              ? ["fixedEdge", "moduleName", "settings", "bar"]
              : ["fixedEdge", "bar", "moduleName", "settings"]
            for (const name of order) if (name in target) target[name] = values[name]
          }

          onLoaded: {
            slot.loads++
            slot.withdraw()
            slot.inject()
            injectAgain.restart()
            slot.registeredItem = slot.item
            root.hosting.registerItem({ item: slot.item, moduleName: slot.moduleName, screenName: root.screenName })
          }
          // A slot whose entry was just removed sees its settings vanish
          // before the slot itself is destroyed; giving the widget empty
          // settings for that instant would only make it reconfigure (the
          // native indicators would rebuild and probe their default
          // inventory). Settings reach only configured slots.
          onSettingsChanged: if (cell.wid in root.settingsById) slot.inject()
          onItemChanged: if (!slot.item) slot.withdraw()
          Component.onDestruction: slot.withdraw()

          // Once more after the widget's own Component.onCompleted, as the stock
          // bar does with Qt.callLater; a child timer cannot outlive the slot,
          // where a queued call would run in a destroyed context.
          Timer { id: injectAgain; interval: 0; onTriggered: slot.inject() }
        }

        // Let the native reveal and the island's positioners settle before
        // resolving the button at the pointer.
        Timer {
          id: indicatorTooltipSettle
          interval: 32
          onTriggered: cell.updateIndicatorTooltip()
        }

        // On the slot, below the widget: here it observes hover without taking
        // it from the widget, whose tooltips depend on its own hover.
        HoverHandler {
          id: hover
          blocking: false
          onHoveredChanged: if (cell.indicator) indicatorTooltipSettle.restart()
          onPointChanged: if (cell.indicator && hovered) indicatorTooltipSettle.restart()
        }

        // Above the widget: observe presses before the widget handles them;
        // they always continue to the widget's own MouseArea. A dynamic
        // indicator's hover stops here: its native widget would otherwise
        // reveal inactive indicators on hover, or put an inactive glyph under
        // the pointer once its activity stops. This slot shows the hover, the
        // pointing hand and the native tooltip instead.
        Item {
          anchors.fill: parent
          z: 1

          HoverHandler {
            id: dynamicHover
            enabled: cell.dynamicIndicator
            blocking: true
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: indicatorTooltipSettle.restart()
            onPointChanged: if (hovered) indicatorTooltipSettle.restart()
          }

          PointHandler { id: press; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton }
        }
      }
    }
  }

  // The Control Center control, after the hosted widgets and before the
  // trailing control.
  Item {
    id: controlSlot

    readonly property bool shown: controlLoader.active && root.controlItem !== null && root.controlItem.visible && root.controlItem.width > 0
    readonly property bool hasPrecedingVisible: {
      for (let k = 0; k < slots.count; k++) {
        let prev = slots.itemAt(k)
        if (prev && prev.implicitWidth > 0) return true
      }
      return false
    }
    readonly property real gap: shown && hasPrecedingVisible ? root.theme.m.itemGap : 0

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: shown ? gap + root.controlItem.width : 0
    height: root.theme.m.islandHeight - 2 * root.theme.m.buttonInset

    Loader {
      id: controlLoader

      x: controlSlot.gap
      anchors.verticalCenter: parent.verticalCenter
      active: root.control !== null
      sourceComponent: root.control
    }
  }

  // Trailing native control slot (e.g. independent BatteryButton). Never hidden
  // itself so `shown` can read the loaded item's effective visibility cleanly;
  // an absent or hidden trailing control takes zero width and zero gap.
  Item {
    id: trailingSlot

    readonly property Item visual: trailingLoader.item as Item
    readonly property bool shown: trailingLoader.active && visual !== null && visual.visible && visual.implicitWidth > 0
    readonly property bool hasPrecedingVisible: controlSlot.shown || controlSlot.hasPrecedingVisible
    readonly property real gap: shown && hasPrecedingVisible ? root.theme.m.itemGap : 0
    readonly property real contentWidth: shown ? visual.implicitWidth : 0

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: shown ? (gap + contentWidth) : 0
    height: root.theme.m.islandHeight - 2 * root.theme.m.buttonInset

    Loader {
      id: trailingLoader

      x: trailingSlot.gap
      anchors.verticalCenter: parent.verticalCenter
      active: root.trailing !== null
      sourceComponent: root.trailing
    }
  }
}
