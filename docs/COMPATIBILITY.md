# Compatibility

## Verified environment

| Component | Version | How it was checked |
|---|---|---|
| Omarchy | 4.5.0-3 (CI pin; initially developed on 4.5.0rc2/rc3) | `pacman -Q`, `omarchy version`, CI `qa` & `sandbox` |
| Shell host | `omarchy-shell`, a single Quickshell process running `$OMARCHY_PATH/shell/shell.qml` | source |
| Quickshell | 0.3.2.r7.g2b4501a-1 | `quickshell --version`, CI `qa` |
| Qt | qt6-base 6.12.0, qt6-declarative 6.12.0 | `pacman -Q`, `qmltestrunner` banner, CI `qa` |
| Hyprland | 0.56.2, Lua configuration | `pacman -Q`, `default/hypr/*.lua` |
| Reference output | 1920×1080 at scale 1.25 → 1536×864 logical | `hyprctl monitors -j` |

These are the versions the contract was verified against. A different
version is not an error: the symbol checks below decide compatibility.

**Omarchy 4.5.0-3** (CI pin; previously checked on `4.5.0rc2`/`rc3`, Quickshell `0.3.2.r7.g2b4501a-1`): the full contract, isolated suite, and `activate.sh --check` pass. Shortcut bindings this bar relies on (`panel = "omarchy.clock"` and `"omarchy.elsewhen"`, `togglePanelAt right`, `shell toggle omarchy.weather`) are pinned in `tests/contract/contract.tsv`.

The experimental Control Center adds `Quickshell.Services.Pipewire`, `Quickshell.Networking`, `Quickshell.Bluetooth`, and `Quickshell.Services.UPower` to the allowlisted imports (`tests/imports.sh`). Wi-Fi and Bluetooth toggles invoke `nmcli radio wifi on|off` and `omarchy-bluetooth-power on|off` (fixed argument arrays, no shell) rather than writing properties directly because Quickshell 0.3.2's `setWifiEnabled` updates local state optimistically even on polkit refusal and BlueZ `Powered` does not persist across rfkill soft blocks.

## Around an Omarchy update

Nothing runs by itself. Use these steps with a persistent selection.

1. **Before updating**, note `omarchy version`, `quickshell --version` and
   `pacman -Q qt6-base`.
2. **After updating**, if any of them changed, run from the repository:
   - `scripts/activate.sh --check` (validate, contract, qmllint; changes
     nothing);
   - `tests/run-all.sh` (isolated).
3. **If either fails, or the bar misbehaves**, run `scripts/rollback.sh`
   (from a TTY if needed). It returns to the stock bar. Re-select later
   with `install.sh` and `activate.sh --confirm --persistent` once the
   contract passes again.

If the bar fails to load after an update, the shell itself falls back to
the stock bar (the load-error fallback in the contract). The selection stays
in `shell.json` until rollback.

## The upstream contract

`tests/contract/contract.tsv` lists every upstream symbol this bar uses, one
per line, with what breaks without it. `tests/contract/check-contract.sh`
checks them against the installed tree. They fall into these areas:

| Area | Covers |
|---|---|
| manifest, selection | `kind: "bar"`, `entryPoints.bar`, `bar.id`, `omarchy bar use/reset`, the validator's rules |
| settings | shell-side edits deep-copy the whole config (unknown keys survive); the scoped `mutateShellConfig`; the CLI's `NORMALIZE` |
| lifecycle | the plugin-bar `Loader`, the load-error fallback, rebuild on hot reload, publication as `shell.bar` |
| inject | `shell`, `manifest`, `barWidgetRegistry` and `barConfig` injection, and re-injection on reload |
| host | the bar members that the shell, notifications and IPC read |
| service | toggling `omarchy.menu`; entry facades for hosted widgets |
| widgets | `PluginBarApi` members and callbacks; registry snapshot shape; `KeyboardPanel`'s use of `barSizeFor` and click targets |
| theme | `Commons.Color` roles, `bar`, `popups` and `tooltip` groups; `Style.duration`, `easeOut`, `spacing.scale`, `fontScale`, `font.family`; live theme push |
| commons | `Util.execArgv`, `execDetached` and `wheelSteps`; `I18n.formatLocale`; `Translations`; `ShellIpc`; `ScreenMoveRemap` |
| hyprland | `o.workspaces.focus`, the `monitor-workspaces` state file, the `omarchy-bar` layer rules, the `bar-off` toggle and its IPC nudge |
| quickshell | `Region` with nested regions, `SystemClock`, `Scope`, `Variants`, `screens`, exclusive zone, layer-shell properties, Hyprland IPC types, `FileView` and `Process` |

The check is symbol-level on purpose. A checksum of the upstream sources would
fail on every unrelated edit. Each row checks one symbol: a regex alternation
may spell one dependency two ways, but never lists several symbols, because
such a row passes while one of them is gone.

Rows marked `F?`/`E?` are conditional: only an opt-in feature (the
experimental Control Center) uses them. They fail the check like any other
row. `check-contract.sh --advisory` reports them as `WARN` instead, for
checking newer upstream revisions; the supported baseline is never checked in
advisory mode.

`tests/contract/self-test.sh` proves both sides: unrelated upstream edits
pass, and simulated removals of symbols the bar uses each fail their own row
and only that row (including one facade callback, one palette role and one
Quickshell property on their own).

**QML imports** are checked separately. `tests/imports.sh` resolves every
import against what is installed, and limits imports to a declared supported
set:

- `QtQuick`, `QtQuick.Shapes`, `QtQuick.Effects`;
- `Quickshell`, `Quickshell.Wayland`, `Quickshell.Hyprland`, `Quickshell.Io`;
- `qs.Commons`, `qs.Ui`.

qmllint does not report an unknown module that contributes no used types,
so it cannot serve as the gate.

**qmllint** runs with `qs` mapped to the shell directory, as Quickshell does.
Its only findings are seven environment false positives, documented in
`tests/lint-allowlist.txt`. Omarchy's own sources produce the same ones:

- Quickshell registers `PanelWindow`'s concrete type at runtime, so qmllint
  reports a file whose root is a `PanelWindow` as "not creatable". It then
  cannot resolve that file's `margins` group.
- `Commons.Color` and `Commons.Style` hold their groups in `QtObject`
  properties whose members qmllint cannot see.

## Native ECMAScript Modules (`.mjs`) and Strict Typing Pilot

### Validated pilot results

`plugin/geometry/Layout.mjs` and `plugin/logic/ClockFormat.mjs` were migrated from legacy `.pragma library` `.js` files to native ECMAScript modules (`.mjs`) with JSDoc type contracts on the supported baseline (Omarchy `4.5.0-3`, Quickshell `0.3.2.r7.g2b4501a-1`, Qt `6.12.0`, CI Node.js `v26.13.0`, CI `pnpm 12.16.1-1`).

**Continuously enforced by repository tests and CI:**
- **Offscreen QML & static validation:** `tests/qml/run.sh` (270 offscreen tests, including all Adaptive Clock tests), `qmllint` (`tests/lint.sh`), `tests/imports.sh`, `omarchy-plugin-validate`, and the bubblewrap sandbox installer suite verify `Layout.mjs` and `ClockFormat.mjs` with zero runtime build step or extra end-user dependencies.
- **Direct Node testing:** Node unit tests import the distributed `plugin/**/*.mjs` files directly without transforming them through `tests/unit/qmljs.mjs`.
- **Strict TypeScript `checkJs` (`tests/typecheck.sh`):** Validates all `plugin/**/*.mjs` modules (`tsconfig.qml.json`) and `tests/unit/layout.test.mjs` (`tsconfig.node.json`), plus isolated negative checks in `/tmp` (including automatic inclusion of newly added `plugin/**/*.mjs` files).

**Verified via out-of-tree isolated runtime probes (not continuously enforced in CI):**
- Isolated offscreen `qmltestrunner` and `quickshell` probes on Qt `6.12.0` / Quickshell `0.3.2.r7.g2b4501a-1` confirmed inter-module relative `import { ... } from "./helper.mjs"`, single-evaluation shared-state module semantics across multiple QML component instances (matching `.pragma library`), direct Quickshell loading of `Layout.mjs` and `ClockFormat.mjs`, and `QJSEngine` standard library feature support.

### Established development conventions

- **Language & typing policy:** Typed QML for presentation/bindings; native `.mjs` with JSDoc + strict `checkJs` for Qt-executed pure logic; TypeScript (or strictly checked `.mjs`) for new Node tooling and tests where practical; legacy `.js` (`.pragma library`) retained only where Qt/Quickshell compatibility requires it; self-contained Bash for `scripts/`.
- **Shared strict baseline (`tsconfig.base.json`):** `strict`, `noEmit`, `allowJs`, `checkJs`, `exactOptionalPropertyTypes`, `noUnusedLocals`, `noUnusedParameters`, `noUncheckedIndexedAccess`, `noImplicitReturns`, `verbatimModuleSyntax`, `isolatedModules`, and `forceConsistentCasingInFileNames`.
- **Qt-executed `.mjs` modules (`tsconfig.qml.json`):** `"include": ["plugin/**/*.mjs"]`, `target: "ES2016"`, `lib: ["ES2016"]`, `module: "NodeNext"`, `moduleResolution: "NodeNext"`, `types: []` — automatically covers newly added `.mjs` modules while blocking Node.js/DOM globals and post-ES2016 stdlib methods.
- **Node-executed tests/tooling (`tsconfig.node.json`):** `target: "ES2024"`, `lib: ["ES2024"]`, `module: "NodeNext"`, `moduleResolution: "NodeNext"`, `erasableSyntaxOnly: true`, `types: ["node"]`. Currently covers `tests/unit/layout.test.mjs`; other Node unit tests execute the migrated `.mjs` modules directly and will be added incrementally.
- **Development package manager:** Pinned `pnpm@12.16.1` (`packageManager` in `package.json`, `pnpm-lock.yaml`, provisioned in CI from the pinned Arch Linux Archive via `pacman` and installed unprivileged with `pnpm install --frozen-lockfile --ignore-scripts`).

### Future migration recommendations

- Migrate remaining pure logic modules under `plugin/logic/`, `plugin/geometry/`, and `plugin/theme/` to `.mjs` with JSDoc contracts incrementally as they are modified (`tsconfig.qml.json` includes `plugin/**/*.mjs` automatically) and switch their unit tests to direct ESM imports.
- Keep `tests/unit/qmljs.mjs` only until all legacy `.js` modules are migrated, and retain legacy `.js` only where a module genuinely requires QML-specific `.import` / `.pragma` semantics.
- Keep `scripts/*.sh` as self-contained Bash with no Node.js, pnpm, or TypeScript dependency.

### Remaining compatibility limitations

- **Qt 6.12 `QJSEngine` standard library ceiling:** Out-of-tree probes on Quickshell `0.3.2` / Qt `6.12.0` confirm ES2016 baseline support (`Array.prototype.includes`, `Number.isFinite`), `Object.entries`, and cherry-picked syntax (`?.`, `??`), while ES2019–ES2022 library additions (`Array.prototype.at`, `Object.fromEntries`, `Object.hasOwn`, `String.prototype.replaceAll`, `structuredClone`) are absent. `tsconfig.qml.json` caps `lib` at `ES2016` accordingly, but `tsc --noEmit` is not a substitute for running offscreen QML/Quickshell tests.
- **Lightweight shell import checker (`tests/imports.sh`):** Validates single-line static `import`/`export ... from` relative specifiers in `plugin/**/*.mjs` and blocks bare/Node specifiers, and is complemented by `tsc --noEmit`. It does not parse dynamic `import()` or multiline import syntax; prefer straightforward single-line static relative imports in Qt-executed `.mjs` modules.
- **Node test coverage scope:** `tsconfig.node.json` currently covers `tests/unit/layout.test.mjs` only; other Node tests execute the migrated `.mjs` modules directly without yet being checked by `tsc`.
- **QML files themselves** remain checked by `qmllint` rather than TypeScript; `checkJs` covers `.mjs` logic and included Node consumers only.

## Upstream capability inventory

`docs/upstream/capabilities.json` maps every Omarchy manifest and platform
contract to how this bar integrates it today, what is intended, where it is
placed, and its compatibility on the supported baseline and on upstream
trunk. `tests/unit/upstream-inventory.test.mjs` validates it. Findings against
newer upstream revisions are in `docs/upstream/`. The planned watcher and
canary are described in [UPSTREAM_WATCH.md](UPSTREAM_WATCH.md).

## Responsive tiers

Logical width decides the tier, not the physical panel. The prototype's 1700 px
threshold assumed CSS pixels. It would have placed a 1920 px panel at
1.25 scale, which is 1536 logical px, in the compact tier.

Tiers are measured at runtime (ARCHITECTURE.md, Geometry). The table below is
the unit-test fixture. Its widths are estimated from the prototype at the
default font size, assuming the planned right-hand islands with media
expanded:

| Output | Logical width | Tier | Title cap |
|---|---|---|---|
| 1920×1080 @1.0 | 1920 | full | 480 |
| 1920×1080 @1.25 | 1536 | full | 372 |
| 1920×1080 @1.5 | 1280 | compact | 240 |
| 1366×768 @1.0 | 1366 | compact | 240 |
| 1366×768 @1.25 | 1093 | compact | 171 |
| 2560×1440 @1.0 | 2560 | full | 480 |
| 2560×1440 @1.25 | 2048 | full | 480 |
| 2560×1440 @1.5 | 1707 | full | 458 |
| 2560×1440 @2.0 | 1280 | compact | 240 |
| 1024 logical | 1024 | minimal | — |

In this MVP the right side holds the hosted widgets, so live tiers will
differ from the fixture according to what the user hosts. The rule is the
same.

**Narrow-width clock degradation and physical floor.** When the available
centred space between the fixed side groups is narrower than the clock's
natural width (including manually forced `full` or `compact` tiers),
`ClockIsland` suppresses supplementary weekday and date labels first and then
elides the time string with right-ellipses, preserving the configured tier and
selected format and restoring everything automatically as soon as space
returns. If fixed side groups alone leave less centred width than the clock's
minimum interactive button size (`buttonMinWidth` plus island padding and
border, 54 px at default scale), the clock stays constrained at that minimum
interactive floor rather than restoring its full natural width; preventing
overlap in that physically over-subscribed configuration requires widening the
output, hiding optional widgets, or using `auto` tier selection.

## Platform and Control Center Constraints

1. **Replacement bars are less trusted than the stock bar.** Hosted widgets
   get a service-less entry facade. They can update their own settings and
   summon their own panel, but a stock widget cannot summon another
   plugin's overlay. As a result:
   - `omarchy.network` loses its speed-test and Wi-Fi QR overlays;
   - `omarchy.monitor` loses its brightness OSD.

   Clones of `omarchy.audio`, `omarchy.media`, `omarchy.monitor` and
   `omarchy.network` keep the OSD they are allowed by `pluginCloneMaySummon`.
2. **No notification history API** for bar plugins; this blocks a native
   notification center (only Do Not Disturb is exposed).
3. **No panel-anchor redirection hook in `PluginBarApi`.** Stock widgets set
   `anchorItem: button` directly on their own `KeyboardPanel`, and `PluginBarApi`
   provides no hook (such as `bar.panelAnchorFor(owner)`) to relocate that anchor
   to a unified Control Center button. Invisible stacked buttons or pointer masks
   are forbidden because they break assistive technology and input boundaries.
4. **External monitors (DDC/CI):** Built-in display brightness uses kernel sysfs
   (`actual_brightness`) and `omarchy-brightness-display`; external monitor
   brightness is not currently supported.
5. **The shell's load-error fallback only catches load errors.** A bar that
   loads but misbehaves stays selected. `activate.sh` verifies the bar over
   IPC after activation, and rolls back if it does not report its surfaces.
6. **`omarchy bar move` and `omarchy bar set` go through the running shell**
   (`moveBarWidget`), not through `jq`. They keep `bar.islands` because the
   shell deep-copies the whole configuration. The contract checks that code;
   the sandbox cannot run it.
7. **Drag-to-reorder** exists in the stock bar only; layout changes go through
   `omarchy bar`. Tooltips are drawn on the bar surface by Floating Islands.
8. **Registry widget components can only be used through a `Loader`.**
   `createObject` on them fails from plugin JavaScript, so hosted widgets are
   injected after construction, as on the stock bar.
9. **IPC targets and hosted widgets after a hot reload:** IPC targets stay
   with the previous registration until the shell restarts, and switching the
   selected bar identity via hot reload (for example, from `omarchy.bar` or
   legacy `islands.bar` to `floating-islands`) can leave hosted status-island
   widgets inactive. `scripts/activate.sh` emits a concise advisory when the
   selected bar identity changes rather than forcing an automatic restart; run
   `omarchy restart shell` explicitly if hosted widgets do not appear or
   respond.
10. **Open upstream questions:** mixed-scale multi-monitor `KeyboardPanel`
    ordering, notification history API for bar plugins, and `PluginBarApi`
    anchor redirection for icon folding.
11. **`KeyboardPanel` outer corner radius:** `qs.Ui.KeyboardPanel` binds its
    private outer `BorderSurface` directly to `Style.cornerRadius` with no
    public radius property. Floating Islands retains `KeyboardPanel` to
    preserve native Wayland focus priming, cross-monitor dismissal, anchoring,
    and popup coordination, and defers custom outer panel corner radius to a
    minimal upstream `KeyboardPanel` extension or future Adaptive Drawers work.

## Status island parity (hosted widgets)

| Widget | Under this bar | Gap and cause |
|---|---|---|
| Wi-Fi/network (`omarchy.network`) | Icon and panel work | Its speed-test and Wi-Fi QR overlays do not open. Replacement bars give widgets a service-less entry facade, and only *clones* of `omarchy.network` may summon `omarchy.speedtest` and `omarchy.wifiqr` (`pluginCloneMaySummon`). Upstream issue #13289 covers the facade |
| Display (`omarchy.monitor`) | Icon and panel work | Its brightness OSD does not appear; same cause (`omarchy.osd` is allowed only for clones) |
| Cloned audio widget | Works, including its volume OSD | A clone of `omarchy.audio` may summon `omarchy.osd` |
| Bluetooth, power, agents, keyboard layout, tray | Work | Tooltips are drawn by this bar (not yet verified live) |

**Supported remedy, not applied here.** Omarchy's own
`omarchy plugin clone omarchy.network` (and `omarchy.monitor`) makes a
user-owned clone. Clones are allowed those overlays under any bar, so this
restores them through a public command with no private interface. It changes
the user's plugin set, so it is left to the user. Otherwise the gaps stay
until #13289 is resolved upstream.

## Stock widgets outside the right section

The stock layout also places widgets in the centre. This bar draws the clock
and media itself and hosts the right section; the rest are not shown unless
asked for. The shell routes a named panel shortcut for a bar widget to the
active bar (`shell.bar.summonBarWidget`, `hideBarWidget`, `isBarWidgetOpen`;
toggle is `isOpen ? hide : summon`), so a widget that is not on this bar
cannot be summoned. `tests/contract/contract.tsv` (area `routes`) pins that
routing and the shortcuts below.

| Widget | Under this bar | Shortcut |
|---|---|---|
| Calendar (`omarchy.clock`) | Native clock island and calendar. `logic/Routes.js` maps the id to the calendar (summon opens on the focused output, hide closes on every output, open while any output shows it). Hover reveals seconds progressively; right-click cycles Omarchy's 10 native horizontal formats (plus custom `format`/`formatAlt`) and persists via `PluginShellApi.updateEntryInline("omarchy.clock", ...)` (falling back to `mutateShellConfig` when `omarchy.clock` is absent from `bar.layout`); middle-click invokes `omarchy-menu-timezone` via `Commons.Util.execArgv`. `Bar.qml` registers `ShellIpc` for `omarchy.clock` (`refresh`, `cycleFormat`, `open`, `close`, `show`, `hide`, `toggle`; `toggleWeekStart` is not implemented because `CalendarView` follows locale week start; hot-reload IPC replacement requires `omarchy restart shell` per item 9 above) | SUPER+CTRL+ALT+D works |
| World clock (`omarchy.elsewhen`) | Not shown by default. `extraHosted: ["omarchy.elsewhen"]` hosts the stock widget itself (one icon button) | SUPER+CTRL+ALT+E works once hosted |
| Weather (`omarchy.weather`) | Not shown by default. `extraHosted: ["omarchy.weather"]` hosts the stock widget (a short label) | SUPER+CTRL+ALT+W (`omarchy-notification-weather`) works once hosted |
| Indicators (`omarchy.indicators`) | Configured instances are hosted in the status island from all layout sections. With the Control Center enabled, they show only while active, before Bluetooth (see Native indicators) | Native indicator clicks and `omarchy.indicators refresh` |
| System update (`omarchy.system-update`) | Not shown | None depends on it; `omarchy update` stays in the menu |

**Visual constraints of `extraHosted`.** The widgets join the status island
after the right section, so the island grows by their width and the title
gets less room (the responsive tiers absorb it). The weather widget hides
itself until a forecast has loaded; until then it takes no room, and whether
its panel can open from a hidden button has not been checked live. Neither
widget has been looked at live in the islands yet.

### Native indicators

Omarchy's `shell/plugins/bar/widgets/Indicators.qml` owns selection, grouping,
actions and the `omarchy.indicators refresh` IPC target. Its manifest supports
multiple instances and the inline `items` and `alwaysShow` settings. The widget
also accepts the legacy `indicators` list. A missing or empty selection loads
the default inventory below. Active indicators are grouped against the fixed
edge, with new content extending away from it. The same widget is hosted per
output, and `BarWidget.broadcast` refreshes all live instances through
`PluginBarApi.moduleWidgets`.

| Indicator | Native authority and pointer interaction |
| --- | --- |
| Passwordless sudo | Critical. `omarchy-sudo-passwordless --active` is probed on load and native refresh, including on enable, disable and expiry. Active click revokes the grant through the native helper, with native failure feedback. Inactive click opens the native grant prompt. |
| Screen recording | Critical. `omarchy-capture-screenrecording --status` reports Omarchy's recorder. Active click stops it and inactive click opens the native recording menu. The installed 4.6 build also shows the recorder microphone's PipeWire level while that capture link is present. This does not represent general microphone use or arbitrary recorders. |
| Remote session | Critical. The native `omarchy.remote-session` service observes gliff sessions. The active glyph and peer tooltip are informational. There is no inactive glyph or disconnect action. |
| Reminder | Informational. The native `omarchy-reminder show --json` refresh loads queued reminders and the tooltip. Click shows the queue or opens the add-reminder flow when empty. A failed read clears the native display. |
| Night Light | Informational. The native `omarchy.nightlight` proxy provides the setting and click toggles it. |
| Do Not Disturb | Informational. The native `omarchy.notifications` proxy provides notification silencing and click toggles it. |
| Stay Awake | Informational. The native `omarchy.idle` proxy provides idle inhibition and click toggles it. |

The implementation above is in `shell/plugins/bar/indicators/` and
`shell/Ui/BarIndicator.qml`, backed by the helpers under `bin/` and the
first-party services under `shell/plugins/services/`. The native buttons
provide pointer actions and tooltips. The inspected Omarchy versions do not set
keyboard handlers, tab stops or explicit accessible names in those buttons.
Floating Islands keeps its bar focusless. Native menus and existing shortcuts
remain the keyboard routes where Omarchy provides them.

With `alwaysShow: true`, inactive revealable glyphs retain their native slots
and dimmed styling. The 4.6 widget also reveals them in the stock tray drawer.
Floating Islands hosts configured tray entries in its status island, where they
follow the same reveal rules as other hosted indicators. The 4.6 widget's hover
zone extends beyond its implicit width. Omarchy 4.5 uses its widget bounds and
can also reveal through the stock bar's centre region. This bar reserves a
small hover strip inside its existing input rectangle when a revealable native
group is idle, so the rest of the inactive row can collapse. A remote-only idle
group takes zero space. The strip is 8 logical px at the default density, plus
the normal spacing from a neighbouring slot. Its native interaction is pointer
hover. The 4.6 native reveal area can cover a button's hover during expansion.
The hosted slot resolves that button's registered hit box after layout settles
and displays its native tooltip text through the existing bar tooltip.

The full-bar API exposes narrow first-party service proxies. The standard
widget entry facade grants routing and settings access but omits those proxies.
Floating Islands forwards only the four required proxies to the registered
first-party indicator widget. Unavailable proxies and failed native probes
retain native behavior. The public proxy for an unloaded service may return
default values, so an idle or empty slot alone cannot establish inactivity.

#### With the Control Center enabled (dynamic presentation)

The Control Center's Quick Settings read and toggle Night Light, Do Not
Disturb and Stay Awake through the same first-party proxies the native
indicators use (`omarchy.nightlight`, `omarchy.notifications`,
`omarchy.idle`), with the same state authority and pending/failed reporting.
While it is enabled, an indicator instance with no `items` (or legacy
`indicators`) list is passed the native default inventory minus those three
through the native `items` setting: Passwordless sudo, Screen recording,
Remote session and Reminder. These remain native widgets with native state,
glyphs, tooltips, actions and refresh. An explicit list, `alwaysShow` and all
other settings are passed through unchanged. `Settings.DEFAULT_INDICATOR_IDS`
mirrors the native default inventory, and the contract fails when upstream
changes it, so a new upstream indicator is reviewed before this subset can
leave it out.

The idle hover strip is not used. The hosted slot clips the widget to its own
width, so an idle instance has zero width, no gap and no hover target. The
native reveal zone, which extends outside the widget, cannot be reached while
idle. The slot is never narrower than its content: it opens at once, so an
active indicator shows in its own space from the first frame (the native
button's own 140 ms opacity fade is its only entrance), never clipped and
never over a neighbour. Only closing animates (160 ms, `OutCubic`, through
`Style.duration`, so zero with animations off). The emptied space shrinks
while nothing is drawn in it. A shrink interrupted by a new state continues
from the drawn width. The island is anchored on the right, so it grows and
shrinks on its left. Bluetooth, Wi-Fi, Audio, the Control Center and Battery
keep their positions. Opening and closing are measured from the island's
drawn width, which is also the width that the media budget and the clock's
room are computed from. Contraction therefore relaxes a width-constrained
media island monotonically over 160 ms. With a crowded right side, the clock
can drop its weekday or date while the media island takes its standard
200 ms to yield to a newly shown indicator. Any hosted widget that grows has
the same effect.

Hovering an active indicator still triggers the native reveal of its inactive
siblings, which is native behaviour. The slot follows it like any other width
change: it opens at once and closes after the pointer leaves. The revealed
glyphs are the inactive Passwordless sudo (grant prompt), Reminder (also in
the Control Center) and Screen recording (also in the Control Center and the
capture menu) glyphs. That hover growth is not driven by a state change. It
cannot be turned off through a supported setting without changing private
native children, so it is left as is.

**Passwordless sudo grant.** The inactive glyph's action
(`omarchy-launch-floating-terminal-with-presentation omarchy-sudo-passwordless`)
is also the native Omarchy menu entry *Setup → Security → Passwordless Sudo*
(`setup.security.passwordless-sudo`, unconditional). That remains the
graphical route while no indicator is active. It is less discoverable than the
hover reveal, and the Control Center deliberately has no grant action.
`alwaysShow: true` or disabling the Control Center restores the bar glyph.
The active warning and its native revoke click are unchanged.

With the Control Center disabled, all of the above is off. The native
inventory, the idle hover strip and the configured order are restored.

`floating-islands geometry` reports configured coverage by critical indicator
type. `floating-islands slots` reports registry and loader state, width and the
idle reveal strip. These diagnostics describe configuration and presentation.
They do not report private reminder or session details. Explicit host or
indicator exclusions are respected and reported as missing coverage. Optional
widgets yield capacity to configured native indicator instances. The same slot
is not added twice when it appears in both automatic and explicit hosting
requests. Deliberately overlapping native instances keep their own settings.

- *System update.* A single dot or glyph that appears only while an update
  is available, with the version in its tooltip and `omarchy update` on a
  click. The stock widget already shows only while an update is available,
  so `extraHosted: ["omarchy.system-update"]` is close to this today (not
  checked live).
