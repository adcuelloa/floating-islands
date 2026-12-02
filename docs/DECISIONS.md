# Decisions and deviations from the approved design

The Claude Design V2 prototype (Floating Islands, HTML/React) is the visual and
behavioural specification. It was not translated into QML mechanically.
Geometry, colour roles, type hierarchy and interaction were re-expressed
natively. This file records each place where the native bar differs from the
prototype, and why.

## Kept from the prototype

- **Islands.** 40 px high (46 comfortable), radius 12, 1 px border at
  foreground 10 %, shadow `0 4 14 −6 rgba(0,0,0,.55)`, horizontal padding 4,
  2 px between items. 10 px from the edge, 12 px from the sides, 8 px between
  islands.
- **Buttons.** `H − 8` high, at least 40 wide, padding 10, radius 8. Hover
  fill 8 %, pressed fill 14 %, a 0.97 press scale. The hit area reaches the
  screen edge.
- **Launcher.** The design's ring-and-dot icon in the accent, a hairline
  divider, then the workspaces as dots: ring for empty, dot for occupied,
  24 px accent pill for the one shown.
- **Title island.** Padding 12/14, gap 10, an 18 px monochrome icon in the
  muted colour, the title in the foreground (muted for an empty workspace),
  elided. Capped at 480 px in full and 240 px in compact.
- **Clock island.** Time in the mono face at 16 px, weight 600, letter-spacing
  0.02 em. Then the date in the muted colour, with the weekday in the accent
  at weight 500; gap 12, padding 14.
- **Durations.** 120 ms (fast), 200 ms (widgets).

## Deviations

| # | Prototype | Native | Reason |
|---|---|---|---|
| D1 | Tier thresholds at 1700 and 1200 px | Measured, per output, with hysteresis | The thresholds assumed CSS pixels and mis-tier scaled outputs (COMPATIBILITY.md) |
| D2 | Spring easing with overshoot | `Style.easeOut` and `OutCubic` | Omarchy's plugin motion rules: no bounce |
| D3 | Theme cross-fade 360 ms | 250 ms, as the stock bar | Stays under the 300 ms ceiling |
| D4 | `prefers-reduced-motion` | `Style.duration` (`omarchy toggle animations`) | The native source of truth |
| D5 | IBM Plex Sans, JetBrains Mono, Zen Kaku Gothic New | fontconfig `sans-serif` for labels; Omarchy's configured family for figures | Bundling or requiring fonts is out of scope; the hierarchy is kept by size and weight. A kanji workspace style can use Noto Sans CJK later |
| D6 | Panels 58 px from the edge, 8 px below the islands | 8 px below the islands, with Hyprland's gaps on or off (polish branch). Omarchy places panels at `barSizeFor + Style.gapsOut` (half of `gaps_out`, 0 after Super+Shift+Backspace), so the bar reports `islandEdge + 8 − Style.gapsOut` (`Layout.panelBarSize`). Before: 5 px, or 0 px with gaps off | The exclusive zone is unchanged; only the size panels and toasts are told changes |
| D7 | Appearance option: fixed palette | Always follows the Omarchy theme | Avoids a second theme system |
| D8 | Notification-centre panel and bell | Not in the MVP | No history API for bar plugins |
| D9 | Panel height from a 1080 px assumption | `screen.height` in logical px (`Layout.panelMaxHeight`) | Same issue as D1 |
| D10 | Tab focus and arrow keys within the bar | The bar never takes keyboard focus; workspaces follow Hyprland's keybindings | A layer-shell bar must not take focus from applications. A focus hotkey needs a design of its own |
| D11 | Per-app icons for terminal, web, code and note | The application's own icon from its desktop entry (`DesktopEntries.heuristicLookup` + `Quickshell.iconPath`, as Omarchy's dock does), falling back to the design's symbols (the four, plus a generic window). `bar.islands.titleIcon: "symbol"` keeps the monochrome symbols | Real applications are not limited to four kinds, and a single globe for every browser was reported in trial 4 |
| D12 | Island surface `#22201d` on `#171614` | The theme's bar background lifted 4.5 % toward the foreground | The same relationship, expressed against any theme |
| D13 | Calendar panel | Implemented (Milestone 2) on Omarchy's KeyboardPanel. Padding 16, width 340, layout per V2. **Six weeks always**, where the prototype shows five or six: the panel keeps its height between months instead of resizing under the cursor | Stable geometry; KeyboardPanel would animate the height change each month |
| D14 | A media island and a status island on the right | The native media island (Milestone 2), and the status island as hosted Omarchy widgets | The status island's contents are Omarchy's own widgets, so every system control keeps working |
| D15 | Tooltips | Drawn on the bar surface for hosted widgets that request them, 8 px below the islands like the panels. Working live since trial 3 | The stock bar's tooltip window is not public; the surface already spans the screen |
| D16 | Equaliser bars animate continuously while playing | Same, but `bar.islands.mediaEqualizer: "static"` turns it off, and reduced motion stops it | A constantly animating bar redraws its surface while music plays; the option is there for battery-conscious use |
| D17 | Media progress line | A 3 px line under the title, aligned with it, shown while the controls are out; the position is read once a second, only while expanded and playing. No seeking: the media service exposes no seek action | MPRIS position is not pushed; polling all the time is avoided. The line used to run 4 px above the island's border |
| D18 | Calendar and clock language from the prototype's en/es/ja switch | `bar.islands.locale`: `auto` (the Omarchy language) or `en`, `es`, `ja`. Week starts come from Qt's locale data, so `auto` with US English starts on Sunday | Follows the desktop's language unless told otherwise |
| D19 | Launcher mark | Omarchy's logo (`\ue900` in the installed `omarchy` icon font, as the stock menu widget), in the theme accent; `bar.islands.launcherIcon: "grid"` for a generic application grid | The prototype's stroke mark read as "refresh" (trial 4) |
| D20 | Hover behaviour | Media island: closed, a preview after the pointer rests 250 ms (leaving ends it), pinned by a click (a second click ends it). Calendar: click or IPC only, persistent until Escape, an outside click or the clock again; no hover preview | Omarchy's KeyboardPanel takes keyboard focus when it opens, so a hover-opened calendar would take focus from the application under the pointer; a focusless preview would duplicate the panel |
| D22 | Pinned media dismissal | A second click or a workspace switch closes pinned controls. No Escape, no outside-click dismissal, no closing on window focus | Escape needs keyboard focus, which a mapped layer surface on Hyprland only gets through a focus grab (the click that clears it is swallowed, and keys typed into a hovered window go to the bar) or Exclusive focus (takes every pointer event). Both block application input (trial 5 recheck). With focus-follows-mouse, a window focus change is only the pointer passing over a window, so it cannot close pinned controls either |
| D21 | Workspace spacing | 28 px slots (the 24 px pill plus 2 px a side), contiguous pointer targets | The generic 40 px button minimum spaced the dots widely |

## Engineering decisions

- **One plugin, no new process.** Everything runs inside `omarchy-shell`.
- **Same layer namespace as the stock bar** (`omarchy-bar`), so Omarchy's
  layer rules (no open animation, glassy blur) apply unchanged.
- **Answers the `omarchy.bar syncHidden` IPC nudge.** `omarchy toggle bar`
  sends it to whichever bar is active, and the stock bar's handler is gone
  while this bar is loaded.
- **Activation is a trial by default.** It is bound to the Hyprland instance
  and ends at the next login on its own (ARCHITECTURE.md, Trial mode).
- **Control Center bar order is presentation only (CC8.2, CC8.5).** With the
  Control Center enabled and no explicit `hosted` list, the status island
  draws `[indicators] [others] [Bluetooth] [Wi-Fi] [Audio] [Displays]
  [Control Center] [Battery]`. Each indicator is its own native instance and
  button. `WidgetHosting.numberOrder` keeps `SUPER+CTRL+1..9` in configured
  order. A hidden Displays button stays mounted and keeps its number, so no
  later shortcut shifts.
- **Rollback never depends on the shell.** It uses `omarchy bar reset` when
  available, and `jq` on `shell.json` otherwise.

- **Responsive layout as a flex row (CC8.6.3).** The launcher and the status
  island are fixed; the title and media islands are flexible. The clock is
  centred while it can be and shifted whole when it cannot, compacting
  through its existing `maximumWidth`; it is hidden rather than drawn over a
  neighbour. Tiers weigh only the fixed islands, so either flexible island
  can hide before the other. To make room for the clock, only the status
  shortcuts the Control Center already covers (Displays, Bluetooth, Wi-Fi,
  stock audio) are hidden, through the existing `replacedIds`, so the
  widgets stay mounted and numbered. No generic layout engine or overflow
  menu.
- **Over-wide optional widgets give way (CC8.6.3.2, owner-approved option
  C).** When the status island would cover the workspaces even with those
  shortcuts hidden, optional hosted widgets are omitted through the same
  `replacedIds`, one at a time: one the Control Center still reaches
  (*All panels*) first, then the widest. Critical warnings, the Control
  Center and Battery are never omitted, and nothing is omitted for the
  clock. Decisions use the settled width of each candidate presentation,
  stick until their own restore fits with hysteresis, are per output and
  are never saved. Below the essential minimum the overlap is reported as a
  physical limitation. Owner decisions recorded with it: Audio's partial
  parity only as temporary degradation; Battery before the clock; the clock
  may be lost when its minimum cannot fit; the three extra read-only
  Reminder reads per output at mount; the removal of the unused indicator
  strip.
- **Held presses never act after relocation.** The native buttons decide a
  click from a hover state that only pointer motion updates. A hosted slot
  whose drawn box moves away from a held pointer disables its widget until
  the release, which makes Qt cancel the grab. The check runs on the
  geometry-change signals of the pressed widget and each ancestor, so it
  happens as the layout changes, before any later release is delivered
  (CC8.6.5); a per-press `FrameAnimation` remains only as a backstop.
  Supported Qt Quick only: change signals, `Item.enabled` and the delivery
  agent's grab cancellation. No synthetic event, mask change or deferred
  layout.
- **Recording reads are ordered (CC8.6.5, CC8.6.7, CC8.6.9, CC8.6.11).** A change in whether
  the native indicator reports active (including across hosting changes)
  bumps an observation counter that every `--status` read and every click
  records. A superseded read establishes and authorises nothing; ambiguous
  inactivity is confirmed only by a read started after it. A click is
  voided by any later observation and authorised only by its own read,
  matching what the tile showed. Every terminal outcome (success, failure,
  timeout, failure to start) checks supersession first, through one
  completion rule: an older failure never erases a newer active state or
  drops a newer confirmation, and a late exit after a timeout is ignored.
  The authorised command's end is ordered the same way: superseded, it is
  released by that rule, so its failure is never shown over a newer state.
  No session IDs or other authority: the
  native indicator and `--status` remain the only sources.
- **Quick Settings follow native authority.** Screen Recording and
  Passwordless Sudo read the hosted native indicators' own state, which
  Omarchy's helpers refresh on every change, instead of probing again;
  Remote Session reads the native service. An unread state is unknown,
  never off. The action follows the observed state: Stop while recording,
  revoke only for sudo, and while sudo is not reported active the
  owner-approved native Setup › Security menu (`omarchy-menu summon
  setup.security`; the tile never grants). A state the native contract
  cannot establish (sudo or a remote session not reported active, a native
  recording change from active) is never shown as off; a native recording
  change from active is settled by one coalesced `--status` read. The unused `ControlCenterIndicators`
  header strip and its adapter were removed, since the tiles cover it.
