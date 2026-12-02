import QtQuick
import QtTest
import Quickshell.Io
import "../../plugin/adapters"
import "../../plugin/theme"
import "../../plugin/widgets"

Item {
  id: scene
  width: 900
  height: 1100

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) {
      var map = {
        "controlCenter": "Control Center",
        "controlCenter.back": "Back",
        "controlCenter.displays": "Displays",
        "controlCenter.displays.builtIn": "Built-in Display",
        "controlCenter.displays.arrangement": "Display arrangement",
        "controlCenter.displays.extended": "Extended",
        "controlCenter.displays.mirrored": "Mirrored",
        "controlCenter.displays.selected": "Selected",
        "controlCenter.displays.disabled": "Disabled",
        "controlCenter.displays.disabledSection": "Disabled displays",
        "controlCenter.displays.logicalArea": "Logical layout",
        "controlCenter.displays.orientation": "Orientation",
        "controlCenter.displays.normal": "Normal",
        "controlCenter.displays.flipped": "Flipped",
        "controlCenter.displays.scale": "Scale",
        "controlCenter.displays.resolution": "Resolution",
        "controlCenter.displays.refreshRate": "Refresh rate",
        "controlCenter.displays.readOnlyHint": "Read-only preview — open Display settings to apply changes.",
        "controlCenter.displays.unavailable": "Display service unavailable",
        "controlCenter.displays.noDisplays": "No displays detected",
        "controlCenter.displays.unavailableHint": "Monitor details will appear here when the compositor reports connected displays.",
        "controlCenter.displays.openPanel": "All display settings",
        "controlCenter.displays.draft": "Draft",
        "controlCenter.displays.customScale": "Custom",
        "controlCenter.displays.setScale": "Set",
        "controlCenter.displays.scaleInvalidNumber": "Enter a scale between 1 and 4 (for example 1.5).",
        "controlCenter.displays.scaleRangeError": "Scale must be between 1× and 4×.",
        "controlCenter.displays.scaleIncompatible": "This scale does not divide the current resolution cleanly.",
        "controlCenter.displays.scaleIncompatibleSuggest": "Incompatible with this resolution — try %1×.",
        "controlCenter.displays.rotation": "Rotation",
        "controlCenter.displays.placeLeft": "Left",
        "controlCenter.displays.placeRight": "Right",
        "controlCenter.displays.placeAbove": "Above",
        "controlCenter.displays.placeBelow": "Below",
        "controlCenter.displays.reset": "Reset",
        "controlCenter.displays.apply": "Apply",
        "controlCenter.displays.keepChanges": "Keep changes",
        "controlCenter.displays.revert": "Revert",
        "controlCenter.displays.confirmPrompt": "Keep these display settings? Reverting in %1s.",
        "controlCenter.displays.saving": "Saving display settings…",
        "controlCenter.displays.reverting": "Reverting display settings…",
        "controlCenter.displays.textSize": "Text size",
        "controlCenter.displays.modeExtend": "Extend",
        "controlCenter.displays.modeMirror": "Mirror",
        "controlCenter.displays.modeSingle": "Single",
        "controlCenter.displays.mirrorSource": "Mirror source",
        "controlCenter.displays.modeNativeHint": "Switching between Extend, Mirror, and Single opens native Display settings.",
        "controlCenter.displays.dockedScaleConflict": "Changing built-in display scale while docked conflicts with native clamshell sync. Use All display settings instead.",
        "controlCenter.brightness": "Brightness",
        "controlCenter.applying": "applying",
        "controlCenter.on": "On",
        "controlCenter.off": "Off",
        "controlCenter.action.open": "Open",
        "controlCenter.unavailable": "Unavailable"
      }
      return map[key] !== undefined ? map[key] : key
    }
  }

  QtObject {
    id: fakeDisplays
    property bool available: true
    property string focusedMonitor: "DP-1"
    property int refreshCount: 0
    property var displays: []
    property int textSizePx: 12
    property string txState: "idle"
    property bool txActive: false
    property int txCountdown: 15
    property string txError: ""
    property var lastPayload: null
    property int applyCount: 0
    property int confirmCount: 0
    property int revertCount: 0
    property var lastBrightnessCall: null
    property int lastTextSizeCall: -1

    function refresh() { refreshCount++ }
    function setDisplayBrightness(name, pct) { lastBrightnessCall = { name: name, percent: pct }; return true }
    function setTextSize(px) { lastTextSizeCall = px; textSizePx = px; return true }
    function applyTransaction(payload) {
      applyCount++
      lastPayload = payload
      txState = "pendingConfirm"
      txCountdown = 15
      return true
    }
    function confirmTransaction() {
      confirmCount++
      txState = "idle"
      return true
    }
    function revertTransaction() {
      revertCount++
      txState = "idle"
      return true
    }
  }

  readonly property var singleInternalFixture: [
    {
      name: "eDP-1",
      make: "Chimei Innolux Corporation",
      model: "0x1521",
      enabled: true,
      focused: true,
      width: 1920,
      height: 1080,
      physicalWidth: 340,
      physicalHeight: 190,
      refreshRate: 144.0,
      scale: 1.25,
      x: 0,
      y: 0,
      transform: 0,
      mirrorOf: "none",
      availableModes: ["1920x1080@144.00Hz", "1920x1080@60.00Hz"],
      brightness: 60,
      vrr: false,
      vrrCapable: true,
      hdr: false
    }
  ]

  readonly property var dualHorizontalFixture: [
    {
      name: "eDP-1",
      make: "Chimei Innolux Corporation",
      model: "0x1521",
      enabled: true,
      focused: false,
      width: 1920,
      height: 1080,
      physicalWidth: 340,
      physicalHeight: 190,
      refreshRate: 144.0,
      scale: 1.25,
      x: 0,
      y: 360,
      transform: 0,
      mirrorOf: "none",
      availableModes: ["1920x1080@144.00Hz", "1920x1080@60.00Hz"],
      brightness: 65
    },
    {
      name: "DP-1",
      make: "Dell Inc.",
      model: "DELL U2723QE",
      enabled: true,
      focused: true,
      width: 3840,
      height: 2160,
      physicalWidth: 600,
      physicalHeight: 340,
      refreshRate: 60.0,
      scale: 1.5,
      x: 1536,
      y: 0,
      transform: 0,
      mirrorOf: "none",
      availableModes: ["3840x2160@60.00Hz", "2560x1440@60.00Hz", "1920x1080@60.00Hz"],
      brightness: 80,
      vrr: true,
      vrrCapable: true,
      hdr: true
    }
  ]

  readonly property var mirroredFixture: [
    {
      name: "eDP-1",
      make: "Chimei Innolux Corporation",
      model: "0x1521",
      enabled: true,
      focused: true,
      width: 1920,
      height: 1080,
      physicalWidth: 340,
      physicalHeight: 190,
      refreshRate: 60.0,
      scale: 1.25,
      x: 0,
      y: 0,
      transform: 0,
      mirrorOf: "none",
      availableModes: ["1920x1080@60.00Hz"],
      brightness: 70
    },
    {
      name: "HDMI-A-1",
      make: "LG Electronics",
      model: "LG TV",
      enabled: true,
      focused: false,
      width: 1920,
      height: 1080,
      physicalWidth: 1200,
      physicalHeight: 680,
      refreshRate: 60.0,
      scale: 1.0,
      x: 0,
      y: 0,
      transform: 0,
      mirrorOf: "eDP-1",
      availableModes: ["1920x1080@60.00Hz"]
    }
  ]

  readonly property var disabledInternalFixture: [
    {
      name: "eDP-1",
      make: "Chimei Innolux Corporation",
      model: "0x1521",
      enabled: false,
      focused: false,
      width: 1920,
      height: 1080,
      refreshRate: 60.0,
      scale: 1.25,
      x: 0,
      y: 0,
      transform: 0,
      mirrorOf: "none",
      availableModes: []
    },
    {
      name: "DP-1",
      make: "Dell Inc.",
      model: "DELL U2723QE",
      enabled: true,
      focused: true,
      width: 3840,
      height: 2160,
      physicalWidth: 600,
      physicalHeight: 340,
      refreshRate: 60.0,
      scale: 1.5,
      x: 0,
      y: 0,
      transform: 0,
      mirrorOf: "none",
      availableModes: ["3840x2160@60.00Hz", "2560x1440@60.00Hz"]
    }
  ]

  property string requestedPanel: ""

  ControlCenterView {
    id: view
    width: preferredWidth
    height: Math.max(460, implicitHeight)
    theme: testTheme
    strings: testStrings
    displays: fakeDisplays
    displaysPanelId: "omarchy.monitor"
    onPanelRequested: function(id) { scene.requestedPanel = id }
  }

  TestCase {
    name: "ControlCenterDisplays"
    when: windowShown

    function find(obj, name) {
      if (!obj) return null
      if (obj.objectName === name) return obj
      var kids = obj.children || []
      for (var i = 0; i < kids.length; i++) {
        var hit = find(kids[i], name)
        if (hit) return hit
      }
      return null
    }

    function init() {
      scene.requestedPanel = ""
      fakeDisplays.available = true
      fakeDisplays.focusedMonitor = "DP-1"
      fakeDisplays.displays = scene.dualHorizontalFixture
      fakeDisplays.refreshCount = 0
      fakeDisplays.txState = "idle"
      fakeDisplays.txActive = false
      fakeDisplays.txCountdown = 15
      fakeDisplays.txError = ""
      fakeDisplays.lastPayload = null
      fakeDisplays.applyCount = 0
      fakeDisplays.confirmCount = 0
      fakeDisplays.revertCount = 0
      fakeDisplays.lastBrightnessCall = null
      fakeDisplays.lastTextSizeCall = -1
      fakeDisplays.textSizePx = 12
      view.reset()
      wait(10)
    }

    function test_navigation_and_selection_dual_monitors() {
      view.showDisplays(null)
      compare(view.page, "displays")
      verify(fakeDisplays.refreshCount >= 1)
      verify(view.preferredWidth >= 380)

      var pageTitle = find(view, "pageTitle")
      compare(pageTitle.text, "Displays")

      var title = find(view, "selectedDisplayTitle")
      var connector = find(view, "selectedDisplayConnector")
      compare(title.text, "DELL U2723QE")
      compare(connector.text, "DP-1")

      var edpRect = find(view, "displayRect:eDP-1")
      var dpRect = find(view, "displayRect:DP-1")
      verify(edpRect !== null)
      verify(dpRect !== null)
      // DP-1 (2560x1440 logical) renders wider and to the right of eDP-1 (1536x864 logical).
      verify(dpRect.width > edpRect.width)
      verify(dpRect.x > edpRect.x)

      // Pointer selection switches selected display cleanly.
      mouseClick(edpRect)
      compare(title.text, "Built-in Display")
      compare(connector.text, "eDP-1")

      // Keyboard selection on DP-1 rect switches back.
      dpRect.forceActiveFocus()
      keyClick(Qt.Key_Space)
      compare(title.text, "DELL U2723QE")
      compare(connector.text, "DP-1")
    }

    function test_mirrored_and_disabled_displays() {
      fakeDisplays.focusedMonitor = "eDP-1"
      fakeDisplays.displays = scene.mirroredFixture
      view.showDisplays(null)
      wait(10)

      var modeBadge = find(view, "displaysArrangementMode")
      verify(modeBadge.visible)
      verify(find(view, "displayRect:eDP-1") !== null)
      verify(find(view, "displayRect:HDMI-A-1") === null)

      fakeDisplays.focusedMonitor = "DP-1"
      fakeDisplays.displays = scene.disabledInternalFixture
      wait(10)

      var disabledSec = find(view, "disabledDisplaysSection")
      verify(disabledSec.visible)
      var disabledBtn = find(view, "disabledDisplay:eDP-1")
      verify(disabledBtn !== null)
      mouseClick(disabledBtn)
      compare(find(view, "selectedDisplayConnector").text, "eDP-1")
      compare(find(view, "selectedDisplaySpecs").text, "Disabled")
    }

    function test_unavailable_and_empty_states() {
      fakeDisplays.available = false
      fakeDisplays.displays = []
      view.showDisplays(null)
      wait(10)

      verify(find(view, "displaysUnavailableCard").visible)
      verify(!find(view, "displaysCanvasCard").visible)
      compare(find(view, "displaysUnavailableTitle").text, "Display service unavailable")

      fakeDisplays.available = true
      fakeDisplays.displays = []
      wait(10)
      verify(find(view, "displaysUnavailableCard").visible)
      compare(find(view, "displaysUnavailableTitle").text, "No displays detected")
    }

    function test_retained_native_fallback_and_escape() {
      view.showDisplays(null)
      wait(10)

      var fallbackBtn = find(view, "displaysOpenNativePanel")
      verify(fallbackBtn !== null)
      verify(fallbackBtn.visible)
      mouseClick(fallbackBtn)
      compare(scene.requestedPanel, "omarchy.monitor")

      // Escape returns to main dashboard.
      view.forceActiveFocus()
      keyClick(Qt.Key_Escape)
      compare(view.page, "main")
    }

    function test_custom_scale_draft_apply_confirm_and_escape_revert() {
      view.showDisplays(null)
      wait(10)

      // Active non-preset 1.5x chip must be present for DP-1.
      var chip15 = find(view, "scaleChip:1.5")
      verify(chip15 !== null, "active non-preset 1.5x chip must be rendered")

      // Open Custom scale editor and test invalid input (1.37) -> Set disabled & error visible.
      var customToggle = find(view, "customScaleToggle")
      verify(customToggle !== null)
      mouseClick(customToggle)
      wait(10)
      var page = find(view, "displaysPage")
      page.customScaleInputText = "1.37"
      wait(10)
      var errText = find(view, "customScaleError")
      var setBtn = find(view, "customScaleApplyButton")
      verify(errText.visible)
      verify(!setBtn.enabled)

      // Valid custom scale (2) enables Set and puts page into Draft state without applying yet.
      page.customScaleInputText = "2"
      wait(10)
      verify(!errText.visible)
      verify(setBtn.enabled)
      mouseClick(setBtn)
      wait(10)
      verify(find(view, "displaysDraftBadge").visible)
      compare(fakeDisplays.applyCount, 0)

      // Reset clears draft with zero side effects.
      var resetBtn = find(view, "displaysResetButton")
      verify(resetBtn.visible)
      mouseClick(resetBtn)
      wait(10)
      verify(!find(view, "displaysDraftBadge").visible)
      compare(fakeDisplays.applyCount, 0)

      // Refresh rate chips are visible in primary monitor settings for eDP-1 (no More options click needed).
      mouseClick(find(view, "displayRect:eDP-1"))
      wait(10)
      verify(find(view, "refreshChip:144") !== null && find(view, "refreshChip:144").visible)
      verify(find(view, "refreshChip:60") !== null && find(view, "refreshChip:60").visible)
      mouseClick(find(view, "displayRect:DP-1"))
      wait(10)
      // Redundant permanent rotation and placement buttons are removed in favor of native-first interactions.
      compare(find(view, "rotationChip:90"), null)
      compare(find(view, "displaysPlaceRow"), null)
      verify(find(view, "displaysArrangementHint") !== null && find(view, "displaysArrangementHint").visible)

      // Make a draft rotation edit via right-click contextual menu (draft-only) -> Apply -> Escape triggers Revert.
      var dpRect = find(view, "displayRect:DP-1")
      verify(dpRect !== null && dpRect.visible)
      mouseClick(dpRect, dpRect.width / 2, dpRect.height / 2, Qt.RightButton)
      wait(10)
      var rotMenu = find(view, "displaysRotateMenu")
      verify(rotMenu !== null && rotMenu.visible)
      compare(fakeDisplays.applyCount, 0, "opening rotate menu never mutates live displays")
      var rotOpt90 = find(view, "rotateMenuOption:90")
      verify(rotOpt90 !== null && rotOpt90.visible)
      mouseClick(rotOpt90)
      wait(10)
      verify(!rotMenu.visible)
      compare(fakeDisplays.applyCount, 0, "selecting rotation in menu only updates draft")
      verify(find(view, "displaysDraftBadge").visible)

      var applyBtn = find(view, "displaysApplyButton")
      verify(applyBtn.visible && applyBtn.enabled)
      waitForRendering(applyBtn)
      mouseClick(applyBtn)
      wait(20)
      compare(fakeDisplays.applyCount, 1)
      verify(find(view, "displaysConfirmBanner").visible)

      view.forceActiveFocus()
      keyClick(Qt.Key_Escape)
      wait(10)
      compare(fakeDisplays.revertCount, 1)
      compare(view.page, "displays")

      // Clicking Mirror or Single delegates cleanly to native Display settings (Finding #2).
      scene.requestedPanel = ""
      mouseClick(find(view, "displayMode:mirror"))
      wait(10)
      compare(scene.requestedPanel, "omarchy.monitor")
      verify(!find(view, "displaysDraftBadge").visible)

      // Changing internal eDP-1 scale while docked surfaces conflict banner & blocks Apply (Finding #5).
      mouseClick(find(view, "displayRect:eDP-1"))
      wait(10)
      mouseClick(find(view, "scaleChip:1.6"))
      wait(10)
      verify(find(view, "dockedScaleConflictBanner").visible)
      verify(!find(view, "displaysApplyButton").enabled)
      mouseClick(find(view, "displaysResetButton"))
      wait(10)
      mouseClick(find(view, "displayRect:DP-1"))
      wait(10)

      // Apply again via R keyboard rotate menu and Keep changes.
      find(view, "displayRect:DP-1").forceActiveFocus()
      keyClick(Qt.Key_R)
      wait(10)
      verify(rotMenu.visible)
      keyClick(Qt.Key_Down)
      wait(10)
      compare(page.rotateMenuIndex, 1)
      keyClick(Qt.Key_Return)
      wait(10)
      verify(!rotMenu.visible)
      verify(find(view, "displaysDraftBadge").visible)
      var applyBtn2 = find(view, "displaysApplyButton")
      waitForRendering(applyBtn2)
      mouseClick(applyBtn2)
      wait(20)
      compare(fakeDisplays.applyCount, 2)
      var keepBtn2 = find(view, "displaysKeepButton")
      waitForRendering(keepBtn2)
      mouseClick(keepBtn2)
      wait(20)
      compare(fakeDisplays.confirmCount, 1)

      // Global text size follows refresh rate and bypasses monitor transactions.
      compare(find(view, "moreDisplayOptionsToggle"), null)
      var textSize = find(view, "displaysTextSizeGroup")
      var refresh = find(view, "selectedDisplayRefresh")
      verify(textSize.visible)
      verify(textSize.y > refresh.mapToItem(textSize.parent, 0, 0).y)
      var ts16 = find(view, "textSizeChip:16")
      mouseClick(ts16)
      wait(10)
      compare(fakeDisplays.lastTextSizeCall, 16)
      var ts12 = find(view, "textSizeChip:12")
      ts12.forceActiveFocus()
      keyClick(Qt.Key_Return)
      compare(fakeDisplays.lastTextSizeCall, 12)
      compare(fakeDisplays.applyCount, 2)
      compare(fakeDisplays.confirmCount, 1)
      verify(!find(view, "displaysDraftBadge").visible)
    }

    function test_cc79_interactions_contrast_keyboard_and_transient_errors() {
      fakeDisplays.displays = dualHorizontalFixture
      fakeDisplays.focusedMonitor = "DP-1"
      view.showDisplays()
      wait(20)
      var page = find(view, "displaysPage")
      verify(page !== null)

      // 1) Adjacent chips have zero reachSide overhang, accent chips preserve accent hover/pressed contrast.
      var scale15 = find(view, "scaleChip:1.5")
      var scale2 = find(view, "scaleChip:2")
      verify(scale15 !== null && scale2 !== null)
      compare(scale15.reachSide, 0)
      compare(scale2.reachSide, 0)
      verify(!Qt.colorEqual(scale15.hoverColor, testTheme.hover), "selected accent chip keeps accent hover tint")
      verify(!Qt.colorEqual(scale15.pressedColor, testTheme.pressed), "selected accent chip keeps accent pressed tint")

      // Keyboard focus uses focusRing (showFocus), not pressed-state fill (active).
      view.keyboardShown = true
      scale15.forceActiveFocus()
      wait(10)
      compare(scale15.showFocus, true)
      compare(scale15.active, false)

      // Keep changes button also preserves accent hover/pressed tokens and focusRing.
      var keepBtn = find(view, "displaysKeepButton")
      verify(keepBtn !== null)
      verify(!Qt.colorEqual(keepBtn.hoverColor, testTheme.hover))
      verify(!Qt.colorEqual(keepBtn.pressedColor, testTheme.pressed))

      // 2) Hovering a chip then locking edits clears hover immediately (no stale hover on disabled controls).
      mouseMove(scale2, scale2.width / 2, scale2.height / 2)
      wait(10)
      compare(scale2.hovered, true)
      fakeDisplays.txState = "applying"
      fakeDisplays.txActive = true
      wait(10)
      compare(scale2.enabled, false)
      compare(scale2.hovered, false, "disabled chip must not retain stale hover")
      fakeDisplays.txState = "idle"
      fakeDisplays.txActive = false
      wait(10)

      // 3) Contextual rotation menu Escape precedence: Escape closes menu without leaving Displays.
      var dpRect = find(view, "displayRect:DP-1")
      dpRect.forceActiveFocus()
      keyClick(Qt.Key_R)
      wait(10)
      var rotMenu = find(view, "displaysRotateMenu")
      verify(rotMenu.visible)
      keyClick(Qt.Key_Escape)
      wait(10)
      verify(!rotMenu.visible, "Escape closes contextual rotation menu first")
      compare(view.page, "displays", "Escape from rotate menu keeps Displays page open")
      compare(fakeDisplays.applyCount, 0)

      // 4) Directional placement shortcuts (Ctrl+Left / Ctrl+H) modify draft only.
      find(view, "displayRect:DP-1").forceActiveFocus()
      keyClick(Qt.Key_Left, Qt.ControlModifier)
      wait(10)
      verify(find(view, "displaysDraftBadge").visible, "Ctrl+Left updates arrangement draft")
      compare(fakeDisplays.applyCount, 0, "Ctrl+Left never mutates live displays")
      page.resetDraft()
      wait(10)
      find(view, "displayRect:DP-1").forceActiveFocus()
      keyClick(Qt.Key_K, Qt.ControlModifier)
      wait(10)
      verify(find(view, "displaysDraftBadge").visible, "Ctrl+K updates arrangement draft")
      compare(fakeDisplays.applyCount, 0)
      page.resetDraft()
      wait(10)

      // 5) Transient recoverable error auto-dismisses & supports manual dismiss; critical errors persist.
      page.errorDismissMs = 120
      fakeDisplays.txState = "failed"
      fakeDisplays.txActive = false
      fakeDisplays.txError = "Temporary readback mismatch"
      wait(20)
      var errBanner = find(view, "displaysTxErrorBanner")
      var dismissBtn = find(view, "displaysTxErrorDismiss")
      verify(errBanner.visible)
      verify(dismissBtn.visible)
      // Manual dismiss hides banner without altering txState or unlocking anything unsafe.
      mouseClick(dismissBtn)
      wait(10)
      verify(!errBanner.visible)
      compare(fakeDisplays.txState, "failed")

      // New recoverable error restarts timer and auto-dismisses.
      fakeDisplays.txError = "Second temporary failure"
      wait(20)
      verify(errBanner.visible)
      tryCompare(errBanner, "visible", false, 600)

      // Critical / unknown error persists and cannot be dismissed.
      fakeDisplays.txState = "unknown"
      fakeDisplays.txActive = true
      fakeDisplays.txError = "Backend status unknown"
      wait(200)
      verify(errBanner.visible, "critical unknown error must not auto-dismiss")
      verify(!dismissBtn.visible, "critical error must not offer manual dismiss")
      compare(page.editsLocked, true)
    }
  }

  Component {
    id: realAdapterComponent
    DisplaysAdapter {
      active: false
      txHelperPath: "/mock/display-tx.sh"
      commandLimit: 200
      txObservationLimit: 400
    }
  }

  Component {
    id: boundDisplaysPageComponent
    ControlCenterDisplaysPage {
      width: 396
      theme: testTheme
      strings: testStrings
    }
  }

  TestCase {
    name: "DisplaysAdapterReconciliation"
    when: windowShown

    property var adapter: null
    property var page: null

    function init() {
      ProcessTrap.clear()
      adapter = createTemporaryObject(realAdapterComponent, scene, {})
      verify(adapter !== null)
      page = createTemporaryObject(boundDisplaysPageComponent, scene, { provider: adapter })
      verify(page !== null)
    }

    function cleanup() {
      if (page) { page.destroy(); page = null }
      if (adapter) { adapter.destroy(); adapter = null }
      wait(0)
    }

    function lastTxProc(subcmd) {
      var list = ProcessTrap.log
      for (var i = list.length - 1; i >= 0; i--) {
        var p = list[i]
        var cmd = ProcessTrap.commands[i] || []
        if (p && cmd[0] === "/bin/bash" && cmd[1] === "/mock/display-tx.sh"
            && (!subcmd || cmd[2] === subcmd)) {
          return p
        }
      }
      return null
    }

    function answerMonitorState() {
      var sp = ProcessTrap.lastOf("omarchy-monitor-state")
      if (sp && sp.running) {
        sp.stdout.text = "DP-1\n0\n0\n\n\nfalse\n50\n1.5\nfalse\n"
        sp.testExit(0)
      }
    }

    function activateAndSettleIdle() {
      adapter.active = true
      tryVerify(function() { var p = lastTxProc("status"); return p !== null && p.running }, 1000)
      var st = lastTxProc("status")
      st.stdout.text = JSON.stringify({ ok: true, active: false })
      st.testExit(0)
      answerMonitorState()
      tryCompare(adapter, "txState", "idle", 1000)
      compare(adapter.txActive, false)
      compare(page.editsLocked, false)
    }

    function test_panel_dismissal_and_reopen_during_inflight_apply() {
      activateAndSettleIdle()

      var ok = adapter.applyTransaction({ txId: "tx-ui-apply-1", timeoutSeconds: 15, targets: [{ name: "DP-1" }] })
      verify(ok)
      compare(adapter.txState, "applying")
      compare(page.editsLocked, true)
      var ap = lastTxProc("apply")
      verify(ap !== null && ap.running)

      // Dismiss panel while apply is in-flight: must NOT kill txProc.
      adapter.active = false
      wait(20)
      verify(ap.running, "panel dismissal must not terminate in-flight apply")

      // Complete apply while panel is closed.
      var futureEpoch = Math.floor(Date.now() / 1000) + 30
      ap.stdout.text = JSON.stringify({ ok: true, action: "applied", txId: "tx-ui-apply-1", deadlineEpoch: futureEpoch, timeoutSeconds: 15 })
      ap.testExit(0)
      wait(10)
      compare(adapter.txState, "pendingConfirm")
      compare(adapter.txActive, true)
      compare(adapter.txId, "tx-ui-apply-1")

      // Reopen panel: reconcileStatus must run and confirm backend pending_confirm.
      var countBefore = ProcessTrap.commands.length
      adapter.active = true
      tryVerify(function() { return ProcessTrap.commands.length > countBefore && lastTxProc("status") !== null && lastTxProc("status").running }, 1000)
      var st = lastTxProc("status")
      st.stdout.text = JSON.stringify({ ok: true, active: true, txId: "tx-ui-apply-1", status: "pending_confirm", deadlineEpoch: futureEpoch, timeoutSeconds: 15 })
      st.testExit(0)
      answerMonitorState()
      compare(adapter.txState, "pendingConfirm")
      compare(adapter.txActive, true)
      compare(page.editsLocked, true)
    }

    function test_panel_dismissal_and_reopen_during_inflight_confirm_and_revert() {
      activateAndSettleIdle()

      // 1) In-flight confirm completes while panel is closed.
      adapter.txState = "pendingConfirm"
      adapter.txActive = true
      adapter.txId = "tx-ui-confirm-1"
      verify(adapter.confirmTransaction())
      compare(adapter.txState, "confirming")
      var cp = lastTxProc("confirm")
      verify(cp !== null && cp.running)

      adapter.active = false
      wait(20)
      verify(cp.running, "panel dismissal must not terminate in-flight confirm")

      cp.stdout.text = JSON.stringify({ ok: true, action: "confirmed", txId: "tx-ui-confirm-1" })
      cp.testExit(0)
      wait(10)
      compare(adapter.txState, "idle")
      compare(adapter.txActive, false)

      // Reopen panel: reconcileStatus runs and keeps unlocked idle state (not wedged).
      var countBefore = ProcessTrap.commands.length
      adapter.active = true
      tryVerify(function() { return ProcessTrap.commands.length > countBefore && lastTxProc("status") !== null && lastTxProc("status").running }, 1000)
      var st1 = lastTxProc("status")
      st1.stdout.text = JSON.stringify({ ok: true, active: false })
      st1.testExit(0)
      answerMonitorState()
      compare(adapter.txState, "idle")
      compare(page.editsLocked, false)

      // 2) In-flight revert completes while panel is closed.
      adapter.txState = "pendingConfirm"
      adapter.txActive = true
      adapter.txId = "tx-ui-revert-1"
      verify(adapter.revertTransaction())
      compare(adapter.txState, "reverting")
      var rp = lastTxProc("revert")
      verify(rp !== null && rp.running)

      adapter.active = false
      wait(20)
      verify(rp.running, "panel dismissal must not terminate in-flight revert")

      rp.stdout.text = JSON.stringify({ ok: true, action: "reverted", txId: "tx-ui-revert-1", reason: "manual" })
      rp.testExit(0)
      wait(10)
      compare(adapter.txState, "idle")
      compare(adapter.txActive, false)

      countBefore = ProcessTrap.commands.length
      adapter.active = true
      tryVerify(function() { return ProcessTrap.commands.length > countBefore && lastTxProc("status") !== null && lastTxProc("status").running }, 1000)
      var st2 = lastTxProc("status")
      st2.stdout.text = JSON.stringify({ ok: true, active: false })
      st2.testExit(0)
      answerMonitorState()
      compare(adapter.txState, "idle")
      compare(page.editsLocked, false)
    }

    function test_unknown_and_active_backend_status_keeps_editing_locked() {
      adapter.active = true
      tryVerify(function() { var p = lastTxProc("status"); return p !== null && p.running }, 1000)
      var stFail = lastTxProc("status")
      stFail.stdout.text = JSON.stringify({ ok: false, code: "lock-busy", message: "Lock busy" })
      stFail.testExit(1)
      answerMonitorState()
      compare(adapter.txState, "unknown")
      compare(page.editsLocked, true)
      compare(adapter.applyTransaction({ txId: "tx-blocked", timeoutSeconds: 15, targets: [{ name: "DP-1" }] }), false)

      // Backend reports active revert_failed: editing remains locked.
      adapter.reconcileStatus()
      var stRevFail = lastTxProc("status")
      verify(stRevFail !== null && stRevFail.running)
      stRevFail.stdout.text = JSON.stringify({ ok: true, active: true, txId: "tx-stuck-1", status: "revert_failed" })
      stRevFail.testExit(0)
      compare(adapter.txState, "failed")
      compare(adapter.txActive, true)
      compare(page.editsLocked, true)
      compare(adapter.applyTransaction({ txId: "tx-blocked-2", timeoutSeconds: 15, targets: [{ name: "DP-1" }] }), false)

      // After manual recovery succeeds externally, status returns active:false -> unlocks cleanly.
      adapter.reconcileStatus()
      var stClean = lastTxProc("status")
      verify(stClean !== null && stClean.running)
      stClean.stdout.text = JSON.stringify({ ok: true, active: false })
      stClean.testExit(0)
      compare(adapter.txState, "idle")
      compare(adapter.txActive, false)
      compare(page.editsLocked, false)
    }

    function test_observation_timeout_preserves_inflight_mutation_and_reconciles() {
      adapter.txObservationLimit = 40
      activateAndSettleIdle()

      verify(adapter.applyTransaction({ txId: "tx-slow-1", timeoutSeconds: 15, targets: [{ name: "DP-1" }] }))
      var ap = lastTxProc("apply")
      verify(ap !== null && ap.running)

      // Wait past txObservationLimit: txProc MUST still be running (never killed).
      tryCompare(adapter, "txObservationTimedOut", true, 1000)
      verify(ap.running, "observation timeout must not terminate legitimate in-flight mutation")
      compare(adapter.txState, "unknown")
      compare(adapter.txActive, true)
      compare(page.editsLocked, true)

      // Now the backend helper finishes and reports authoritative state.
      var futureEpoch = Math.floor(Date.now() / 1000) + 30
      var countBefore = ProcessTrap.commands.length
      ap.stdout.text = JSON.stringify({ ok: true, action: "applied", txId: "tx-slow-1", deadlineEpoch: futureEpoch, timeoutSeconds: 15 })
      ap.testExit(0)

      compare(adapter.txObservationTimedOut, false)
      compare(adapter.txState, "pendingConfirm")
      compare(adapter.txActive, true)

      // Refresh triggers authoritative status reconciliation.
      tryVerify(function() { return ProcessTrap.commands.length > countBefore && lastTxProc("status") !== null && lastTxProc("status").running }, 1000)
      var st = lastTxProc("status")
      st.stdout.text = JSON.stringify({ ok: true, active: true, txId: "tx-slow-1", status: "pending_confirm", deadlineEpoch: futureEpoch, timeoutSeconds: 15 })
      st.testExit(0)
      answerMonitorState()
      compare(adapter.txState, "pendingConfirm")
      compare(adapter.txActive, true)
    }

    function findIn(obj, name) {
      if (!obj) return null
      if (obj.objectName === name) return obj
      var kids = obj.children || []
      for (var i = 0; i < kids.length; i++) {
        var hit = findIn(kids[i], name)
        if (hit) return hit
      }
      return null
    }

    // An Omarchy without the persist helpers (4.5): the helper refuses before
    // touching a monitor; the page shows the translated refusal, issues no
    // further transaction command, stays editable, and Display settings is
    // still one click away. A later failure shows its own message again.
    function test_persist_unsupported_refusal_is_translated_and_native_settings_stay_reachable() {
      activateAndSettleIdle()
      page.panelId = "omarchy.monitor"
      var requested = []
      page.panelRequested.connect(function(id) { requested.push(id) })

      verify(adapter.applyTransaction({ txId: "tx-ui-persist-1", timeoutSeconds: 15, targets: [{ name: "DP-1" }] }))
      var ap = lastTxProc("apply")
      verify(ap !== null && ap.running)
      ap.stdout.text = JSON.stringify({ ok: false, code: "persist-unsupported", message: "This Omarchy version cannot save display changes; use native Display settings" })
      ap.testExit(1)
      tryCompare(adapter, "txState", "failed", 1000)
      compare(adapter.txActive, false)
      // The helper reports nothing pending; the refusal stays on screen.
      tryVerify(function() { var s = lastTxProc("status"); return s !== null && s.running }, 1000)
      var st = lastTxProc("status")
      st.stdout.text = JSON.stringify({ ok: true, active: false })
      st.testExit(0)
      tryCompare(adapter, "txReconciling", false, 1000)
      compare(adapter.txState, "failed")
      compare(adapter.txErrorCode, "persist-unsupported")
      compare(page.txErrorText, "controlCenter.displays.persistUnsupported")
      var banner = findIn(page, "displaysTxErrorBanner")
      verify(banner !== null && banner.visible)
      compare(banner.Accessible.name, "controlCenter.displays.persistUnsupported")
      compare(page.editsLocked, false)
      for (var i = 0; i < ProcessTrap.commands.length; i++) {
        var cmd = ProcessTrap.commands[i] || []
        verify(!(cmd[1] === "/mock/display-tx.sh" && (cmd[2] === "confirm" || cmd[2] === "revert")), "no confirm or revert after a refusal")
      }

      var fallback = findIn(page, "displaysOpenNativePanel")
      verify(fallback !== null && fallback.visible && fallback.enabled && fallback.activeFocusOnTab)
      // Keyboard activation (the pointer path is test_retained_native_fallback_and_escape).
      fallback.forceActiveFocus()
      keyClick(Qt.Key_Return)
      compare(requested, ["omarchy.monitor"])

      verify(adapter.applyTransaction({ txId: "tx-ui-persist-2", timeoutSeconds: 15, targets: [{ name: "DP-1" }] }))
      var ap2 = lastTxProc("apply")
      ap2.stdout.text = JSON.stringify({ ok: false, code: "invalid-target-or-mode", message: "Target display is disconnected" })
      ap2.testExit(1)
      tryCompare(adapter, "txErrorCode", "invalid-target-or-mode", 1000)
      tryVerify(function() { var s = lastTxProc("status"); return s !== null && s.running }, 1000)
      var st2 = lastTxProc("status")
      st2.stdout.text = JSON.stringify({ ok: true, active: false })
      st2.testExit(0)
      tryCompare(adapter, "txReconciling", false, 1000)
      compare(page.txErrorText, "Target display is disconnected")
      adapter.txError = ""
      compare(adapter.txErrorCode, "")
    }
  }
}
