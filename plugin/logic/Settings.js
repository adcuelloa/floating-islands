.pragma library

// This bar's settings live beside the stock bar's under shell.json `bar`:
//   { "bar": { "id": "<this plugin>", "islands": { "density": "compact", ... } } }
// The shell hands them over as barConfig and reloads them live. Everything is
// validated here; unknown or malformed values fall back to the defaults.

var DEFAULTS = {
  density: "compact",
  tier: "auto",
  timeFormat: "HH:mm",
  showTitle: true,
  hostWidgets: true,
  hosted: null,
  extraHosted: [],
  trialInstance: "",
  locale: "auto",
  showMedia: true,
  mediaEqualizer: "animated",
  launcherIcon: "omarchy",
  titleIcon: "app",
  controlCenter: false,
  showDisplays: false,
  batteryPercentage: false
}

var LOCALES = ["auto", "en", "es", "ja"]
var EQUALIZER = ["animated", "static"]
// The Omarchy logo from its icon font, or a generic application grid.
var LAUNCHER_ICONS = ["omarchy", "grid"]
// The application's own icon, or the design's monochrome symbol for its kind.
var TITLE_ICONS = ["app", "symbol"]

var DENSITIES = ["compact", "comfortable"]
var TIERS = ["auto", "full", "compact", "minimal"]
var ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/
var MAX_HOSTED = 24
var CRITICAL_INDICATOR_IDS = ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]
var DEFAULT_INDICATOR_IDS = [
  "PasswordlessSudo", "ScreenRecording", "RemoteSession",
  "Reminder", "NightLight", "Dnd", "StayAwake"
]
// Native indicators whose state and toggle the Control Center's Quick Settings
// read and drive through the same first-party proxies (omarchy.nightlight,
// omarchy.notifications, omarchy.idle). While the Control Center is enabled,
// the default native inventory leaves them out of the bar; every other default
// indicator, critical or not, stays with the native widget.
var CONTROL_CENTER_INDICATOR_IDS = ["NightLight", "Dnd", "StayAwake"]

// The permanent status utilities, in their default left-to-right order while
// the Control Center is enabled (logic/ControlCenter.js PANELS). Widgets whose
// registry category is "Audio" form the audio group in their configured order.
var STATUS_ROLE_IDS = { "omarchy.bluetooth": "bluetooth", "omarchy.network": "wifi", "omarchy.monitor": "displays" }
var STATUS_ROLE_ORDER = ["bluetooth", "wifi", "audio", "displays"]
var DISPLAYS_ID = "omarchy.monitor"

// Widgets this bar draws itself, so they are never hosted a second time.
var NATIVE_IDS = ["omarchy.menu", "omarchy.workspaces", "omarchy.clock", "omarchy.active-window", "omarchy.spacer", "omarchy.media"]

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function read(barConfig, key) {
  var raw = isPlainObject(barConfig) && isPlainObject(barConfig[key]) ? barConfig[key] : {}
  var out = {}
  out.density = DENSITIES.indexOf(raw.density) !== -1 ? raw.density : DEFAULTS.density
  out.tier = TIERS.indexOf(raw.tier) !== -1 ? raw.tier : DEFAULTS.tier
  out.timeFormat = typeof raw.timeFormat === "string" && raw.timeFormat.trim().length > 0 && !/[\u0000-\u001f\u007f]/.test(raw.timeFormat)
    ? raw.timeFormat : DEFAULTS.timeFormat
  out.showTitle = raw.showTitle !== false
  out.hostWidgets = raw.hostWidgets !== false
  out.hosted = Array.isArray(raw.hosted) ? sanitizeIds(raw.hosted) : null
  out.extraHosted = Array.isArray(raw.extraHosted) ? sanitizeIds(raw.extraHosted) : []
  out.locale = LOCALES.indexOf(raw.locale) !== -1 ? raw.locale : DEFAULTS.locale
  out.showMedia = raw.showMedia !== false
  out.mediaEqualizer = EQUALIZER.indexOf(raw.mediaEqualizer) !== -1 ? raw.mediaEqualizer : DEFAULTS.mediaEqualizer
  out.launcherIcon = LAUNCHER_ICONS.indexOf(raw.launcherIcon) !== -1 ? raw.launcherIcon : DEFAULTS.launcherIcon
  out.titleIcon = TITLE_ICONS.indexOf(raw.titleIcon) !== -1 ? raw.titleIcon : DEFAULTS.titleIcon
  // Off unless asked for, while the Control Center is being built.
  out.controlCenter = raw.controlCenter === true
  // The Displays bar button while the Control Center is enabled (it opens the
  // same native panel the Control Center's Displays page delegates to).
  out.showDisplays = raw.showDisplays === true
  out.batteryPercentage = raw.batteryPercentage === true
  out.trialInstance = typeof raw.trialInstance === "string" && /^[A-Za-z0-9_.-]{1,160}$/.test(raw.trialInstance)
    ? raw.trialInstance : ""
  return out
}

function sanitizeIds(list) {
  var out = []
  for (var i = 0; i < list.length; i++) {
    var id = typeof list[i] === "string" ? list[i] : (isPlainObject(list[i]) ? list[i].id : "")
    if (typeof id === "string" && ID_PATTERN.test(id) && out.indexOf(id) === -1) out.push(id)
  }
  return out
}

function entryId(entry) {
  if (typeof entry === "string") return entry
  return isPlainObject(entry) && entry.id !== undefined && entry.id !== null ? String(entry.id) : ""
}

// The entry's own settings: every key but the id, as the stock bar passes them.
function entrySettings(entry) {
  var copy = {}
  if (!isPlainObject(entry)) return copy
  for (var key in entry) if (key !== "id") copy[key] = entry[key]
  return copy
}

function findEntry(layout, id) {
  var matches = findEntries(layout, id)
  return matches.length > 0 ? matches[0] : null
}

function findEntries(layout, id) {
  var sections = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
  var out = []
  for (var i = 0; i < sections.length; i++) {
    var list = isPlainObject(layout) && Array.isArray(layout[sections[i]]) ? layout[sections[i]] : []
    for (var j = 0; j < list.length; j++) if (entryId(list[j]) === id) out.push(list[j])
  }
  return out
}

function isCustomLayoutEntry(entry) {
  return isPlainObject(entry) && (entry.type === "command" || entry.type === "qml")
}

function indicatorItems(settings) {
  var s = settings || {}
  var items = Array.isArray(s.items) && s.items.length > 0 ? s.items
    : (Array.isArray(s.indicators) && s.indicators.length > 0 ? s.indicators : DEFAULT_INDICATOR_IDS)
  return items.map(entryId).filter(function(id) { return id !== "" })
}

// The widgets the right-hand island hosts: the stock layout's right section by
// default, or the ids in `hosted`; then any `extraHosted` ids not already
// there (the stock World clock or weather from the centre, say), marked
// `extra` so the numbered panel hotkeys still count only the others. A hosted
// widget must still be placed somewhere in bar.layout, because the shell only
// grants a widget its scoped API while its entry is configured. Custom
// command/qml modules are skipped.
//
// Native critical indicators (omarchy.indicators) are prioritized over optional
// widgets when approaching MAX_HOSTED, and multiple configured instances retain
// their distinct settings via unique slot keys.
function hostedEntries(barConfig, settings) {
  if (!settings || !settings.hostWidgets) return []
  var layout = isPlainObject(barConfig) && isPlainObject(barConfig.layout) ? barConfig.layout : {}
  var explicitHosted = settings.hosted !== null
  var ids = explicitHosted ? settings.hosted : sanitizeIds(Array.isArray(layout.right) ? layout.right : [])
  var extra = Array.isArray(settings.extraHosted) ? settings.extraHosted : []

  var indicatorEntries = findEntries(layout, "omarchy.indicators").filter(function(entry) {
    return !isCustomLayoutEntry(entry)
  })
  var includeIndicators = !explicitHosted || ids.indexOf("omarchy.indicators") !== -1
    || extra.indexOf("omarchy.indicators") !== -1
  // Capacity is charged per configured indicator group, whatever number of
  // per-indicator slots the Control Center presentation draws it as
  // (controlCenterIndicatorRecords), so splitting never displaces a
  // configured widget.
  var optionalCap = Math.max(0, MAX_HOSTED - (includeIndicators ? indicatorEntries.length : 0))
  var optionalCount = 0

  var out = []
  var seen = []
  var indicatorsAdded = false

  function addIndicatorInstances(isExtra) {
    if (indicatorsAdded) return
    indicatorsAdded = true
    for (var k = 0; k < indicatorEntries.length; k++) {
      if (settings.controlCenter) {
        var parts = controlCenterIndicatorRecords(entrySettings(indicatorEntries[k]))
        for (var p = 0; p < parts.length; p++) {
          var part = {
            id: "omarchy.indicators",
            key: "omarchy.indicators#" + (k > 0 ? k + ":" : "") + parts[p].indicator,
            instance: k,
            settings: parts[p].settings
          }
          if (isExtra) part.extra = true
          out.push(part)
        }
        continue
      }
      var record = { id: "omarchy.indicators", settings: entrySettings(indicatorEntries[k]) }
      if (k > 0) record.key = "omarchy.indicators#" + k
      if (isExtra) record.extra = true
      out.push(record)
    }
  }

  function add(id, isExtra) {
    if (seen.indexOf(id) !== -1) return
    seen.push(id)
    if (NATIVE_IDS.indexOf(id) !== -1) return
    if (id === "omarchy.indicators") {
      if (indicatorEntries.length > 0) addIndicatorInstances(isExtra)
      return
    }
    if (optionalCount >= optionalCap) return
    var entry = findEntry(layout, id)
    if (!entry || isCustomLayoutEntry(entry)) return
    var record = { id: id, settings: entrySettings(entry) }
    if (isExtra) record.extra = true
    out.push(record)
    optionalCount++
  }

  for (var i = 0; i < ids.length; i++) add(ids[i], false)
  for (var j = 0; j < extra.length; j++) add(extra[j], true)
  // Native critical indicators (omarchy.indicators) are configured in
  // centerBegin by default; host them as unnumbered extra entries unless the
  // user explicitly restricted `hosted` or removed them from bar.layout.
  if (!explicitHosted && indicatorEntries.length > 0) addIndicatorInstances(true)
  return out
}

// A configured indicator instance while the Control Center is enabled, as
// one native instance per indicator: [{ indicator, settings }], each with the
// native `items` setting naming that one indicator, so each active indicator
// is its own status button (own slot, hover, press, tooltip and action) and
// no instance has an inactive sibling to reveal. The indicators are the
// instance's `items` list, else its legacy `indicators` list, else the native
// default inventory minus the ones the Control Center covers. Item objects
// keep their own settings; every other instance setting (`alwaysShow`, ...)
// is copied to each part. Only indicators of the native inventory
// (DEFAULT_INDICATOR_IDS, pinned by the contract) become parts, each once, so
// a group yields at most that many slots; an unknown id has no native
// indicator file to load in either presentation. Steady-state monitoring is
// one native copy per indicator per block, as in a single instance; at mount
// each native instance briefly builds its default inventory (see
// docs/COMPATIBILITY.md).
function controlCenterIndicatorRecords(settings) {
  var s = settings || {}
  var source = Array.isArray(s.items) && s.items.length > 0 ? s.items
    : (Array.isArray(s.indicators) && s.indicators.length > 0 ? s.indicators
      : DEFAULT_INDICATOR_IDS.filter(function(id) { return CONTROL_CENTER_INDICATOR_IDS.indexOf(id) === -1 }))
  var out = []
  var seen = []
  for (var i = 0; i < source.length; i++) {
    var id = entryId(source[i])
    if (!id || DEFAULT_INDICATOR_IDS.indexOf(id) === -1 || seen.indexOf(id) !== -1) continue
    seen.push(id)
    var copy = {}
    for (var key in s) if (key !== "items" && key !== "indicators") copy[key] = s[key]
    copy.items = [isPlainObject(source[i]) ? JSON.parse(JSON.stringify(source[i])) : id]
    out.push({ indicator: id, settings: copy })
  }
  return out
}

// The hosted ids drawn at zero width while staying mounted, so their native
// panels still open from the Control Center and from hotkeys: the power button
// while the Battery island replaces it, and the Displays button while the
// Control Center is enabled, unless `showDisplays` or an explicit `hosted` list
// asks for it on the bar.
function replacedIds(settings, batteryPresent) {
  var out = []
  if (!settings || !settings.controlCenter) return out
  if (batteryPresent) out.push("omarchy.power")
  if (!settings.showDisplays && settings.hosted === null) out.push(DISPLAYS_ID)
  return out
}

// The left-to-right order the hosted island draws its entries in. Without the
// Control Center, or with an explicit `hosted` list, the configured order is
// kept as is. With the Control Center, the native indicators lead the island,
// then other hosted widgets (tray, agents, third-party plugins) in their
// configured order, then Bluetooth, Wi-Fi, the audio group and Displays. The
// Control Center and Battery controls follow the hosted entries. `categories`
// maps a hosted id to its registry category. Numbered hotkeys do not follow
// this order (WidgetHosting numbers panels in configured order).
function presentationOrder(entries, settings, categories) {
  var list = Array.isArray(entries) ? entries.slice() : []
  if (!settings || !settings.controlCenter || settings.hosted !== null) return list
  var cats = isPlainObject(categories) ? categories : {}
  function role(entry) {
    if (entry.id === "omarchy.indicators") return "indicators"
    if (STATUS_ROLE_IDS[entry.id]) return STATUS_ROLE_IDS[entry.id]
    if (cats[entry.id] === "Audio") return "audio"
    return ""
  }
  var others = list.filter(function(entry) { return role(entry) === "indicators" })
    .concat(list.filter(function(entry) { return role(entry) === "" }))
  for (var i = 0; i < STATUS_ROLE_ORDER.length; i++) {
    var name = STATUS_ROLE_ORDER[i]
    others = others.concat(list.filter(function(entry) { return role(entry) === name }))
  }
  return others
}

// Configured indicator groups that should be hosted: with the Control Center,
// a group whose explicit list names no native indicator yields no slot by
// configuration, which is an excluded subset rather than lost capacity.
function expectedInstances(configured, settings) {
  if (!settings || !settings.controlCenter) return configured.length
  return configured.filter(function(entry) {
    return controlCenterIndicatorRecords(entrySettings(entry)).length > 0
  }).length
}

// Configured indicator instances among the hosted records: with the Control
// Center, one configured instance is hosted as several per-indicator slots.
function hostedInstances(hosted) {
  var seen = []
  for (var i = 0; i < hosted.length; i++) {
    var at = typeof hosted[i].instance === "number" ? hosted[i].instance : "slot" + i
    if (seen.indexOf(at) === -1) seen.push(at)
  }
  return seen.length
}

// The same entries with the native indicator slots moved to the end, in their
// own order: next to the island's anchored right edge. HostedIsland uses this
// on an output too narrow for the leading placement, so active warnings stay
// on screen (docs/COMPATIBILITY.md).
function indicatorsLast(entries) {
  var list = Array.isArray(entries) ? entries : []
  return list.filter(function(entry) { return !entry || entry.id !== "omarchy.indicators" })
    .concat(list.filter(function(entry) { return entry && entry.id === "omarchy.indicators" }))
}

// Reports whether required critical native indicators are covered by the
// resolved hosted entries, distinguishing explicit configuration choices from
// capacity loss.
function criticalIndicatorCoverage(barConfig, settings, entries) {
  var layout = isPlainObject(barConfig) && isPlainObject(barConfig.layout) ? barConfig.layout : {}
  var configured = findEntries(layout, "omarchy.indicators").filter(function(entry) {
    return !isCustomLayoutEntry(entry)
  })
  var hosted = Array.isArray(entries)
    ? entries.filter(function(entry) { return entry && entry.id === "omarchy.indicators" })
    : []

  var covered = {}
  for (var i = 0; i < hosted.length; i++) {
    var list = indicatorItems(hosted[i].settings)
    for (var j = 0; j < list.length; j++) covered[list[j]] = true
  }

  var coveredCritical = CRITICAL_INDICATOR_IDS.filter(function(id) { return covered[id] === true })
  var missingCritical = CRITICAL_INDICATOR_IDS.filter(function(id) { return covered[id] !== true })

  var status = "covered"
  if (!settings || !settings.hostWidgets) status = "excluded_host_disabled"
  else if (settings.hosted !== null && settings.hosted.indexOf("omarchy.indicators") === -1
      && (!Array.isArray(settings.extraHosted) || settings.extraHosted.indexOf("omarchy.indicators") === -1)) status = "excluded_explicit_hosted"
  else if (configured.length === 0) status = "excluded_layout"
  else if (hostedInstances(hosted) < expectedInstances(configured, settings)) status = "dropped_capacity"
  else if (missingCritical.length > 0) status = "excluded_subset"

  return {
    status: status,
    configuredCount: configured.length,
    hostedCount: hostedInstances(hosted),
    hostedSlots: hosted.length,
    coveredCritical: coveredCritical,
    missingCritical: missingCritical
  }
}

// The hosted ids in configured order, each once: the order numbered panel
// hotkeys count in, whatever order the island draws them in.
function hostedOrder(entries) {
  var out = []
  var list = Array.isArray(entries) ? entries : []
  for (var i = 0; i < list.length; i++) {
    var id = list[i] && typeof list[i].id === "string" ? list[i].id : ""
    if (id && out.indexOf(id) === -1) out.push(id)
  }
  return out
}

// The hosted ids the numbered panel hotkeys skip (see hostedEntries).
function unnumberedIds(entries) {
  return entries.filter(function(entry) { return entry.extra === true }).map(function(entry) { return entry.id })
}
