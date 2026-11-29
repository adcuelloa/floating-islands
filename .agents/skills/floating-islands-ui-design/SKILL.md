---
name: floating-islands-ui-design
description: >
  Visual design, composition, and screenshot-driven evaluation guide for Floating
  Islands (Omarchy shell bar plugin). Covers Samsung One UI and macOS Control
  Center composition, Theme.qml tokens, KeyboardPanel constraints, accessible
  QML controls, reduced motion, and protected live preview workflows.
---

# Floating Islands UI Design

Practical design and visual-verification guide for Floating Islands QML views
(`plugin/widgets/`, `plugin/components/`, `plugin/theme/`).

## 1. Native-First Investigation & Implementation Workflow

Before designing a native-related change, read the installed Omarchy widgets, panels, services, models, helpers, and defaults under `/usr/share/omarchy/shell/` and `/usr/share/omarchy/bin/`. Record the installed version, the paths you inspected, and any assumptions that still need a trial. Check four dimensions:

| Dimension | Inspect in the installed build |
| --- | --- |
| Functionality | Capabilities, state authority and lifecycle, actions, hardware or service requirements, and unavailable or failed states |
| Interaction | Pointer and hover targets, menus, shortcuts, keyboard navigation, focus, accessibility, and discoverability |
| Presentation | Placement, grouping, width and height, active and idle visibility, expansion, theme, scale, and output differences |
| Implementation | Reusable components, public APIs, services, models, helpers, IPC, inline settings, and capability contracts |

Use those findings to choose direct native reuse first, then a lightweight adaptation, then custom presentation over native authority. Add functionality only for a demonstrated gap. Exercise native behavior at the actual integration boundary, including clipped hover or focus targets and unavailable services. Preserve native safety cues, settings, and access when idle geometry conflicts with discoverability.

Keep explicit native handover actions where they provide meaningful capability. Remove a redundant action after verifying parity across functionality, interaction, configuration, hardware, safety, and accessibility. Preserve native registration and restore visible handover if upstream introduces a new gap.

Record material dependencies in `tests/contract/contract.tsv` and `docs/upstream/capabilities.json`. Record intentional deviations and validation limits in `docs/COMPATIBILITY.md`. Revisit custom logic when upstream supplies equivalent behavior.

### Upstream Governance Separation

Connect capability assumptions and upstream dependencies to the existing inventory (`docs/upstream/capabilities.json`, `docs/UPSTREAM_WATCH.md`) while keeping the three concerns distinct:

- **Upstream Watch:** Detects relevant upstream changes.
- **Upstream Canary:** Evaluates compatibility and behavioral regressions against new upstream builds.
- **Upstream Feature Review:** Identifies new native capabilities and opportunities to simplify Floating Islands.

## 2. Visual Identity & Inspiration

Floating Islands blends two complementary desktop references inside Omarchy's
native shell:

- **Samsung One UI Quick Settings**: Rounded modular island cards (`surface` over
  `card`), bold circular icon badges (`accent` fill with `accentForeground` ink
  when active, `raised` when inactive), thick capsule sliders, and scannable
  status labels.
- **macOS Control Center**: Compact, balanced desktop proportions; clear
  hierarchy between Connectivity, System toggles, Sound & Display, and
  drill-down panels (`>` chevrons); crisp sans labels paired with monospace
  numeric readouts (`monoFamily`).
- **Floating Islands**: Every group is a distinct, well-proportioned card with
  consistent corner radii (`16 * s` outer cards, `11-14 * s` inner tracks/tiles),
  quiet resting surfaces, and high-contrast active states.

## 3. Native Omarchy & Theme Constraints

- **Colors**: Bind exclusively to `plugin/theme/Theme.qml` tokens (`background`,
  `foreground`, `surface`, `raised`, `card`, `accent`, `accentForeground`,
  `secondaryText`, `dangerText`, `hover`, `pressed`, `track`). Never hard-code
  hex colors. Maintain >= 4.5:1 contrast across light and dark Omarchy themes.
- **Typography**: `theme.textFamily` for labels/headings, `theme.monoFamily` for
  numeric values (percentages, timers, counts), scaled by `theme.fontScale`.
  Format percentages compactly (`82%`, not `82 %`).
- **Reduced Motion**: Route all animations through `theme.fast`, `theme.widget`,
  and `theme.colorChange` (`Commons.Style.duration(...)`) so disabling Omarchy
  animations yields zero motion.
- **`KeyboardPanel` Boundary**: `KeyboardPanel` owns the outer popup frame and
  uses `Style.cornerRadius` with no public radius override. Never patch
  `/usr/share/omarchy`, manipulate private child objects, or alter compositor
  settings to force outer corner radii. Design inner cards and padding to
  harmonize cleanly inside the native frame.

## 4. Hierarchy, Alignment & Optical Balance

- **Group by user intent**: Pair related controls (e.g., Sound & Display
  sliders together in one card or visually aligned stack; Connectivity pills in
  a balanced 2-column row; Quick Settings toggles + Power Profile cleanly
  separated or rhythmically grouped).
- **Consistent slider anatomy**: Audio and Brightness sliders should share the
  same capsule track height, fill geometry, and header-row rhythm (label left,
  monospace value right). Any secondary action (mute toggle, audio settings
  chevron) must align cleanly without creating dead vertical rows.
- **Optical balance**: Avoid empty vertical gaps, orphan buttons, or mixed
  alignments (e.g., centered grid items above an unseparated left-aligned
  control without a divider or spacing cue).
- **Consistent panel headings & navigation**:
  - Keep standalone Floating Islands panels (Control Center main, standalone Battery & Power, Calendar) **headerless** — open directly into the primary functional hero or content without an outer title that repeats the trigger's purpose.
  - Preserve the **compact page-level header** (`Back` button + page title) consistently across all Control Center subpages (`Wi-Fi`, `Bluetooth`, `Audio`, `Displays`, `Battery & Power`, `All panels`) with uniform spacing and typography; do **not** integrate Back navigation into individual content cards.
  - **Never duplicate the page title inside subpage content** (for example, Wi-Fi and Bluetooth hero cards show meaningful live status, connected network/device info, or radio state rather than repeating "Wi-Fi" or "Bluetooth").
  - Preserve informative section labels, `Accessible.name`/`Accessible.Heading` metadata, keyboard focus order, and focus return to the originating dashboard control.
  - Never modify hosted native Omarchy panels solely for visual consistency.

- **Status bar (Control Center enabled)**: macOS-like. Status appears only
  while it needs attention, as one independent button per active indicator,
  leading the island ahead of every other widget and the permanent utilities
  (`Bluetooth, Wi-Fi, Audio, [Displays], Control Center, Battery`). Hover
  shows only that button's fill, tooltip and action, never inactive
  siblings. Separate groups with spacing, not dividers. Open a slot with the
  content drawn whole and scaled to the room already open (`theme.expand`).
  Close by shrinking only the emptied space (`theme.contract`). Never delay,
  clip or overlap a critical indicator to make a transition look smoother.
  Check placement against the output, not only the island: on a crowded
  output the indicators move next to the anchored edge rather than leave the
  screen.
- **Iconography consistency**: one function, one symbol on every surface.
  Lucide stays the custom family. Where a function is shared with a native
  Omarchy indicator and Lucide has no faithful equivalent, draw the native
  glyph (`Icons` `glyph`, shell font) rather than an approximation. Different
  sizes and containers are fine; contradictory symbols are not. Keep native
  warning glyphs and colours, theme ink, accessible names and tile
  dimensions.
- **Optical alignment of icons**: centre an icon on its ink, never on a text
  box. A font glyph's `Text` box is not its ink: Nerd Font icons overhang
  their advance (Qt reports the overhang as the width, and a centred
  alignment centres the advance inside it), and the line box adds the
  font's descent. Position glyphs from their tight outline (TextMetrics at a
  large size, as Omarchy's `OpticalGlyph` does) inside the same 24 x 24
  frame the stroke icons use, so both families share one centre whatever
  the container's whole-pixel rounding. Verify with measured outlines and
  rendered pixels (tests/qml/tst_quick_settings_alignment.qml), not by eye.
  Add a glyph-specific optical offset only when a magnified capture shows
  a centred ink box still reads off-centre, and never as a resolution-
  dependent pixel constant.

## 5. Responsive Geometry & Accessibility

- **Responsive scaling**: Derive widths and column counts from `theme.m.scale`
  and `theme.fontScale` (`Model.columns(...)`) so large fonts drop columns
  instead of clipping text. Keep heights invariant across nominal state
  changes (`opacity` or `ControlCenterStatus` sizing) so toggling does not
  reflow the panel.
- **Keyboard & AT**: Support `Tab`/`Shift+Tab` between groups (with per-group
  focus memory), arrow keys within grids/sliders, `Space`/`Enter` activation,
  and `Escape` back/close. Show focus rings only when `keyboardShown` is true.
  Set accurate `Accessible.role`, `Accessible.name`, and
  `Accessible.description`.
- **i18n parity**: Add any new user-facing string to `plugin/i18n/en.json`,
  `es.json`, and `ja.json` in the same change.
- **Bar responsiveness (flex row, CC8.6.3)**: Fixed islands (launcher,
  status island) keep their natural width and never overlap; flexible
  islands (title, media) shrink into the room on their own side and hide
  below their useful minimum, each on its own. The clock stays centred while
  it clears the fixed islands, then shifts whole (`Layout.placeClock`), and
  hides rather than overlap. Make room by hiding only shortcuts whose
  function an existing Control Center control already offers, through
  `replacedIds` (mounted, numbered, native monitoring intact), with
  hysteresis. If the status island would still cover the workspaces,
  optional hosted widgets give way the same way, one at a time (a widget
  the Control Center still reaches first, then the widest; decided on
  settled widths, sticky until their own restore fits, per output, never
  saved). Never hide critical warnings, the Control Center or Battery, never
  hide a widget for the clock's sake, and never resolve a collision by
  z-order, opacity, masks, clipping or scaling; report what cannot fit
  (`omitted`, `hostedOverflow`, `essentialMinimumWidth`, `essentialFits`).
- **Pointer safety under layout change**: A held press must not act after
  its target moved away from the pointer (cancel by disabling the widget
  until release; never synthetic events or masks). Detect the move from
  the geometry-change signals of the target and its ancestors, so the
  cancellation precedes a release that arrives before the next frame; a
  frame callback alone is not enough. Compare the whole rectangle (x, y,
  width, height), never one axis.
- **Asynchronous state and intent**: an action needs a read started after
  the click; any newer native observation voids a pending click and
  supersedes an older read; ambiguous absence is confirmed only by a read
  started after it. Never run the opposite of what the user clicked. Diagnostics report mapped,
  scaled drawn and hit bounds and transition state, not nominal slot widths.
- **Reactive controls**: A stateful tile shows authoritative native state and
  the action a click takes now (Record vs Stop; for sudo, revoke while
  active, else only the native Setup › Security menu). State
  not read from its authority is unknown (muted ring), never off, and gets no
  guessed action. Prefer following the native indicators' own state to a new
  probe. A tile with no native action is informative (static text role, no
  pointing hand). Warnings (remote access, passwordless sudo) use the urgent
  tint, not the accent of an option.
  Where the native contract cannot confirm inactivity (a status that folds
  failures into "inactive", a proxy without a loaded flag), word the idle
  state as *not reported active*, never as off.

## 6. Screenshot-Based Visual Evaluation

Never rely solely on QML code or offscreen unit tests for visual polish:

1. **Verify recovery protection first**: Run `./scripts/branch-test.sh --status`
   before any live mutation and confirm an active session with sufficient time.
   Preserve the original snapshot; never `--accept` during exploration.
2. **Deploy & reload safely**: Install with `scripts/install.sh` and reload/restart
   the shell; monitor `omarchy-shell floating-islands ping` and `geometry`.
3. **Capture cropped private screenshots**:
   - Query `omarchy-shell floating-islands geometry` and `hyprctl monitors -j`.
   - Toggle the target panel via IPC (`toggleControlCenter`), capture only the
     panel + surrounding bar region with `grim -g "X,Y WxH" <scratch_path>`,
     then toggle closed.
   - Store captures in the conversation scratch directory — never in the repo,
     and never capture notifications, browser content, or credentials.
4. **Inspect visually**: View the PNG directly with `read_file` and critique
   alignment, spacing, contrast, typography, and proportions before the next
   iteration.
5. **Validate**: Run `tests/qml/run.sh` and `tests/run-all.sh` after edits.
