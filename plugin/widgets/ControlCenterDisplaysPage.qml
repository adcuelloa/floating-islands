pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../theme/Icons.js" as Icons
import "../theme/Palette.js" as Palette
import "../logic/Displays.mjs" as Displays

// Editable Native Displays experience for the Control Center (CC7.2).
//
// - Preserves CC7.1 proportional spatial canvas, theme tokens, reduced motion,
//   and accessibility while adding interactive draft editing:
//   * Resolution, refresh rate, scale presets + active non-preset scales +
//     strictly validated Custom scale input with logical resolution preview
//   * Rotation (0/90/180/270) and spatial arrangement (drag-and-snap + keyboard)
//   * Non-transactional per-display brightness & global Desktop Text Size
//   * Safe Apply -> 15s independent watchdog Confirmation (Keep / Revert)
// - Retains native `omarchy.monitor` handover for Mirror/Extend and internal-
//   display disable until full parity is verified.
Column {
  id: root

  required property var theme
  required property var strings
  // adapters/DisplaysAdapter.qml or a test stub with the same shape; null
  // renders the unavailable state cleanly.
  property var provider: null
  // Hosted native monitor panel ID ("omarchy.monitor") for retained fallback.
  property string panelId: ""
  property bool keyboardShown: false

  signal panelRequested(string id)

  readonly property real s: theme.m.scale
  readonly property real cardPadding: Math.round(12 * s)
  readonly property real preferredWidth: Math.round(396 * s)

  readonly property string builtInLabel: strings.t("controlCenter.displays.builtIn")
  readonly property var appliedRawDisplays: provider && provider.displays ? provider.displays : []
  readonly property var appliedSnapshot: Displays.buildSnapshot(appliedRawDisplays, builtInLabel)

  // In-memory draft copy; null means clean (follows appliedSnapshot).
  property var draftRawDisplays: null
  readonly property var workingRawDisplays: draftRawDisplays !== null ? draftRawDisplays : appliedRawDisplays
  readonly property var snapshot: Displays.buildSnapshot(workingRawDisplays, builtInLabel)

  readonly property bool serviceAvailable: !!provider && provider.available === true
  readonly property bool hasDisplays: serviceAvailable && snapshot.displays.length > 0
  readonly property bool hasEnabledDisplays: hasDisplays && snapshot.enabledDisplays.length > 0

  readonly property bool hasDraftChanges: draftRawDisplays !== null
    && Displays.draftHasChanges(appliedSnapshot.displays, snapshot.displays)
  readonly property var draftValidation: Displays.validateDraft(snapshot, appliedSnapshot)
  readonly property bool dockedScaleConflict: Displays.hasDockedInternalScaleConflict(appliedSnapshot, snapshot)
  readonly property bool layoutEditable: hasEnabledDisplays && !snapshot.mirrored && snapshot.layoutRects.length > 1

  readonly property string txState: provider && provider.txState ? String(provider.txState) : "idle"
  readonly property bool txReconciling: !!provider && provider.txReconciling === true
  readonly property bool txActive: !!provider && provider.txActive === true
  readonly property int txCountdown: provider && provider.txCountdown !== undefined ? Number(provider.txCountdown) : 0
  readonly property string txError: provider && provider.txError ? String(provider.txError) : ""
  readonly property bool txPendingConfirm: txState === "pendingConfirm"
  readonly property bool txBusy: txState === "applying" || txState === "confirming" || txState === "reverting"
  readonly property bool editsLocked: txPendingConfirm || txBusy || txReconciling || txActive || txState === "unknown"

  readonly property color accentHover: Palette.mix(theme.accent, theme.foreground, 0.14)
  readonly property color accentPressed: Palette.mix(theme.accent, theme.foreground, 0.24)

  readonly property int textSizePx: provider && provider.textSizePx > 0 ? Number(provider.textSizePx) : 12

  readonly property string displayMode: Displays.displayModeOf(snapshot)
  property string selectedName: ""
  property bool customScaleOpen: false
  property string customScaleInputText: ""
  property bool moreOptionsOpen: false
  property int _txSeq: 0

  // Transient recoverable error dismissal (critical/unknown errors persist).
  property int errorDismissMs: 6000
  property bool txErrorDismissed: false
  readonly property bool txErrorCritical: txState === "unknown" || txActive
  readonly property bool txErrorVisible: (txState === "failed" || txState === "unknown")
    && txError !== ""
    && (txErrorCritical || !txErrorDismissed)

  // Contextual draft-only rotation menu (right-click tile or press R).
  property string rotateMenuName: ""
  property int rotateMenuIndex: 0
  property real rotateMenuX: 0
  property real rotateMenuY: 0
  readonly property bool rotateMenuOpen: rotateMenuName !== ""

  function syncTxErrorFeedback() {
    if (root.txErrorCritical) {
      txErrorTimer.stop()
      root.txErrorDismissed = false
      return
    }
    if (root.txState === "failed" && root.txError !== "") {
      root.txErrorDismissed = false
      txErrorTimer.restart()
    } else {
      txErrorTimer.stop()
      root.txErrorDismissed = false
    }
  }

  function dismissTxError() {
    if (root.txErrorCritical) return false
    txErrorTimer.stop()
    root.txErrorDismissed = true
    return true
  }

  function displayByName(name) {
    let list = root.snapshot.displays
    for (let i = 0; i < list.length; i++) {
      if (list[i].name === name) return list[i]
    }
    return null
  }

  function openRotateMenu(name, anchorItem, localX, localY) {
    if (root.editsLocked || !name) return false
    let d = root.displayByName(name)
    if (!d || !d.enabled) return false
    root.selectDisplay(name)
    let pt = anchorItem ? anchorItem.mapToItem(arrangementCanvas, localX, localY) : ({ x: arrangementCanvas.width / 2, y: arrangementCanvas.height / 2 })
    root.rotateMenuName = name
    root.rotateMenuIndex = Math.max(0, Math.min(3, Math.round((Number(d.rotation) || 0) / 90) % 4))
    root.rotateMenuX = pt.x
    root.rotateMenuY = pt.y
    return true
  }

  function openRotateMenuForSelected() {
    if (root.editsLocked || !root.selectedDisplay || !root.selectedDisplay.enabled) return false
    return root.openRotateMenu(
      root.selectedDisplay.name,
      arrangementCanvas,
      arrangementCanvas.width / 2,
      arrangementCanvas.height / 2
    )
  }

  function closeRotateMenu() {
    root.rotateMenuName = ""
  }

  function applyRotateMenu(degrees) {
    if (root.editsLocked || root.rotateMenuName === "") return false
    let targetName = root.rotateMenuName
    root.closeRotateMenu()
    if (root.effectiveSelectedName !== targetName) root.selectDisplay(targetName)
    root.editSelected({ rotation: Number(degrees) || 0 })
    return true
  }

  function handleEscape() {
    if (root.rotateMenuOpen) {
      root.closeRotateMenu()
      return true
    }
    return false
  }

  function handleRotateMenuKey(event) {
    if (!root.rotateMenuOpen) return false
    if (event.key === Qt.Key_Escape) {
      root.closeRotateMenu()
      return true
    }
    if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
      root.rotateMenuIndex = Math.max(0, root.rotateMenuIndex - 1)
      return true
    }
    if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
      root.rotateMenuIndex = Math.min(3, root.rotateMenuIndex + 1)
      return true
    }
    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.applyRotateMenu(root.rotateMenuIndex * 90)
      return true
    }
    return false
  }

  Timer {
    id: txErrorTimer
    interval: Math.max(50, root.errorDismissMs)
    repeat: false
    onTriggered: {
      if (!root.txErrorCritical) root.txErrorDismissed = true
    }
  }

  function fmt1(tmpl, val) {
    let s = String(tmpl || "")
    return s.indexOf("%1") >= 0 ? s.arg(val) : (s + " " + val)
  }

  readonly property string effectiveSelectedName: Displays.resolveSelectedName(
    snapshot.displays,
    selectedName,
    provider && provider.focusedMonitor ? String(provider.focusedMonitor) : ""
  )
  readonly property var selectedDisplay: {
    let list = snapshot.displays
    for (let i = 0; i < list.length; i++) {
      if (list[i].name === effectiveSelectedName) return list[i]
    }
    return list.length > 0 ? list[0] : null
  }

  readonly property var customScaleCheck: selectedDisplay
    ? Displays.validateCustomScale(customScaleInputText, selectedDisplay.width, selectedDisplay.height, selectedDisplay.transform)
    : ({ valid: false, scale: NaN, normalized: "", cleanSuggestion: "", logicalWidth: 0, logicalHeight: 0, reason: "empty" })

  onTxStateChanged: {
    if (txState === "idle" && draftRawDisplays !== null && !Displays.draftHasChanges(appliedSnapshot.displays, snapshot.displays)) {
      draftRawDisplays = null
    }
    if (editsLocked) closeRotateMenu()
    syncTxErrorFeedback()
  }
  onTxErrorChanged: syncTxErrorFeedback()
  onTxActiveChanged: {
    if (editsLocked) closeRotateMenu()
    syncTxErrorFeedback()
  }

  function resetDraft() {
    root.closeRotateMenu()
    root.draftRawDisplays = null
    root.customScaleOpen = false
    root.customScaleInputText = ""
  }

  function setDisplayMode(mode) {
    if (root.editsLocked || root.snapshot.displays.length <= 1) return
    if (mode === root.displayMode) return
    // Mirror, Single, and Extend-from-native-mirror are owned by Omarchy's
    // native toggle scripts (`omarchy-hyprland-monitor-internal-mirror` and
    // `omarchy-hyprland-monitor-internal`). Delegate cleanly to native panel.
    if (root.panelId !== "") root.panelRequested(root.panelId)
  }

  function selectDisplay(name) {
    if (typeof name === "string" && name !== "") {
      root.selectedName = name
      root.customScaleOpen = false
      root.customScaleInputText = ""
    }
  }

  function editSelected(patch) {
    if (root.editsLocked || !root.selectedDisplay || !root.selectedDisplay.enabled) return
    if (!root.txErrorCritical && root.txErrorVisible) root.dismissTxError()
    let base = root.draftRawDisplays !== null ? root.draftRawDisplays : root.appliedRawDisplays
    root.draftRawDisplays = Displays.updateDraftDisplay(base, root.selectedDisplay.name, patch)
  }

  function arrangeSelected(side) {
    if (root.editsLocked || !root.selectedDisplay || !root.layoutEditable) return
    if (!root.txErrorCritical && root.txErrorVisible) root.dismissTxError()
    let nextRects = Displays.placeDisplay(root.snapshot.layoutRects, root.selectedDisplay.name, side)
    if (!nextRects) return
    let base = root.draftRawDisplays !== null ? root.draftRawDisplays : root.appliedRawDisplays
    root.draftRawDisplays = Displays.applyDraftRects(base, nextRects)
  }

  function dropDisplayAt(name, x, y, snap) {
    if (root.editsLocked || !root.layoutEditable) return
    if (!root.txErrorCritical && root.txErrorVisible) root.dismissTxError()
    let nextRects = Displays.dropDisplay(root.snapshot.layoutRects, name, x, y, snap)
    if (!nextRects) return
    let base = root.draftRawDisplays !== null ? root.draftRawDisplays : root.appliedRawDisplays
    root.draftRawDisplays = Displays.applyDraftRects(base, nextRects)
  }

  function applyCustomScaleInput() {
    if (root.editsLocked || !root.selectedDisplay || !root.customScaleCheck.valid) return
    root.editSelected({ scale: root.customScaleCheck.scale })
    root.customScaleOpen = false
    root.customScaleInputText = ""
  }

  function applyDraft() {
    if (root.editsLocked || !root.hasDraftChanges || !root.draftValidation.ok) return false
    if (!root.provider || typeof root.provider.applyTransaction !== "function") return false
    root.closeRotateMenu()
    txErrorTimer.stop()
    root.txErrorDismissed = false
    root._txSeq++
    let txId = "cc72-" + Date.now() + "-" + root._txSeq
    let payload = Displays.buildTransactionPayload(txId, root.appliedSnapshot, root.snapshot, 15)
    if (!payload) return false
    return root.provider.applyTransaction(payload) !== false
  }

  function confirmPending() {
    if (!root.provider || typeof root.provider.confirmTransaction !== "function") return false
    txErrorTimer.stop()
    root.txErrorDismissed = false
    let ok = root.provider.confirmTransaction() !== false
    if (ok) root.draftRawDisplays = null
    return ok
  }

  function revertPending() {
    if (!root.provider || typeof root.provider.revertTransaction !== "function") return false
    txErrorTimer.stop()
    root.txErrorDismissed = false
    let ok = root.provider.revertTransaction() !== false
    if (ok) root.draftRawDisplays = null
    return ok
  }

  function controls() {
    let out = []
    if (confirmBanner.visible) {
      if (keepButton.visible && keepButton.enabled) out.push(keepButton)
      if (revertButton.visible && revertButton.enabled) out.push(revertButton)
    }
    if (root.hasEnabledDisplays) {
      for (let i = 0; i < canvasRepeater.count; i++) {
        let item = canvasRepeater.itemAt(i)
        if (item && item.visible && item.enabled) out.push(item)
      }
    }
    if (root.hasDisplays && root.snapshot.disabledDisplays.length > 0) {
      for (let j = 0; j < disabledRepeater.count; j++) {
        let dItem = disabledRepeater.itemAt(j)
        if (dItem && dItem.visible && dItem.enabled) out.push(dItem)
      }
    }
    if (draftActionsRow.visible) {
      if (resetDraftButton.visible && resetDraftButton.enabled) out.push(resetDraftButton)
      if (applyDraftButton.visible && applyDraftButton.enabled) out.push(applyDraftButton)
    }
    if (nativeFallbackButton.visible) out.push(nativeFallbackButton)
    return out
  }

  spacing: Math.round(8 * s)

  // ------------------------------------------------ confirmation banner
  Rectangle {
    id: confirmBanner
    objectName: "displaysConfirmBanner"
    visible: root.txPendingConfirm || root.txState === "confirming" || root.txState === "reverting"
    width: parent.width
    implicitHeight: confirmCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: Palette.mix(root.theme.surface, root.theme.accent, 0.16)
    border.width: Math.max(1, Math.round(1.5 * root.s))
    border.color: root.theme.accent

    Column {
      id: confirmCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Text {
        objectName: "displaysConfirmTitle"
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.txState === "confirming"
          ? root.strings.t("controlCenter.displays.saving")
          : (root.txState === "reverting"
            ? root.strings.t("controlCenter.displays.reverting")
            : root.fmt1(root.strings.t("controlCenter.displays.confirmPrompt"), root.txCountdown))
        color: root.theme.foreground
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12.5 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }

      Row {
        width: parent.width
        spacing: Math.round(8 * root.s)

        IslandButton {
          id: keepButton
          objectName: "displaysKeepButton"
          width: (parent.width - parent.spacing) / 2
          theme: root.theme
          restColor: root.theme.accent
          hoverColor: root.accentHover
          pressedColor: root.accentPressed
          radius: Math.round(10 * root.s)
          reachSide: 0
          implicitHeight: Math.round(32 * root.s)
          enabled: root.txPendingConfirm
          opacity: enabled ? 1 : 0.55
          showFocus: activeFocus && root.keyboardShown
          activeFocusOnTab: true
          accessibleName: root.strings.t("controlCenter.displays.keepChanges")
          onClicked: function(button) { if (button === Qt.LeftButton) root.confirmPending() }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.confirmPending()
              event.accepted = true
            }
          }

          Text {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.keepChanges")
            color: root.theme.accentForeground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: Font.DemiBold
          }
        }

        IslandButton {
          id: revertButton
          objectName: "displaysRevertButton"
          width: (parent.width - parent.spacing) / 2
          theme: root.theme
          restColor: root.theme.raised
          hoverColor: root.theme.hover
          pressedColor: root.theme.pressed
          radius: Math.round(10 * root.s)
          reachSide: 0
          implicitHeight: Math.round(32 * root.s)
          enabled: root.txPendingConfirm
          opacity: enabled ? 1 : 0.55
          showFocus: activeFocus && root.keyboardShown
          activeFocusOnTab: true
          accessibleName: root.strings.t("controlCenter.displays.revert")
          onClicked: function(button) { if (button === Qt.LeftButton) root.revertPending() }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.revertPending()
              event.accepted = true
            }
          }

          Text {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.revert")
            color: root.theme.foreground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(12 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }
      }
    }
  }

  // Transaction failure / unknown-status feedback banner.
  // Recoverable errors auto-dismiss after errorDismissMs and can be manually
  // dismissed; critical/unknown errors remain visible until resolved.
  Rectangle {
    id: txErrorBanner
    objectName: "displaysTxErrorBanner"
    visible: root.txErrorVisible
    width: parent.width
    implicitHeight: Math.max(txErrorText.implicitHeight, txErrorDismissBtn.visible ? txErrorDismissBtn.implicitHeight : 0) + Math.round(16 * root.s)
    radius: Math.round(12 * root.s)
    color: root.theme.surface
    border.width: 1
    border.color: root.theme.dangerText

    Accessible.role: Accessible.AlertMessage
    Accessible.name: root.txError

    Text {
      id: txErrorText
      anchors.left: parent.left
      anchors.right: txErrorDismissBtn.visible ? txErrorDismissBtn.left : parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Math.round(10 * root.s)
      anchors.rightMargin: Math.round(8 * root.s)
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.txError
      color: root.theme.dangerText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11.5 * root.theme.fontScale)
    }

    IslandButton {
      id: txErrorDismissBtn
      objectName: "displaysTxErrorDismiss"
      visible: !root.txErrorCritical
      anchors.right: parent.right
      anchors.rightMargin: Math.round(6 * root.s)
      anchors.verticalCenter: parent.verticalCenter
      theme: root.theme
      restColor: "transparent"
      radius: Math.round(7 * root.s)
      minimumWidth: Math.round(24 * root.s)
      horizontalPadding: 0
      reachSide: 0
      implicitHeight: Math.round(24 * root.s)
      showFocus: activeFocus && root.keyboardShown
      activeFocusOnTab: visible
      accessibleName: root.strings.t("controlCenter.displays.dismissError")
      onClicked: function(button) { if (button === Qt.LeftButton) root.dismissTxError() }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.dismissTxError()
          event.accepted = true
        }
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        textFormat: Text.PlainText
        text: "×"
        color: root.theme.dangerText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(14 * root.theme.fontScale)
        font.weight: Font.Medium
      }
    }
  }

  // ------------------------------------------------ unavailable / empty card
  Rectangle {
    id: unavailableCard
    objectName: "displaysUnavailableCard"
    visible: !root.hasDisplays
    width: parent.width
    implicitHeight: unavailableCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: unavailableCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Row {
        width: parent.width
        spacing: Math.round(10 * root.s)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.round(34 * root.s)
          height: width
          radius: width / 2
          color: root.theme.raised

          StrokeIcon {
            anchors.centerIn: parent
            icon: Icons.displays
            size: Math.round(17 * root.s)
            color: root.theme.muted
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - Math.round(34 * root.s) - parent.spacing)
          spacing: Math.round(2 * root.s)

          Text {
            objectName: "displaysUnavailableTitle"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.serviceAvailable
              ? root.strings.t("controlCenter.displays.noDisplays")
              : root.strings.t("controlCenter.displays.unavailable")
            color: root.theme.foreground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(13 * root.theme.fontScale)
            font.weight: Font.DemiBold
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: root.strings.t("controlCenter.displays.unavailableHint")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }
        }
      }
    }
  }

  // ------------------------------------------------ spatial arrangement card
  Rectangle {
    id: canvasCard
    objectName: "displaysCanvasCard"
    visible: root.hasDisplays
    width: parent.width
    implicitHeight: canvasCardCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Accessible.role: Accessible.Grouping
    Accessible.name: root.strings.t("controlCenter.displays.arrangement")

    Column {
      id: canvasCardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(8 * root.s)

      Item {
        width: parent.width
        height: Math.max(arrangementTitle.implicitHeight, headerBadges.implicitHeight)

        Text {
          id: arrangementTitle
          anchors.left: parent.left
          anchors.right: headerBadges.left
          anchors.rightMargin: Math.round(8 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.strings.t("controlCenter.displays.arrangement")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(12 * root.theme.fontScale)
          font.weight: Font.Medium
        }

        Row {
          id: headerBadges
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Math.round(6 * root.s)

          Rectangle {
            id: draftBadge
            objectName: "displaysDraftBadge"
            visible: root.hasDraftChanges
            width: draftBadgeText.implicitWidth + Math.round(12 * root.s)
            height: draftBadgeText.implicitHeight + Math.round(4 * root.s)
            radius: height / 2
            color: Palette.mix(root.theme.surface, root.theme.accent, 0.2)
            border.width: 1
            border.color: root.theme.accent

            Text {
              id: draftBadgeText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.strings.t("controlCenter.displays.draft")
              color: root.theme.foreground
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(10 * root.theme.fontScale)
              font.weight: Font.DemiBold
            }
          }

          Rectangle {
            id: modeBadge
            objectName: "displaysArrangementMode"
            visible: root.snapshot.enabledDisplays.length > 1 || root.snapshot.mirrored
            width: modeBadgeText.implicitWidth + Math.round(14 * root.s)
            height: modeBadgeText.implicitHeight + Math.round(4 * root.s)
            radius: height / 2
            color: root.snapshot.mirrored ? Palette.mix(root.theme.surface, root.theme.accent, 0.18) : root.theme.raised

            Text {
              id: modeBadgeText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.snapshot.mirrored
                ? root.strings.t("controlCenter.displays.mirrored")
                : root.strings.t("controlCenter.displays.extended")
              color: root.snapshot.mirrored ? root.theme.foreground : root.theme.secondaryText
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(10 * root.theme.fontScale)
              font.weight: Font.Medium
            }
          }
        }
      }

      // Interactive proportional spatial canvas surface.
      Rectangle {
        id: arrangementCanvas
        objectName: "displaysCanvas"
        visible: root.hasEnabledDisplays
        width: parent.width
        height: Math.round(136 * root.s)
        radius: Math.round(12 * root.s)
        color: root.theme.raised
        border.width: 1
        border.color: root.theme.border
        clip: true

        readonly property var geometry: Displays.computeCanvasGeometry(
          root.snapshot.enabledDisplays,
          width,
          height,
          Math.round(12 * root.s),
          Math.round(6 * root.s)
        )

        Repeater {
          id: canvasRepeater
          model: arrangementCanvas.geometry.rects

          Item {
            id: monitorTile
            required property var modelData
            required property int index

            readonly property bool selected: root.effectiveSelectedName === modelData.name
            readonly property bool hasMirrors: modelData.mirroredBy && modelData.mirroredBy.length > 0
            readonly property string displayLabel: hasMirrors
              ? ([modelData.name].concat(modelData.mirroredBy).join(" + "))
              : modelData.name
            property real dragX: 0
            property real dragY: 0
            property real pressX: 0
            property real pressY: 0
            readonly property bool dragging: dragX !== 0 || dragY !== 0

            objectName: "displayRect:" + modelData.name
            x: modelData.x + dragX
            y: modelData.y + dragY
            width: modelData.width
            height: modelData.height
            z: dragging ? 4 : (selected ? 2 : 1)
            activeFocusOnTab: true

            Accessible.role: Accessible.Button
            Accessible.name: modelData.title + " (" + displayLabel + ")"
            Accessible.description: (selected ? root.strings.t("controlCenter.displays.selected") + ", " : "")
              + modelData.logicalW + "×" + modelData.logicalH
              + (modelData.scaleLabel ? ", " + modelData.scaleLabel : "")
            Accessible.onPressAction: root.selectDisplay(modelData.name)

            Keys.onPressed: function(event) {
              if (root.rotateMenuOpen) {
                if (event.key === Qt.Key_Escape) {
                  root.closeRotateMenu()
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                  root.rotateMenuIndex = Math.max(0, root.rotateMenuIndex - 1)
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                  root.rotateMenuIndex = Math.min(3, root.rotateMenuIndex + 1)
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.applyRotateMenu(root.rotateMenuIndex * 90)
                  event.accepted = true
                  return
                }
              }
              if ((event.modifiers & Qt.ControlModifier) && root.layoutEditable && !root.editsLocked) {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                  root.selectDisplay(modelData.name)
                  root.arrangeSelected("left")
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                  root.selectDisplay(modelData.name)
                  root.arrangeSelected("right")
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                  root.selectDisplay(modelData.name)
                  root.arrangeSelected("above")
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                  root.selectDisplay(modelData.name)
                  root.arrangeSelected("below")
                  event.accepted = true
                  return
                }
              }
              if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                  && (event.key === Qt.Key_R || event.text === "r" || event.text === "R")
                  && !root.editsLocked) {
                root.openRotateMenu(modelData.name, monitorTile, monitorTile.width / 2, monitorTile.height / 2)
                event.accepted = true
                return
              }
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.selectDisplay(modelData.name)
                event.accepted = true
              }
            }

            // Stacked card silhouettes behind a mirrored display.
            Repeater {
              model: monitorTile.modelData.mirroredBy || []

              Rectangle {
                required property int index
                x: (index + 1) * Math.round(6 * root.s)
                y: -(index + 1) * Math.round(6 * root.s)
                z: -1 - index
                width: monitorTile.width
                height: monitorTile.height
                radius: Math.round(7 * root.s)
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.border
              }
            }

            Rectangle {
              id: tileBody
              anchors.fill: parent
              radius: Math.round(7 * root.s)
              color: monitorTile.selected
                ? Palette.mix(root.theme.surface, root.theme.accent, 0.16)
                : (!root.editsLocked && tilePointer.containsMouse ? root.theme.hover : root.theme.surface)
              border.width: monitorTile.selected || (monitorTile.activeFocus && root.keyboardShown)
                ? Math.max(2, Math.round(2 * root.s))
                : 1
              border.color: monitorTile.selected
                ? root.theme.accent
                : (monitorTile.activeFocus && root.keyboardShown ? root.theme.accent : root.theme.border)

              Behavior on color { ColorAnimation { duration: root.theme.colorChange } }
              Behavior on border.color { ColorAnimation { duration: root.theme.colorChange } }

              Rectangle {
                visible: monitorTile.modelData.focused && parent.width >= Math.round(44 * root.s)
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Math.round(5 * root.s)
                width: Math.round(5 * root.s)
                height: width
                radius: width / 2
                color: root.theme.accent
              }

              Column {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - Math.round(10 * root.s))
                spacing: Math.round(1 * root.s)

                Text {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: monitorTile.displayLabel
                  color: root.theme.foreground
                  font.family: root.theme.monoFamily
                  font.pixelSize: Math.round(11 * root.theme.fontScale)
                  font.weight: monitorTile.selected ? Font.DemiBold : Font.Medium
                }

                Text {
                  visible: tileBody.height >= Math.round(42 * root.s) && monitorTile.modelData.logicalW > 0
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  text: monitorTile.modelData.logicalW + "×" + monitorTile.modelData.logicalH
                  color: root.theme.secondaryText
                  font.family: root.theme.monoFamily
                  font.pixelSize: Math.round(9.5 * root.theme.fontScale)
                }
              }
            }

            Rectangle {
              anchors.fill: parent
              anchors.margins: Math.round(3 * root.s)
              radius: Math.round(4 * root.s)
              color: "transparent"
              border.width: Math.max(1, Math.round(1.5 * root.s))
              border.color: root.theme.foreground
              visible: monitorTile.activeFocus && root.keyboardShown
            }

            MouseArea {
              id: tilePointer
              readonly property bool canDrag: root.layoutEditable && !root.editsLocked
              anchors.fill: parent
              hoverEnabled: !root.editsLocked
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              preventStealing: canDrag
              cursorShape: root.editsLocked ? Qt.ArrowCursor : (!canDrag ? Qt.PointingHandCursor : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor))
              onPressed: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                  if (!root.editsLocked) {
                    root.openRotateMenu(monitorTile.modelData.name, monitorTile, mouse.x, mouse.y)
                  }
                  return
                }
                if (root.rotateMenuOpen) root.closeRotateMenu()
                let pt = mapToItem(arrangementCanvas, mouse.x, mouse.y)
                monitorTile.pressX = pt.x
                monitorTile.pressY = pt.y
              }
              onPositionChanged: function(mouse) {
                if (!canDrag || !(pressedButtons & Qt.LeftButton)) return
                let pt = mapToItem(arrangementCanvas, mouse.x, mouse.y)
                monitorTile.dragX = pt.x - monitorTile.pressX
                monitorTile.dragY = pt.y - monitorTile.pressY
              }
              onReleased: function(mouse) {
                if (mouse.button === Qt.RightButton) return
                let moved = Math.abs(monitorTile.dragX) + Math.abs(monitorTile.dragY) > 4
                let ratio = arrangementCanvas.geometry.ratio
                let bounds = arrangementCanvas.geometry.bounds
                let pad = Math.round(12 * root.s)
                let offsetX = pad + (arrangementCanvas.width - 2 * pad - arrangementCanvas.geometry.contentWidth) / 2
                let offsetY = pad + (arrangementCanvas.height - 2 * pad - arrangementCanvas.geometry.contentHeight) / 2 + arrangementCanvas.geometry.stackDepth * Math.round(6 * root.s)
                let dropLogicalX = ratio > 0 ? bounds.x + (monitorTile.x - offsetX) / ratio : monitorTile.modelData.logicalX
                let dropLogicalY = ratio > 0 ? bounds.y + (monitorTile.y - offsetY) / ratio : monitorTile.modelData.logicalY
                let snap = ratio > 0 ? Math.round(8 * root.s) / ratio : 80
                monitorTile.dragX = 0
                monitorTile.dragY = 0
                root.selectDisplay(monitorTile.modelData.name)
                if (moved && canDrag) {
                  root.dropDisplayAt(monitorTile.modelData.name, dropLogicalX, dropLogicalY, snap)
                }
              }
              onCanceled: {
                monitorTile.dragX = 0
                monitorTile.dragY = 0
              }
            }
          }
        }

        // Click-outside backdrop while the contextual rotation menu is open.
        MouseArea {
          visible: root.rotateMenuOpen
          anchors.fill: parent
          z: 9
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: root.closeRotateMenu()
        }

        // Contextual draft-only rotation popup (right-click tile or press R).
        Rectangle {
          id: rotateMenuPopup
          objectName: "displaysRotateMenu"
          visible: root.rotateMenuOpen
          z: 10
          width: Math.round(112 * root.s)
          height: rotateMenuCol.implicitHeight + Math.round(8 * root.s)
          x: Math.max(Math.round(4 * root.s), Math.min(root.rotateMenuX, arrangementCanvas.width - width - Math.round(4 * root.s)))
          y: Math.max(Math.round(4 * root.s), Math.min(root.rotateMenuY, arrangementCanvas.height - height - Math.round(4 * root.s)))
          radius: Math.round(10 * root.s)
          color: root.theme.surface
          border.width: 1
          border.color: root.theme.accent

          Accessible.role: Accessible.PopupMenu
          Accessible.name: root.strings.t("controlCenter.displays.rotation")

          Column {
            id: rotateMenuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.round(4 * root.s)
            spacing: Math.round(2 * root.s)

            Repeater {
              model: [0, 90, 180, 270]

              IslandButton {
                id: rotateOptBtn
                required property int modelData
                required property int index
                readonly property var menuDisplay: root.displayByName(root.rotateMenuName)
                readonly property bool isCurrent: menuDisplay !== null && menuDisplay.rotation === modelData
                readonly property bool isHighlighted: root.rotateMenuIndex === index

                objectName: "rotateMenuOption:" + modelData
                width: parent.width
                theme: root.theme
                restColor: isCurrent ? root.theme.accent : (isHighlighted ? root.theme.hover : "transparent")
                hoverColor: isCurrent ? root.accentHover : root.theme.hover
                pressedColor: isCurrent ? root.accentPressed : root.theme.pressed
                radius: Math.round(7 * root.s)
                horizontalPadding: Math.round(8 * root.s)
                reachSide: 0
                implicitHeight: Math.round(26 * root.s)
                accessibleName: root.strings.t("controlCenter.displays.rotation") + " " + modelData + "°"
                onClicked: function(button) { if (button === Qt.LeftButton) root.applyRotateMenu(rotateOptBtn.modelData) }

                Text {
                  anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                  textFormat: Text.PlainText
                  text: rotateOptBtn.modelData === 0
                    ? (root.strings.t("controlCenter.displays.normal") + " (0°)")
                    : (rotateOptBtn.modelData + "°")
                  color: rotateOptBtn.isCurrent ? root.theme.accentForeground : root.theme.foreground
                  font.family: root.theme.monoFamily
                  font.pixelSize: Math.round(11 * root.theme.fontScale)
                  font.weight: rotateOptBtn.isCurrent ? Font.DemiBold : Font.Normal
                }
              }
            }
          }
        }
      }

      // Concise discoverability hint for native-first arrangement & rotation.
      Text {
        objectName: "displaysArrangementHint"
        visible: root.hasEnabledDisplays && !root.editsLocked
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.layoutEditable
          ? root.strings.t("controlCenter.displays.layoutHint")
          : root.strings.t("controlCenter.displays.rotateHint")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(10 * root.theme.fontScale)
      }

      // Display mode segmented bar (Extend | Mirror | Single) for multi-display setups.
      Row {
        id: displayModeRow
        objectName: "displaysModeRow"
        visible: root.snapshot.displays.length > 1
        width: parent.width
        spacing: Math.round(5 * root.s)

        Repeater {
          model: [
            { mode: "extend", key: "controlCenter.displays.modeExtend" },
            { mode: "mirror", key: "controlCenter.displays.modeMirror" },
            { mode: "single", key: "controlCenter.displays.modeSingle" }
          ]

          IslandButton {
            id: modeBtn
            required property var modelData
            readonly property bool isCurrent: root.displayMode === modelData.mode

            objectName: "displayMode:" + modelData.mode
            width: (parent.width - 2 * Math.round(5 * root.s)) / 3
            theme: root.theme
            restColor: isCurrent ? root.theme.accent : root.theme.raised
            hoverColor: isCurrent ? root.accentHover : root.theme.hover
            pressedColor: isCurrent ? root.accentPressed : root.theme.pressed
            radius: Math.round(9 * root.s)
            reachSide: 0
            implicitHeight: Math.round(28 * root.s)
            enabled: !root.editsLocked
            opacity: enabled ? 1 : 0.55
            showFocus: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t(modelData.key)
            onClicked: function(button) { if (button === Qt.LeftButton) root.setDisplayMode(modeBtn.modelData.mode) }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.setDisplayMode(modeBtn.modelData.mode)
                event.accepted = true
              }
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              textFormat: Text.PlainText
              text: root.strings.t(modeBtn.modelData.key)
              color: modeBtn.isCurrent ? root.theme.accentForeground : root.theme.secondaryText
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(11 * root.theme.fontScale)
              font.weight: modeBtn.isCurrent ? Font.DemiBold : Font.Medium
            }
          }
        }
      }

      // Honest native delegation hint for Mirror / Single mode switches.
      Text {
        objectName: "displaysModeNativeHint"
        visible: root.snapshot.displays.length > 1 && root.panelId !== ""
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("controlCenter.displays.modeNativeHint")
        color: root.theme.secondaryText
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(10 * root.theme.fontScale)
      }

      // Connected-but-disabled displays (e.g., clamshell-disabled laptop panel).
      Column {
        id: disabledSection
        objectName: "disabledDisplaysSection"
        visible: root.snapshot.disabledDisplays.length > 0
        width: parent.width
        spacing: Math.round(4 * root.s)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("controlCenter.displays.disabledSection")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
        }

        Flow {
          width: parent.width
          spacing: Math.round(6 * root.s)

          Repeater {
            id: disabledRepeater
            model: root.snapshot.disabledDisplays

            IslandButton {
              id: disabledBtn
              required property var modelData

              readonly property bool selected: root.effectiveSelectedName === modelData.name

              objectName: "disabledDisplay:" + modelData.name
              theme: root.theme
              restColor: selected ? Palette.mix(root.theme.surface, root.theme.accent, 0.16) : root.theme.raised
              radius: Math.round(10 * root.s)
              horizontalPadding: Math.round(10 * root.s)
              implicitHeight: Math.round(28 * root.s)
              active: activeFocus && root.keyboardShown
              activeFocusOnTab: true
              accessibleName: modelData.title + " (" + modelData.name + "), " + root.strings.t("controlCenter.displays.disabled")
              onClicked: function(button) { if (button === Qt.LeftButton) root.selectDisplay(disabledBtn.modelData.name) }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.selectDisplay(disabledBtn.modelData.name)
                  event.accepted = true
                }
              }

              Text {
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                textFormat: Text.PlainText
                text: disabledBtn.modelData.name + " · " + root.strings.t("controlCenter.displays.disabled")
                color: disabledBtn.selected ? root.theme.foreground : root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
              }
            }
          }
        }
      }
    }
  }

  // ------------------------------------------------ selected display controls
  Rectangle {
    id: detailCard
    objectName: "displaysDetailCard"
    visible: root.hasDisplays && root.selectedDisplay !== null
    width: parent.width
    implicitHeight: detailCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    readonly property var d: root.selectedDisplay

    Column {
      id: detailCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(10 * root.s)

      // Selected display identity header.
      Row {
        width: parent.width
        spacing: Math.round(10 * root.s)

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.round(34 * root.s)
          height: width
          radius: width / 2
          color: detailCard.d && detailCard.d.enabled ? root.theme.accent : root.theme.raised

          StrokeIcon {
            anchors.centerIn: parent
            icon: Icons.displays
            size: Math.round(17 * root.s)
            color: detailCard.d && detailCard.d.enabled ? root.theme.accentForeground : root.theme.muted
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - Math.round(34 * root.s) - parent.spacing)
          spacing: Math.round(2 * root.s)

          Row {
            width: parent.width
            spacing: Math.round(6 * root.s)

            Text {
              objectName: "selectedDisplayTitle"
              width: Math.min(implicitWidth, parent.width - connectorChip.width - parent.spacing)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: detailCard.d ? detailCard.d.title : ""
              color: root.theme.foreground
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(14 * root.theme.fontScale)
              font.weight: Font.DemiBold
            }

            Rectangle {
              id: connectorChip
              anchors.verticalCenter: parent.verticalCenter
              width: connectorText.implicitWidth + Math.round(10 * root.s)
              height: connectorText.implicitHeight + Math.round(3 * root.s)
              radius: height / 2
              color: root.theme.raised

              Text {
                id: connectorText
                objectName: "selectedDisplayConnector"
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: detailCard.d ? detailCard.d.name : ""
                color: root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(10 * root.theme.fontScale)
              }
            }
          }

          Text {
            objectName: "selectedDisplaySpecs"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: {
              if (!detailCard.d) return ""
              if (!detailCard.d.enabled) return root.strings.t("controlCenter.displays.disabled")
              return detailCard.d.specs || (detailCard.d.width + "×" + detailCard.d.height)
            }
            color: root.theme.secondaryText
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }
        }
      }

      // Logical position & orientation readout.
      Row {
        visible: !!detailCard.d && detailCard.d.enabled
        width: parent.width
        spacing: Math.round(12 * root.s)

        Column {
          width: (parent.width - parent.spacing) / 2
          spacing: Math.round(2 * root.s)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.logicalArea")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            objectName: "selectedDisplayGeometry"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: detailCard.d
              ? (detailCard.d.logicalWidth + "×" + detailCard.d.logicalHeight + " @ " + detailCard.d.x + "," + detailCard.d.y)
              : ""
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11.5 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        Column {
          width: (parent.width - parent.spacing) / 2
          spacing: Math.round(2 * root.s)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.orientation")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            objectName: "selectedDisplayOrientation"
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: {
              if (!detailCard.d) return ""
              let base = detailCard.d.rotation === 0
                ? root.strings.t("controlCenter.displays.normal")
                : (detailCard.d.rotation + "°")
              return detailCard.d.flipped ? (base + " · " + root.strings.t("controlCenter.displays.flipped")) : base
            }
            color: root.theme.foreground
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11.5 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }
      }

      // Per-display Brightness slider (non-transactional native control).
      Column {
        visible: !!detailCard.d && detailCard.d.enabled && detailCard.d.brightness >= 0
        width: parent.width
        spacing: Math.round(4 * root.s)

        Item {
          width: parent.width
          height: Math.max(brightHdr.implicitHeight, brightPct.implicitHeight)

          Text {
            id: brightHdr
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.brightness")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            id: brightPct
            objectName: "selectedDisplayBrightness"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: detailCard.d ? (detailCard.d.brightness + "%") : ""
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        ControlCenterSlider {
          objectName: "displayBrightnessSlider"
          width: parent.width
          theme: root.theme
          icon: Icons.brightness
          value: detailCard.d && detailCard.d.brightness >= 0 ? detailCard.d.brightness / 100 : 0
          enabled: !!detailCard.d && detailCard.d.enabled && detailCard.d.brightness >= 0
          keyboardShown: root.keyboardShown
          accessibleName: root.strings.t("controlCenter.brightness")
          valueText: detailCard.d ? (detailCard.d.brightness + "%") : ""
          onMoved: function(v) {
            if (detailCard.d && root.provider && typeof root.provider.setDisplayBrightness === "function") {
              root.provider.setDisplayBrightness(detailCard.d.name, Math.round(v * 100))
            }
          }
        }
      }

      // Scale presets + active non-preset scale + compact Custom scale editor.
      Column {
        visible: !!detailCard.d && detailCard.d.enabled && detailCard.d.scaleChips.length > 0
        width: parent.width
        spacing: Math.round(6 * root.s)

        Item {
          width: parent.width
          height: Math.max(scaleLabel.implicitHeight, scaleValue.implicitHeight)

          Text {
            id: scaleLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.scale")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            id: scaleValue
            objectName: "selectedDisplayScale"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: detailCard.d && detailCard.d.effectiveScale ? (detailCard.d.effectiveScale + "×") : ""
            color: detailCard.d && !detailCard.d.scaleValid ? root.theme.dangerText : root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        Flow {
          width: parent.width
          spacing: Math.round(5 * root.s)

          Repeater {
            model: detailCard.d ? detailCard.d.scaleChips : []

            IslandButton {
              id: scaleChipBtn
              required property var modelData

              objectName: "scaleChip:" + modelData.value
              theme: root.theme
              restColor: modelData.active ? root.theme.accent : root.theme.raised
              hoverColor: modelData.active ? root.accentHover : root.theme.hover
              pressedColor: modelData.active ? root.accentPressed : root.theme.pressed
              radius: Math.round(8 * root.s)
              horizontalPadding: Math.round(9 * root.s)
              reachSide: 0
              implicitHeight: Math.round(26 * root.s)
              enabled: !root.editsLocked
              opacity: enabled ? 1 : 0.55
              showFocus: activeFocus && root.keyboardShown
              activeFocusOnTab: true
              accessibleName: root.strings.t("controlCenter.displays.scale") + " " + modelData.label
              onClicked: function(button) {
                if (button === Qt.LeftButton) root.editSelected({ scale: Number(scaleChipBtn.modelData.value) })
              }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.editSelected({ scale: Number(scaleChipBtn.modelData.value) })
                  event.accepted = true
                }
              }

              Text {
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                textFormat: Text.PlainText
                text: scaleChipBtn.modelData.label
                color: scaleChipBtn.modelData.active ? root.theme.accentForeground : root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
                font.weight: scaleChipBtn.modelData.active ? Font.DemiBold : Font.Normal
              }
            }
          }

          IslandButton {
            id: customScaleToggle
            objectName: "customScaleToggle"
            theme: root.theme
            restColor: root.customScaleOpen ? Palette.mix(root.theme.surface, root.theme.accent, 0.2) : root.theme.raised
            radius: Math.round(8 * root.s)
            horizontalPadding: Math.round(9 * root.s)
            reachSide: 0
            implicitHeight: Math.round(26 * root.s)
            enabled: !root.editsLocked
            opacity: enabled ? 1 : 0.55
            showFocus: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t("controlCenter.displays.customScale")
            onClicked: function(button) {
              if (button !== Qt.LeftButton) return
              root.customScaleOpen = !root.customScaleOpen
              if (root.customScaleOpen && detailCard.d) {
                root.customScaleInputText = detailCard.d.effectiveScale
              }
            }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.customScaleOpen = !root.customScaleOpen
                if (root.customScaleOpen && detailCard.d) root.customScaleInputText = detailCard.d.effectiveScale
                event.accepted = true
              }
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              textFormat: Text.PlainText
              text: root.strings.t("controlCenter.displays.customScale")
              color: root.customScaleOpen ? root.theme.foreground : root.theme.secondaryText
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(11 * root.theme.fontScale)
              font.weight: root.customScaleOpen ? Font.DemiBold : Font.Normal
            }
          }
        }

        // Inline Custom scale input + live logical preview & validation.
        Rectangle {
          id: customScaleBox
          objectName: "customScaleBox"
          visible: root.customScaleOpen && !root.editsLocked
          width: parent.width
          implicitHeight: customScaleCol.implicitHeight + Math.round(16 * root.s)
          radius: Math.round(10 * root.s)
          color: root.theme.raised
          border.width: 1
          border.color: root.customScaleCheck.valid ? root.theme.border : root.theme.dangerText

          Column {
            id: customScaleCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.round(8 * root.s)
            spacing: Math.round(6 * root.s)

            Row {
              width: parent.width
              spacing: Math.round(6 * root.s)

              Rectangle {
                width: Math.max(Math.round(72 * root.s), parent.width - customScaleSetBtn.width - customScalePreview.implicitWidth - 2 * parent.spacing)
                height: Math.round(28 * root.s)
                radius: Math.round(7 * root.s)
                color: root.theme.surface
                border.width: 1
                border.color: customScaleInput.activeFocus ? root.theme.accent : root.theme.border

                TextInput {
                  id: customScaleInput
                  objectName: "customScaleInput"
                  anchors.fill: parent
                  anchors.leftMargin: Math.round(8 * root.s)
                  anchors.rightMargin: Math.round(8 * root.s)
                  verticalAlignment: TextInput.AlignVCenter
                  text: root.customScaleInputText
                  color: root.theme.foreground
                  selectionColor: root.theme.accent
                  selectedTextColor: root.theme.accentForeground
                  font.family: root.theme.monoFamily
                  font.pixelSize: Math.round(12 * root.theme.fontScale)
                  selectByMouse: true
                  activeFocusOnTab: true
                  Accessible.role: Accessible.EditableText
                  Accessible.name: root.strings.t("controlCenter.displays.customScale")
                  onTextEdited: root.customScaleInputText = text
                  Keys.onReturnPressed: root.applyCustomScaleInput()
                  Keys.onEnterPressed: root.applyCustomScaleInput()
                }
              }

              Text {
                id: customScalePreview
                objectName: "customScalePreview"
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.customScaleCheck.logicalWidth > 0
                  ? ("→ " + root.customScaleCheck.logicalWidth + "×" + root.customScaleCheck.logicalHeight)
                  : ""
                color: root.customScaleCheck.valid ? root.theme.foreground : root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
              }

              IslandButton {
                id: customScaleSetBtn
                objectName: "customScaleApplyButton"
                theme: root.theme
                restColor: root.customScaleCheck.valid ? root.theme.accent : root.theme.surface
                hoverColor: root.customScaleCheck.valid ? root.accentHover : root.theme.hover
                pressedColor: root.customScaleCheck.valid ? root.accentPressed : root.theme.pressed
                radius: Math.round(7 * root.s)
                horizontalPadding: Math.round(10 * root.s)
                reachSide: 0
                implicitHeight: Math.round(28 * root.s)
                enabled: root.customScaleCheck.valid
                opacity: enabled ? 1 : 0.55
                showFocus: activeFocus && root.keyboardShown
                activeFocusOnTab: true
                accessibleName: root.strings.t("controlCenter.displays.setScale")
                onClicked: function(button) { if (button === Qt.LeftButton) root.applyCustomScaleInput() }
                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.applyCustomScaleInput()
                    event.accepted = true
                  }
                }

                Text {
                  anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                  textFormat: Text.PlainText
                  text: root.strings.t("controlCenter.displays.setScale")
                  color: root.customScaleCheck.valid ? root.theme.accentForeground : root.theme.muted
                  font.family: root.theme.textFamily
                  font.pixelSize: Math.round(11 * root.theme.fontScale)
                  font.weight: Font.Medium
                }
              }
            }

            Text {
              id: customScaleError
              objectName: "customScaleError"
              visible: !root.customScaleCheck.valid && root.customScaleCheck.reason !== "empty"
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: {
                if (root.customScaleCheck.reason === "range") return root.strings.t("controlCenter.displays.scaleRangeError")
                if (root.customScaleCheck.reason === "incompatible") {
                  return root.customScaleCheck.cleanSuggestion
                    ? root.fmt1(root.strings.t("controlCenter.displays.scaleIncompatibleSuggest"), root.customScaleCheck.cleanSuggestion)
                    : root.strings.t("controlCenter.displays.scaleIncompatible")
                }
                return root.strings.t("controlCenter.displays.scaleInvalidNumber")
              }
              color: root.theme.dangerText
              font.family: root.theme.textFamily
              font.pixelSize: Math.round(10.5 * root.theme.fontScale)
            }
          }
        }

        // Inline scale-compatibility warning when a resolution change invalidates the current scale.
        Row {
          objectName: "scaleCompatibilityWarning"
          visible: !!detailCard.d && detailCard.d.enabled && !detailCard.d.scaleValid
          width: parent.width
          spacing: Math.round(6 * root.s)

          Text {
            width: Math.max(0, parent.width - (acceptCleanScaleBtn.visible ? acceptCleanScaleBtn.width + parent.spacing : 0))
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: detailCard.d && detailCard.d.scaleSuggestion
              ? root.fmt1(root.strings.t("controlCenter.displays.scaleIncompatibleSuggest"), detailCard.d.scaleSuggestion)
              : root.strings.t("controlCenter.displays.scaleIncompatible")
            color: root.theme.dangerText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(10.5 * root.theme.fontScale)
          }

          IslandButton {
            id: acceptCleanScaleBtn
            objectName: "acceptCleanScaleButton"
            visible: !!detailCard.d && detailCard.d.scaleSuggestion !== "" && !root.editsLocked
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            restColor: root.theme.raised
            radius: Math.round(7 * root.s)
            horizontalPadding: Math.round(8 * root.s)
            implicitHeight: Math.round(24 * root.s)
            active: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: detailCard.d ? ("Use " + detailCard.d.scaleSuggestion + "×") : ""
            onClicked: function(button) {
              if (button === Qt.LeftButton && detailCard.d && detailCard.d.scaleSuggestion) {
                root.editSelected({ scale: Number(detailCard.d.scaleSuggestion) })
              }
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              textFormat: Text.PlainText
              text: detailCard.d ? (detailCard.d.scaleSuggestion + "×") : ""
              color: root.theme.foreground
              font.family: root.theme.monoFamily
              font.pixelSize: Math.round(10.5 * root.theme.fontScale)
              font.weight: Font.Medium
            }
          }
        }
      }

      // Resolution selector chips.
      Column {
        visible: !!detailCard.d && detailCard.d.enabled && detailCard.d.resolutions.length > 0
        width: parent.width
        spacing: Math.round(5 * root.s)

        Item {
          width: parent.width
          height: Math.max(resLabel.implicitHeight, resValue.implicitHeight)

          Text {
            id: resLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.resolution")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            id: resValue
            objectName: "selectedDisplayResolution"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: detailCard.d && detailCard.d.currentMode ? detailCard.d.currentMode.replace("x", "×") : ""
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        Flow {
          width: parent.width
          spacing: Math.round(5 * root.s)

          Repeater {
            model: detailCard.d ? detailCard.d.resolutions : []

            IslandButton {
              id: resChipBtn
              required property string modelData
              readonly property bool isCurrent: detailCard.d !== null && detailCard.d.currentMode === modelData

              objectName: "resolutionChip:" + modelData
              theme: root.theme
              restColor: isCurrent ? root.theme.accent : root.theme.raised
              hoverColor: isCurrent ? root.accentHover : root.theme.hover
              pressedColor: isCurrent ? root.accentPressed : root.theme.pressed
              radius: Math.round(8 * root.s)
              horizontalPadding: Math.round(9 * root.s)
              reachSide: 0
              implicitHeight: Math.round(26 * root.s)
              enabled: !root.editsLocked
              opacity: enabled ? 1 : 0.55
              showFocus: activeFocus && root.keyboardShown
              activeFocusOnTab: true
              accessibleName: root.strings.t("controlCenter.displays.resolution") + " " + Displays.resolutionLabel(modelData)
              onClicked: function(button) { if (button === Qt.LeftButton) root.editSelected({ resolution: resChipBtn.modelData }) }

              Text {
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                textFormat: Text.PlainText
                text: Displays.resolutionLabel(resChipBtn.modelData)
                color: resChipBtn.isCurrent ? root.theme.accentForeground : root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
                font.weight: resChipBtn.isCurrent ? Font.DemiBold : Font.Normal
              }
            }
          }
        }
      }

      // Refresh rate selector chips (primary display setting alongside Resolution & Scale).
      Column {
        visible: !!detailCard.d && detailCard.d.enabled && detailCard.d.refreshes.length > 0
        width: parent.width
        spacing: Math.round(5 * root.s)

        Item {
          width: parent.width
          height: Math.max(hzLabel.implicitHeight, hzValue.implicitHeight)

          Text {
            id: hzLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.strings.t("controlCenter.displays.refreshRate")
            color: root.theme.secondaryText
            font.family: root.theme.textFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
          }

          Text {
            id: hzValue
            objectName: "selectedDisplayRefresh"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: detailCard.d && detailCard.d.refreshRate > 0
              ? (Math.round(detailCard.d.refreshRate) + " Hz")
              : ""
            color: root.theme.foreground
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(11 * root.theme.fontScale)
            font.weight: Font.Medium
          }
        }

        Flow {
          width: parent.width
          spacing: Math.round(5 * root.s)

          Repeater {
            model: detailCard.d ? detailCard.d.refreshes : []

            IslandButton {
              id: hzChipBtn
              required property var modelData
              readonly property bool isCurrent: detailCard.d !== null
                && Math.round(detailCard.d.refreshRate) === Number(modelData.label)

              objectName: "refreshChip:" + modelData.label
              theme: root.theme
              restColor: isCurrent ? root.theme.accent : root.theme.raised
              hoverColor: isCurrent ? root.accentHover : root.theme.hover
              pressedColor: isCurrent ? root.accentPressed : root.theme.pressed
              radius: Math.round(8 * root.s)
              horizontalPadding: Math.round(9 * root.s)
              reachSide: 0
              implicitHeight: Math.round(26 * root.s)
              enabled: !root.editsLocked
              opacity: enabled ? 1 : 0.55
              showFocus: activeFocus && root.keyboardShown
              activeFocusOnTab: true
              accessibleName: modelData.label + " Hz"
              onClicked: function(button) { if (button === Qt.LeftButton) root.editSelected({ refreshRate: Number(hzChipBtn.modelData.rate) }) }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.editSelected({ refreshRate: Number(hzChipBtn.modelData.rate) })
                  event.accepted = true
                }
              }

              Text {
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                textFormat: Text.PlainText
                text: hzChipBtn.modelData.label + " Hz"
                color: hzChipBtn.isCurrent ? root.theme.accentForeground : root.theme.secondaryText
                font.family: root.theme.monoFamily
                font.pixelSize: Math.round(11 * root.theme.fontScale)
                font.weight: hzChipBtn.isCurrent ? Font.DemiBold : Font.Normal
              }
            }
          }
        }
      }

      // Progressive disclosure toggle for secondary controls (global desktop text size).
      IslandButton {
        id: moreOptionsBtn
        objectName: "moreDisplayOptionsToggle"
        visible: !!detailCard.d && detailCard.d.enabled
        width: parent.width
        theme: root.theme
        restColor: root.theme.raised
        radius: Math.round(10 * root.s)
        horizontalPadding: Math.round(10 * root.s)
        reachSide: 0
        contentSpacing: Math.round(8 * root.s)
        implicitHeight: Math.round(30 * root.s)
        showFocus: activeFocus && root.keyboardShown
        activeFocusOnTab: true
        accessibleName: root.moreOptionsOpen
          ? root.strings.t("controlCenter.displays.lessOptions")
          : root.strings.t("controlCenter.displays.moreOptions")
        onClicked: function(button) { if (button === Qt.LeftButton) root.moreOptionsOpen = !root.moreOptionsOpen }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.moreOptionsOpen = !root.moreOptionsOpen
            event.accepted = true
          }
        }

        Text {
          anchors.verticalCenter: parent ? parent.verticalCenter : undefined
          width: Math.max(0, moreOptionsBtn.width - 2 * moreOptionsBtn.horizontalPadding - Math.round(14 * root.s) - moreOptionsBtn.contentSpacing)
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.moreOptionsOpen
            ? root.strings.t("controlCenter.displays.lessOptions")
            : root.strings.t("controlCenter.displays.moreOptions")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
          font.weight: Font.Medium
        }

        StrokeIcon {
          anchors.verticalCenter: parent ? parent.verticalCenter : undefined
          icon: Icons.chevron
          size: Math.round(13 * root.s)
          color: root.theme.secondaryText
          rotation: root.moreOptionsOpen ? -90 : 90
        }
      }

      // Read-only hardware capability badges (VRR, HDR).
      Flow {
        visible: !!detailCard.d && detailCard.d.enabled && (detailCard.d.vrrCapable || detailCard.d.hdr)
        width: parent.width
        spacing: Math.round(6 * root.s)

        Rectangle {
          visible: !!detailCard.d && detailCard.d.vrrCapable
          width: vrrText.implicitWidth + Math.round(12 * root.s)
          height: vrrText.implicitHeight + Math.round(4 * root.s)
          radius: height / 2
          color: detailCard.d && detailCard.d.vrr ? Palette.mix(root.theme.surface, root.theme.accent, 0.18) : root.theme.raised

          Text {
            id: vrrText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: detailCard.d && detailCard.d.vrr ? "VRR · " + root.strings.t("controlCenter.on") : "VRR · " + root.strings.t("controlCenter.off")
            color: detailCard.d && detailCard.d.vrr ? root.theme.foreground : root.theme.secondaryText
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(10 * root.theme.fontScale)
          }
        }

        Rectangle {
          visible: !!detailCard.d && detailCard.d.hdr
          width: hdrText.implicitWidth + Math.round(12 * root.s)
          height: hdrText.implicitHeight + Math.round(4 * root.s)
          radius: height / 2
          color: root.theme.raised

          Text {
            id: hdrText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "HDR"
            color: root.theme.secondaryText
            font.family: root.theme.monoFamily
            font.pixelSize: Math.round(10 * root.theme.fontScale)
          }
        }
      }
    }
  }

  // Docked internal scale conflict notice (native clamshell sync reconciliation).
  Rectangle {
    id: dockedConflictBanner
    objectName: "dockedScaleConflictBanner"
    visible: root.hasDraftChanges && root.dockedScaleConflict
    width: parent.width
    implicitHeight: dockedConflictText.implicitHeight + Math.round(16 * root.s)
    radius: Math.round(12 * root.s)
    color: root.theme.surface
    border.width: 1
    border.color: root.theme.dangerText

    Text {
      id: dockedConflictText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.margins: Math.round(10 * root.s)
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.strings.t("controlCenter.displays.dockedScaleConflict")
      color: root.theme.dangerText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
    }
  }

  // ------------------------------------------------ draft Reset / Apply bar
  Row {
    id: draftActionsRow
    objectName: "displaysDraftActions"
    visible: root.hasDraftChanges && !root.txPendingConfirm
    width: parent.width
    spacing: Math.round(8 * root.s)

    IslandButton {
      id: resetDraftButton
      objectName: "displaysResetButton"
      width: (parent.width - parent.spacing) / 2
      theme: root.theme
      restColor: root.theme.surface
      radius: Math.round(12 * root.s)
      reachSide: 0
      implicitHeight: Math.round(36 * root.s)
      enabled: !root.txBusy
      opacity: enabled ? 1 : 0.55
      showFocus: activeFocus && root.keyboardShown
      activeFocusOnTab: true
      accessibleName: root.strings.t("controlCenter.displays.reset")
      onClicked: function(button) { if (button === Qt.LeftButton) root.resetDraft() }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.resetDraft()
          event.accepted = true
        }
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        textFormat: Text.PlainText
        text: root.strings.t("controlCenter.displays.reset")
        color: root.theme.foreground
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
        font.weight: Font.Medium
      }
    }

    IslandButton {
      id: applyDraftButton
      objectName: "displaysApplyButton"
      width: (parent.width - parent.spacing) / 2
      theme: root.theme
      restColor: root.draftValidation.ok ? root.theme.accent : root.theme.raised
      hoverColor: root.draftValidation.ok ? root.accentHover : root.theme.hover
      pressedColor: root.draftValidation.ok ? root.accentPressed : root.theme.pressed
      radius: Math.round(12 * root.s)
      reachSide: 0
      implicitHeight: Math.round(36 * root.s)
      enabled: root.draftValidation.ok && !root.txBusy
      opacity: enabled ? 1 : 0.55
      showFocus: activeFocus && root.keyboardShown
      activeFocusOnTab: true
      accessibleName: root.strings.t("controlCenter.displays.apply")
      onClicked: function(button) { if (button === Qt.LeftButton) root.applyDraft() }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.applyDraft()
          event.accepted = true
        }
      }

      Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        textFormat: Text.PlainText
        text: root.txState === "applying"
          ? root.strings.t("controlCenter.applying")
          : root.strings.t("controlCenter.displays.apply")
        color: root.draftValidation.ok ? root.theme.accentForeground : root.theme.muted
        font.family: root.theme.textFamily
        font.pixelSize: Math.round(12 * root.theme.fontScale)
        font.weight: Font.DemiBold
      }
    }
  }

  // ------------------------------------------------ global desktop text size (progressive disclosure)
  Rectangle {
    id: textSizeCard
    objectName: "displaysTextSizeCard"
    visible: root.hasDisplays && root.moreOptionsOpen
    width: parent.width
    implicitHeight: textSizeCol.implicitHeight + 2 * root.cardPadding
    radius: Math.round(16 * root.s)
    color: root.theme.surface

    Column {
      id: textSizeCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.cardPadding
      spacing: Math.round(6 * root.s)

      Item {
        width: parent.width
        height: Math.max(tsLabel.implicitHeight, tsVal.implicitHeight)

        Text {
          id: tsLabel
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.strings.t("controlCenter.displays.textSize")
          color: root.theme.secondaryText
          font.family: root.theme.textFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
        }

        Text {
          id: tsVal
          objectName: "displaysTextSizeValue"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.textSizePx + "px"
          color: root.theme.foreground
          font.family: root.theme.monoFamily
          font.pixelSize: Math.round(11 * root.theme.fontScale)
          font.weight: Font.Medium
        }
      }

      Flow {
        width: parent.width
        spacing: Math.round(5 * root.s)

        Repeater {
          model: Displays.TEXT_SIZE_STOPS

          IslandButton {
            id: tsBtn
            required property int modelData
            readonly property bool isCurrent: root.textSizePx === modelData

            objectName: "textSizeChip:" + modelData
            theme: root.theme
            restColor: isCurrent ? root.theme.accent : root.theme.raised
            hoverColor: isCurrent ? root.accentHover : root.theme.hover
            pressedColor: isCurrent ? root.accentPressed : root.theme.pressed
            radius: Math.round(8 * root.s)
            horizontalPadding: Math.round(8 * root.s)
            reachSide: 0
            implicitHeight: Math.round(24 * root.s)
            showFocus: activeFocus && root.keyboardShown
            activeFocusOnTab: true
            accessibleName: root.strings.t("controlCenter.displays.textSize") + " " + modelData + "px"
            onClicked: function(button) {
              if (button === Qt.LeftButton && root.provider && typeof root.provider.setTextSize === "function") {
                root.provider.setTextSize(tsBtn.modelData)
              }
            }

            Text {
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              textFormat: Text.PlainText
              text: tsBtn.modelData + "px"
              color: tsBtn.isCurrent ? root.theme.accentForeground : root.theme.secondaryText
              font.family: root.theme.monoFamily
              font.pixelSize: Math.round(10.5 * root.theme.fontScale)
              font.weight: tsBtn.isCurrent ? Font.DemiBold : Font.Normal
            }
          }
        }
      }
    }
  }

  // Retained native fallback button (covers Mirror/Extend & internal-display disable).
  IslandButton {
    id: nativeFallbackButton
    objectName: "displaysOpenNativePanel"
    visible: root.panelId !== ""
    width: parent.width
    theme: root.theme
    restColor: root.theme.surface
    radius: Math.round(14 * root.s)
    horizontalPadding: root.cardPadding
    contentSpacing: Math.round(10 * root.s)
    implicitHeight: Math.round(38 * root.s)
    active: activeFocus && root.keyboardShown
    activeFocusOnTab: true
    accessibleName: root.strings.t("controlCenter.displays.openPanel")
    onClicked: function(button) { if (button === Qt.LeftButton) root.panelRequested(root.panelId) }
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        root.panelRequested(root.panelId)
        event.accepted = true
      }
    }

    StrokeIcon {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      icon: Icons.displays
      size: Math.round(15 * root.s)
      color: root.theme.secondaryText
    }

    Text {
      anchors.verticalCenter: parent ? parent.verticalCenter : undefined
      width: Math.max(0, nativeFallbackButton.width - 2 * nativeFallbackButton.horizontalPadding - Math.round(31 * root.s) - 2 * nativeFallbackButton.contentSpacing)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.strings.t("controlCenter.displays.openPanel")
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
