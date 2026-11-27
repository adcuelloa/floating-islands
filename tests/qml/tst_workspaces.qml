import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../../plugin/adapters"

// Regression coverage for adapters/WorkspacesAdapter.qml:
// verifies Hyprland.dispatch() is used for click/scroll navigation and
// monitors/workspaces falls back to legacy monitor-workspaces.
Item {
  id: scene

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy"
  readonly property string primaryBlocksPath: stateDir + "/monitors/workspaces"
  readonly property string legacyBlocksPath: stateDir + "/monitor-workspaces"

  Component {
    id: adapterComponent
    WorkspacesAdapter {}
  }

  TestCase {
    name: "WorkspacesAdapter"
    when: windowShown

    property var adapter: null

    function init() {
      Hyprland.reset()
      FileTrap.reset()
      ProcessTrap.clear()
      Hyprland.monitorMap = ({
        "eDP-1": { name: "eDP-1", focused: true, activeWorkspace: { id: 2 } }
      })
      Hyprland.workspaces = ({
        values: [
          { id: 1, monitor: { name: "eDP-1" }, toplevels: { values: [1] } },
          { id: 2, monitor: { name: "eDP-1" }, toplevels: { values: [1] } },
          { id: 14, monitor: { name: "eDP-1" }, toplevels: { values: [1] } }
        ]
      })
    }

    function cleanup() {
      if (adapter) { adapter.destroy(); adapter = null }
      wait(0)
    }

    function make() {
      adapter = createTemporaryObject(adapterComponent, scene, { screen: { name: "eDP-1" } })
      verify(adapter !== null)
      return adapter
    }

    function test_focus_uses_hyprland_dispatch_without_subprocess() {
      FileTrap.setFile(scene.primaryBlocksPath, "0\teDP-1\tPanel\n")
      var a = make()
      tryVerify(function() { return a.blocks["eDP-1"] === 0 }, 1000)

      a.focus(3)
      compare(Hyprland.dispatched.length, 1)
      compare(Hyprland.dispatched[0], 'o.workspaces.focus(3, "eDP-1")')
      compare(ProcessTrap.lastOf("hyprctl"), null)

      a.focus(14)
      compare(Hyprland.dispatched.length, 2)
      compare(Hyprland.dispatched[1], 'hl.dsp.focus({ workspace = "14" })')

      a.focus(0)
      a.focus(-1)
      compare(Hyprland.dispatched.length, 2)
    }

    function test_scroll_dispatches_adjacent_workspace_and_clamps_ends() {
      FileTrap.setFile(scene.primaryBlocksPath, "0\teDP-1\tPanel\n")
      var a = make()
      tryVerify(function() { return a.blocks["eDP-1"] === 0 }, 1000)

      // Active is 2; positive wheel step moves to 1; another positive step clamps.
      a.scroll(120)
      compare(Hyprland.dispatched.length, 1)
      compare(Hyprland.dispatched[0], 'o.workspaces.focus(1, "eDP-1")')

      Hyprland.monitorMap = ({
        "eDP-1": { name: "eDP-1", focused: true, activeWorkspace: { id: 1 } }
      })
      a.scroll(120)
      compare(Hyprland.dispatched.length, 1)

      // Negative wheel step moves forward to 2.
      a.scroll(-120)
      compare(Hyprland.dispatched.length, 2)
      compare(Hyprland.dispatched[1], 'o.workspaces.focus(2, "eDP-1")')
    }

    function test_legacy_blocks_path_fallback() {
      FileTrap.setFile(scene.legacyBlocksPath, "1\teDP-1\tPanel\n")
      var a = make()
      tryVerify(function() { return a.blocks["eDP-1"] === 1 }, 1000)
      compare(a.block, 1)
    }
  }
}
