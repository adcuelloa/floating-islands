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

  // ----------------------------------------------------- responsive layout
  //
  // Like a flex row with fixed and flexible items (docs/COMPATIBILITY.md,
  // "Responsive layout"). The launcher (workspaces) and the hosted island
  // (status, critical warnings, Control Center, Battery) keep their natural
  // width and never overlap; the clock stays centred while it clears them,
  // else shifts whole into the room between them (Layout.placeClock), drops
  // its weekday and date through maximumWidth, and is hidden rather than drawn
  // over a neighbour. The title and media islands are flexible: each takes
  // what is left on its side and is hidden below its useful minimum.

  readonly property real leftEnd: m.sideMargin + leftWidth
  readonly property real rightStart: screenWidth - m.sideMargin - hostedWidth
  // The time alone, without seconds: the narrowest clock worth showing.
  readonly property real clockMinimum: clock.demandForSlot("minimal", clock.compactTimeSlot)
  readonly property var clockPlacement: Layout.placeClock(screenWidth, leftEnd, rightStart, clock.maxDemandFor(tier), clockMinimum, m)
  readonly property bool clockShown: clockPlacement.visible
  onClockShownChanged: if (!clockShown) clock.close()

  readonly property real clockAvailableWidth: screenWidth > 0 ? clockPlacement.maxWidth : -1
  readonly property real titleMaxWidth: titleWanted && clockShown
    ? Math.max(0, Math.floor(Math.min(m.titleMax[tier] || 0, clockPlacement.left - clockPlacement.spacing - leftEnd - m.groupGap)))
    : 0
  // The media island's room between the clock and the hosted island; it
  // yields its metadata, then hides, as the room shrinks.
  readonly property real mediaAvailableWidth: screenWidth <= 0 ? -1
    : (clockShown ? Math.max(0, Math.floor(rightStart - (hostedWidth > 0 ? m.groupGap : 0) - clockPlacement.right - clockPlacement.spacing)) : 0)

  // Redundant status shortcuts are temporarily drawn at zero width (as
  // `replacedIds`, so each stays mounted with its hotkey, native monitoring
  // and panel) when the room between the launcher and the hosted island is
  // too narrow for the time-only clock. Only while the Control Center offers
  // each one's function, in this order: an optional Displays button,
  // Bluetooth, Wi-Fi, then the stock audio button. Per output; restored one at
  // a time with hysteresis.
  readonly property var shortcutOrder: ["omarchy.monitor", "omarchy.bluetooth", "omarchy.network", "omarchy.audio"]
  readonly property var shortcutCandidates: {
    if (!bar.settings.controlCenter) return []
    const entries = Array.isArray(bar.hostedPresentation) ? bar.hostedPresentation : []
    const replaced = Array.isArray(bar.replacedHostedIds) ? bar.replacedHostedIds : []
    return shortcutOrder.filter(function(id) {
      return replaced.indexOf(id) === -1 && entries.some(function(entry) { return entry && entry.id === id })
    })
  }
  property int shortcutsHidden: 0
  readonly property var responsiveHiddenIds: shortcutCandidates.slice(0, Math.min(shortcutsHidden, shortcutCandidates.length))
  readonly property real clockDeficit: clockMinimum - (rightStart - leftEnd - 2 * m.groupGap)

  function updateShortcuts() {
    if (root.screenWidth <= 0) return
    const count = root.shortcutCandidates.length
    const level = Math.min(root.shortcutsHidden, count)
    const restore = level > 0 ? hosted.presentedWidth(root.shortcutCandidates[level - 1]) : 0
    root.shortcutsHidden = Layout.shortcutLevel(level, count, root.clockDeficit, restore, root.m.hysteresis)
  }
  onClockDeficitChanged: Qt.callLater(root.updateShortcuts)
  onShortcutCandidatesChanged: Qt.callLater(root.updateShortcuts)

  // The hosted island does not fit right of the launcher even with every
  // redundant shortcut hidden: a native widget wider than the output allows.
  // Reported, never hidden by drawing order (docs/COMPATIBILITY.md).
  readonly property real hostedRoom: screenWidth - 2 * m.sideMargin - leftWidth - m.groupGap
  readonly property bool hostedOverflow: screenWidth > 0 && hostedWidth > hostedRoom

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
    visible: root.clockShown
    x: Math.round(root.clockPlacement.center - width / 2)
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
      // Right of the launcher: the island is anchored by its right edge, and
      // its critical warnings must be neither off the output nor over the
      // workspaces.
      availableWidth: root.screenWidth > 0 ? root.hostedRoom : -1
      control: root.bar.settings.controlCenter ? controlCenterEntry : null
      trailing: root.bar.settings.controlCenter ? batteryEntry : null
      replacedIds: root.bar.replacedHostedIds.concat(root.responsiveHiddenIds)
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

  // The calendar opens from the clock it is anchored to; while the layout
  // has no room for the clock on this output it does not open here.
  function toggleCalendar() {
    if (root.clockShown || clock.opened) clock.toggle()
  }

  // The shell's summon/hide of omarchy.clock (logic/Routes.js).
  readonly property bool calendarOpened: clock.opened
  function openCalendar() {
    if (root.clockShown) clock.open()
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
      // What the responsive layout did on this output: where the clock went,
      // which flexible islands and redundant shortcuts it hid, and whether a
      // hosted widget is wider than the output allows (a reported limitation).
      layout: {
        clock: root.clockPlacement.placement,
        clockMaxWidth: root.clockPlacement.maxWidth,
        titleShown: title.visible,
        mediaShown: mediaIsland.visible,
        mediaFits: mediaIsland.fits,
        shortcutsHidden: root.responsiveHiddenIds,
        hostedOverflow: root.hostedOverflow,
        hostedRoom: root.hostedRoom,
        // The narrowest output this content fits with the time-only clock.
        minimumWidth: Math.ceil(2 * root.m.sideMargin + root.leftWidth + 2 * root.m.groupGap + root.clockMinimum + root.hostedWidth)
      },
      // Active native indicator buttons on this output and whether all of
      // them are inside it (criticalIndicatorCoverage is configuration only).
      indicators: hosted.describeIndicators(),
      calendarOpen: clock.opened,
      hitAreas: [launcherHit.rect, titleHit.rect, clockHit.rect, mediaHit.rect, hostedHit.rect]
    }
  }

  Component.onCompleted: root.updateTier()
}
