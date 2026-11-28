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

Floating Islands complements Omarchy and must not become a parallel shell implementation. Before building or extending any native-related capability:

1. **Inspect the installed Omarchy implementation first:** Read the actual installed widgets, panels, services, models, helpers, and defaults under `/usr/share/omarchy/shell/` and `/usr/share/omarchy/bin/` (do not assume upstream branch docs match the installed build).
2. **Identify default native behavior and capabilities:** Record what Omarchy already computes, watches, persists, or exposes through public APIs and CLI helpers.
3. **Prefer direct component reuse** where Omarchy's public plugin contract supports it.
4. **Otherwise reuse native services, models, and helpers** (`firstPartyServiceFor`, Quickshell services, `omarchy-*` helpers) behind Floating Islands' own theme-aware presentation.
5. **Preserve native semantics, safety, and configuration:** Keep power-source policies, transition guards, accessibility, and non-destructive config behavior coherent with Omarchy.
6. **Add custom logic only for meaningful improvements** (e.g. Floating Islands card composition, optical icon alignment, unified Control Center UX). Native-first does **not** require visually cloning Omarchy or coupling to private upstream internals.
7. **Native Fallback Elimination:** Keep explicit native fallback actions (`summonPanel` / hosted native panels) visible only while they provide meaningful capabilities not covered by Floating Islands. Remove redundant fallback actions once functional parity is verified (including hardware-dependent capabilities, native semantics, accessibility, and safety), while preserving underlying native components and restoring fallback access if upstream adds relevant uncovered functionality.
8. **Document intentional deviations and upstream dependencies** in `docs/COMPATIBILITY.md`, `tests/contract/contract.tsv`, and `docs/upstream/capabilities.json`. When upstream introduces an equivalent or superior native mechanism, prefer simplifying or removing redundant custom logic.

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
