import QtQuick
import qs.Ui

// The bar surface a hosted widget sees: Omarchy's own PluginBarApi facade,
// plus barSizeFor(). Widgets size their buttons to `barSize` (the island's
// inner height here), while KeyboardPanel and toasts clear the bar by
// barSizeFor() (gap + island), so the two must differ for floating islands.
PluginBarApi {
  id: api

  property var _barSizeFor: null
  property var _indicatorServiceLookup: null
  property var _entryShell: null

  // The native indicator widget consumes four first-party proxies. The
  // wrapped entry keeps the shell's per-widget routing and write scope.
  readonly property var indicatorShell: ({
    firstPartyServiceFor: function(id) { return api._indicatorServiceLookup ? api._indicatorServiceLookup(id) : null },
    summon: function(id, payload) { return api._entryShell ? api._entryShell.summon(id, payload) : false },
    hide: function(id) { return api._entryShell ? api._entryShell.hide(id) : false },
    toggle: function(id, payload) { return api._entryShell ? api._entryShell.toggle(id, payload) : false },
    isPluginOpen: function(id) { return api._entryShell ? api._entryShell.isPluginOpen(id) : false },
    updateEntryInline: function(id, settings) { return api._entryShell ? api._entryShell.updateEntryInline(id, settings) : false }
  })

  function barSizeFor(screenName) {
    return _barSizeFor ? _barSizeFor(String(screenName || "")) : barSize
  }
}
