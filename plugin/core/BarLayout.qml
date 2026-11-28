pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import "../geometry/Layout.mjs" as Layout
import "../adapters"
import "../widgets"
import "../components"

// The islands of the bar on one output and their layout, in surface
// coordinates. BarSurface hosts it in its PanelWindow, which adds the window,
// the input mask over the hit areas below and the tooltip; this Item holds
// everything that decides where each island goes, so the production layout
// also runs offscreen (tests/fixtures/native-indicators).
Item {
  id: root

  required property var bar
  // The output this layout is for (a Quickshell screen), or null.
  property var screen: null

  readonly property var theme: bar.theme
  readonly property var m: theme.m
  readonly property string edge: bar.position
  readonly property string screenName: screen ? String(screen.name || "") : ""
  // This output's backlight, read while the Control Center is enabled
  // (nothing for an output without one).
  readonly property BrightnessAdapter brightness: BrightnessAdapter {
    active: root.bar.settings.controlCenter
    output: root.screenName
  }
  readonly property real screenWidth: screen ? screen.width : 0
  readonly property real islandY: Layout.islandY(edge, height, m)
  readonly property var reach: Layout.buttonReach(edge, m)

  // The pointer targets BarSurface puts in its input mask.
  readonly property Item launcherHitArea: launcherHit
  readonly property Item titleHitArea: titleHit
  readonly property Item clockHitArea: clockHit
  readonly property Item mediaHitArea: mediaHit
  readonly property Item hostedHitArea: hostedHit
  // Anchors a hosted widget's tooltip can be matched against.
  readonly property Item hostedIsland: hosted

  WorkspacesAdapter {
    id: workspaceState
    screen: root.screen
  }

  ActiveWindowAdapter {
    id: windowState
    screen: root.screen
  }

  // ------------------------------------------------------------ tiers
  //
  // Measured, not looked up: each tier's fixed islands must fit beside the
  // clock (geometry/Layout.mjs). The hosted island and the left island do not
  // change between tiers; the clock does, and the title takes what is left.

  readonly property real leftWidth: launcher.implicitWidth
  readonly property real hostedWidth: hosted.empty ? 0 : hosted.implicitWidth
  // The media island is reserved at its minimum expanded width in full tier so
  // optional media metadata can yield gracefully during transient tray
  // expansion before forcing a bar-wide tier drop.
  function rightFor(forTier) {
    var media = bar.settings.showMedia ? mediaIsland.demandFor(forTier === "full" ? "compact" : forTier) : 0
    return hostedWidth + (media > 0 && hostedWidth > 0 ? m.groupGap : 0) + media
  }
  readonly property bool titleWanted: bar.settings.showTitle

  // Tier selection reserves the clock's expanded width (maxDemandFor) so
  // hovering the clock or opening the calendar never flips the tier under the
  // pointer, while titleMaxWidth uses the active width so the title island
  // reclaims idle space and yields cleanly when the clock expands.
  readonly property var demands: ({
    full: { center: clock.maxDemandFor("full"), leftFixed: leftWidth + m.groupGap, titleMin: titleWanted ? m.titleMin : 0, rightFixed: rightFor("full") },
    compact: { center: clock.maxDemandFor("compact"), leftFixed: leftWidth + m.groupGap, titleMin: titleWanted ? m.titleMin : 0, rightFixed: rightFor("compact") },
    minimal: { center: clock.maxDemandFor("minimal"), leftFixed: leftWidth, titleMin: 0, rightFixed: rightFor("minimal") }
  })

  property string autoTier: "full"
  property var observedTierSlack: ({})
  property string _slackKey: ""
  readonly property string tier: bar.settings.tier === "auto" ? autoTier : bar.settings.tier

  function updateTier() {
    if (root.screenWidth <= 0) return
    var key = root.screenWidth + ":" + root.bar.clockFormat
    if (root._slackKey !== key) {
      root._slackKey = key
      root.observedTierSlack = ({})
    }
    var next = Layout.chooseTier(root.screenWidth, root.demands, root.m, root.autoTier, root.observedTierSlack)
    root.autoTier = next
    var currentFit = Layout.fit(root.screenWidth, root.demands[next], root.m)
    if (currentFit.fits) {
      var prevPeak = root.observedTierSlack[next]
      if (prevPeak === undefined || currentFit.slack > prevPeak) {
        var updated = ({})
        for (var k in root.observedTierSlack) updated[k] = root.observedTierSlack[k]
        updated[next] = currentFit.slack
        root.observedTierSlack = updated
      }
    }
  }

  onDemandsChanged: Qt.callLater(root.updateTier)
  onScreenWidthChanged: Qt.callLater(root.updateTier)

  // Space remaining on the right side between the hosted island and the
  // centred clock, so MediaIsland yields optional metadata smoothly when the
  // tray expands and restores it when the tray collapses.
  readonly property real mediaAvailableWidth: screenWidth > 0
    ? Math.max(0, Math.floor(Layout.sideBudget(screenWidth, clock.maxDemandFor(tier), m) - hostedWidth - (hostedWidth > 0 ? m.groupGap : 0)))
    : -1

  // Actual visible right-group width (not expanded-media reservation), so
  // ClockIsland only constrains when a visible right-side island would
  // actually encroach on the centred clock.
  readonly property real actualRightWidth: hostedWidth + (mediaIsland.visible ? (hostedWidth > 0 ? m.groupGap : 0) + mediaIsland.implicitWidth : 0)
  readonly property real clockAvailableWidth: screenWidth > 0
    ? Layout.maxCenterWidth(screenWidth, leftWidth, actualRightWidth, m)
    : -1
  readonly property real activeClockWidth: {
    var natural = clock.demandFor(tier)
    var capped = clockAvailableWidth >= 0 ? Math.min(natural, clockAvailableWidth) : natural
    return Math.max(capped, Math.ceil(clock.implicitWidth))
  }
  readonly property real titleMaxWidth: titleWanted
    ? Layout.titleWidth(tier, screenWidth, { center: activeClockWidth, leftFixed: demands[tier].leftFixed }, m)
    : 0

  // -------------------------------------------------------------- islands

  Row {
    id: leftGroup

    x: root.m.sideMargin
    y: root.islandY
    spacing: root.m.groupGap

    LauncherIsland {
      id: launcher

      theme: root.theme
      workspaces: workspaceState
      strings: root.bar.strings
      reach: root.reach
      iconStyle: root.bar.settings.launcherIcon
      onLauncherClicked: function(button) { root.bar.launcherClicked(button) }
    }

    TitleIsland {
      id: title

      theme: root.theme
      window: windowState
      strings: root.bar.strings
      maximumWidth: root.titleMaxWidth
      iconStyle: root.bar.settings.titleIcon
    }
  }

  ClockIsland {
    id: clock

    theme: root.theme
    strings: root.bar.strings
    tier: root.tier
    timeFormat: root.bar.clockFormat
    weekStartDay: root.bar.clockWeekStartDay
    maximumWidth: root.clockAvailableWidth
    bar: root.bar.nativeBar
    localeTag: root.bar.localeTag
    reach: root.reach
    x: Math.round((root.width - width) / 2)
    y: root.islandY
    onCycleFormatRequested: root.bar.cycleClockFormat()
    onTimezoneRequested: root.bar.openTimezoneSelector()
  }

  // Anchored to the right edge: the media island grows toward the clock and
  // the hosted island never moves.
  Row {
    id: rightGroup

    x: root.width - root.m.sideMargin - width
    y: root.islandY
    spacing: root.m.groupGap

    MediaIsland {
      id: mediaIsland

      theme: root.theme
      service: root.bar.mediaService
      strings: root.bar.strings
      tier: root.tier
      equalizer: root.bar.settings.mediaEqualizer
      maximumWidth: root.mediaAvailableWidth
      reach: root.reach
      // Hyprland's focused workspace, read without taking focus.
      focusKey: Hyprland.focusedWorkspace ? String(Hyprland.focusedWorkspace.id) : ""
    }

    HostedIsland {
      id: hosted

      theme: root.theme
      entries: root.bar.hostedPresentation
      hosting: root.bar.hosting
      registry: root.bar.barWidgetRegistry
      screenName: root.screenName
      dynamicIndicators: root.bar.settings.controlCenter
      // The whole output: the island is anchored by its right edge.
      availableWidth: root.width > 0 ? root.width - 2 * root.m.sideMargin : -1
      control: root.bar.settings.controlCenter ? controlCenterEntry : null
      trailing: root.bar.settings.controlCenter ? batteryEntry : null
      replacedIds: root.bar.replacedHostedIds
    }
  }

  Component {
    id: controlCenterEntry

    ControlCenterButton {
      theme: root.theme
      strings: root.bar.strings
      bar: root.bar.nativeBar
      services: root.bar.controlCenterServices
      links: root.bar.controlCenterLinks
      audioSink: root.bar.audioOutput.sink
      audioManager: root.bar.audioManager
      audioPanelId: root.bar.controlCenterAudioPanelId
      wifi: root.bar.connectivity.wifi
      bluetooth: root.bar.connectivity.bluetooth
      wifiPanelId: root.bar.controlCenterWifiPanelId
      bluetoothPanelId: root.bar.controlCenterBluetoothPanelId
      powerPanelId: root.bar.controlCenterPowerPanelId
      displays: root.bar.displaysAdapter
      displaysPanelId: root.bar.controlCenterDisplaysPanelId
      powerProfile: root.bar.powerProfile
      brightness: root.brightness
      mediaService: root.bar.mediaService
      indicators: root.bar.indicators
      summon: root.bar.summonPanel
      reach: root.reach
      panelAnchor: hosted
    }
  }

  Component {
    id: batteryEntry

    BatteryButton {
      theme: root.theme
      strings: root.bar.strings
      bar: root.bar.nativeBar
      powerProfile: root.bar.powerProfile
      powerPanelId: root.bar.controlCenterPowerPanelId
      summon: root.bar.summonPanel
      defaultShowPercentage: root.bar.settings.batteryPercentage
      reach: root.reach
      panelAnchor: hosted
    }
  }

  // `floating-islands toggleControlCenter` (logic/ControlCenter.js ipcToggle).
  function toggleControlCenter() {
    var entry = hosted.controlItem as ControlCenterButton
    if (!entry) return "disabled"
    entry.toggle()
    return root.screenName
  }

  function toggleBattery() {
    var entry = hosted.trailingItem as BatteryButton
    if (!entry || !entry.batteryPresent) return "unavailable"
    entry.toggle()
    return root.screenName
  }

  function toggleCalendar() {
    clock.toggle()
  }

  // The shell's summon/hide of omarchy.clock (logic/Routes.js).
  readonly property bool calendarOpened: clock.opened
  function openCalendar() {
    clock.open()
    return clock.opened
  }
  function closeCalendar() {
    clock.close()
  }

  function refreshClock() {
    clock.refresh()
  }

  function toggleMedia() {
    if (!mediaIsland.visible) return "no-media"
    mediaIsland.togglePinned()
    return mediaIsland.pinned ? "pinned" : "closed"
  }

  // ------------------------------------------------------------ input mask

  component HitArea: Item {
    required property var island
    property real offsetX: 0

    readonly property var rect: island.visible && island.empty !== true
      ? Layout.hitRect({ x: offsetX + island.x, y: root.islandY, width: island.width, height: island.height }, root.edge, root.height, root.m)
      : ({ x: 0, y: 0, width: 0, height: 0 })

    x: rect.x
    y: rect.y
    width: rect.width
    height: rect.height
  }

  HitArea { id: launcherHit; island: launcher; offsetX: leftGroup.x }
  HitArea { id: titleHit; island: title; offsetX: leftGroup.x }
  HitArea { id: clockHit; island: clock }
  HitArea { id: mediaHit; island: mediaIsland; offsetX: rightGroup.x }
  HitArea { id: hostedHit; island: hosted; offsetX: rightGroup.x }

  // ------------------------------------------------------------ diagnostics

  // Per-slot state of the hosted island, for `floating-islands slots`.
  function describeSlots() { return hosted.describeSlots() }

  // BarSurface adds the window's own values (exclusiveZone).
  function describe() {
    function box(item) { return item.visible && item.empty !== true ? { x: item.x, y: item.y, width: item.width, height: item.height } : null }
    return {
      screen: root.screenName,
      logicalWidth: root.screenWidth,
      logicalHeight: root.screen ? root.screen.height : 0,
      tier: root.tier,
      autoTier: root.autoTier,
      hidden: root.bar.barHidden,
      titleMaxWidth: root.titleMaxWidth,
      clockAvailableWidth: root.clockAvailableWidth,
      clockConstrained: clock.constrained,
      islands: {
        launcher: { x: leftGroup.x + launcher.x, y: launcher.y + root.islandY, width: launcher.width, height: launcher.height },
        title: title.visible ? { x: leftGroup.x + title.x, y: root.islandY, width: title.width, height: title.height } : null,
        clock: box(clock),
        media: mediaIsland.visible ? { x: rightGroup.x + mediaIsland.x, y: root.islandY, width: mediaIsland.width, height: mediaIsland.height, state: mediaIsland.mediaState, expanded: mediaIsland.expanded, pinned: mediaIsland.pinned, previewing: mediaIsland.previewing } : null,
        hosted: hosted.empty ? null : { x: rightGroup.x + hosted.x, y: root.islandY, width: hosted.width, height: hosted.height }
      },
      mediaState: mediaIsland.mediaState,
      // Active native indicator buttons on this output and whether all of
      // them are inside it (criticalIndicatorCoverage is configuration only).
      indicators: hosted.describeIndicators(),
      calendarOpen: clock.opened,
      hitAreas: [launcherHit.rect, titleHit.rect, clockHit.rect, mediaHit.rect, hostedHit.rect]
    }
  }

  Component.onCompleted: root.updateTier()
}
