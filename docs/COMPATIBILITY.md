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

Rows marked `F+`/`E+` are newer-upstream capabilities. The code detects them at run time and keeps a safe fallback, and the supported baseline may lack them. Presence is decided apart from compatibility: a capability is present when its file exists and, if the row has a sixth field, that fixed string is in it (the reveal zone's marker is `objectName: "hiddenBlockZone"`; the helpers are present when they exist). Only a present capability has its pattern checked, and a present but incompatible one fails in every mode. `--capabilities` checks only these rows; CI runs it against an extracted Omarchy 4.6.0rc1 tree.

| Capability state | Default | `--advisory` (upstream watch) | `--capabilities` |
|---|---|---|---|
| Absent | `ABSENT` | `WARN` | `FAIL` |
| Present and compatible | pass | pass | pass |
| Present but incompatible | `FAIL` | `FAIL` | `FAIL` |

| Capability (`F+`) | Absent on 4.5.0-3 | Present on 4.6.0rc1 |
|---|---|---|
| Native indicators' outward idle reveal zone (`alongStart`) | Nothing reaches outside the widget; the zero-width slot is harmless (native fixture, 53/53) | The zero-width slot clips the zone; hovering it reveals nothing (native fixture, 53/53) |
| `omarchy-hyprland-monitor-persist` and `-identity` | `display-tx.sh apply` refuses with `persist-unsupported` before any lock, watchdog or `hyprctl` call; native Display settings stay reachable | Apply, confirm and identity-verified persistence as before (display transaction suite) |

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

- **Displays page on Omarchy 4.5:** confirming a display change persists through `omarchy-hyprland-monitor-identity` and `omarchy-hyprland-monitor-persist`, which Omarchy `4.6.0rc1` ships and `4.5.0-3` does not. Without them `display-tx.sh apply` refuses with `persist-unsupported` before arming the watchdog or touching a monitor, and the change is left to native Display settings (`omarchy.monitor`). The persist and identity helpers and the 4.6 outward idle reveal zone of the native indicators (which the Control Center's zero-width slot clips) are newer-upstream capability rows (`F+`): reported `ABSENT` on the 4.5.0-3 baseline, failed wherever they are present but incompatible, and required by `--capabilities`, which CI runs against Omarchy 4.6.0rc1. The refusal is translated (`controlCenter.displays.persistUnsupported`); the helper's JSON code and message are unchanged.

- **Omarchy 4.6.0rc3 (newer target, not the baseline):** the default native indicator inventory adds `PasswordlessLogin` (upstream #20406). With the Control Center enabled, the per-indicator split still filters against the 4.6.0rc1 inventory (`Settings.DEFAULT_INDICATOR_IDS`), so that indicator gets no slot, even when an explicit `items` list names it. Without the Control Center the native inventory is used unchanged. The inventory contract row reports the change (`WARN` with `--advisory`). A correction is proposed, not applied. On a 4.6.0rc3 tree the capability rows pass 3/3, and contract results differ from 4.6.0rc1 only on that row.
- **Upstream watch coverage:** `default/omarchy/` is outside the watcher's sparse checkout, so the two Setup › Security route rows read the same on both sides of every range and never report a change. New files under `shell/plugins/bar/indicators/` are reported only through the inventory row, as a conditional `review`.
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

## Responsive layout

Each output lays its islands out like a flex row (`core/BarLayout.qml`,
`geometry/Layout.mjs`), in logical pixels and the current metrics, with no
resolution breakpoint. The preferred arrangement is
`[Workspaces] [Current Window] … [Clock] … [Media] [Status]`.

- **Fixed islands.** The launcher (workspaces) and the hosted status island
  keep their natural width and never overlap. Nothing is distorted or clipped
  to fit, and no island covers another's hit target.
- **Tiers** weigh only the clock against those two, so the title and media
  islands never force a bar-wide change.
- **Flexible islands.** Current Window takes the room left between the
  launcher and the clock, up to its tier cap. It elides, and it hides below
  `titleMin`. Media takes the room between the clock and the status island.
  It drops its metadata to the existing compact variant, then hides once its
  expanded compact form no longer fits. Either can hide before the other, and
  each returns as its room does. A hidden media island keeps the player and
  its state; the Control Center's media card keeps the controls.
- **Clock** (`Layout.placeClock`). It stays centred while it clears both
  fixed islands by `centerClearance`. Otherwise the whole clock shifts into
  the room between them, the gaps narrowing smoothly to `groupGap`, so it
  never jumps. It drops its weekday and date through `maximumWidth` before
  eliding anything. Its reserve is its widest form (seconds shown), so
  hovering never moves it. If even the time alone does not fit, the clock
  is hidden rather than drawn over a neighbour. The calendar then does not
  open on that output.
- **Redundant status shortcuts** (`Layout.shortcutLevel`). When the
  time-only clock does not fit, the shortcuts the Control Center covers are
  drawn at zero width, one at a time, in this order: an optional Displays
  button, Bluetooth, Wi-Fi, then the stock audio button. This applies only
  while the Control Center is enabled. They use the same `replacedIds`
  mechanism as the hidden Displays button: mounted, numbered, with native
  monitoring, hotkeys and panels intact. They return one at a time with
  `hysteresis` to spare. Third-party audio widgets, the tray, Agents, other
  plugins, critical warnings, the Control Center and Battery are never
  hidden. Parity is partial for audio: while its shortcut is hidden, the
  Control Center keeps volume, mute, outputs and the audio panel, but the
  bar's wheel-to-change-volume and its permanent at-a-glance icon are
  unavailable. The owner accepts this only as temporary responsive
  degradation (CC8.6.3.2). The shortcut is never removed, and it returns
  when there is room.
- **Over-wide optional widgets** (`Layout.omissionOrder`,
  `Layout.omissionStep`, owner-approved option C, CC8.6.3.2). When the
  status island would not fit right of the launcher even with every
  redundant shortcut hidden, optional hosted widgets give way one at a time
  through the same `replacedIds` mechanism (mounted, registered, numbered,
  monitoring kept; panels and hotkeys still open them). A widget the
  Control Center still reaches (its panel under *All panels*) goes before
  one it does not, then the widest, then the later one in the configured
  order. The owner accepts that a widget with no other route is temporarily
  not visible when that is what keeps the geometry safe. Never omitted: the
  native indicators (the critical warnings, including passwordless sudo,
  screen recording and remote session), the Control Center and Battery, and
  nothing is omitted for the clock's sake. The decision uses the island's
  settled width with each candidate presentation (`HostedIsland.settledWidth`),
  so a pending relayout or a slot's transition cannot flip it. Omissions
  stick until their own restore fits with `hysteresis` to spare; the last
  omitted returns first. Each output decides for its own width, and nothing
  is saved to the configuration. A held press on a widget that gives way is
  withdrawn, and its tooltip is cleared. Only while the Control Center is
  enabled: without it the native presentation is kept and an overflow is
  only reported.
- **Critical warnings** stay where the configuration puts them while they
  fit right of the launcher (see *Crowded output* below).

Measured with the native fixture (650 logical px output, Passwordless sudo
and Screen recording active, `tests/fixtures/native-indicators/tst_bar_layout.qml`):

| Hosted utility | Result |
| --- | --- |
| 44 px | Clock shifted, whole; nothing hidden |
| 80 px | Bluetooth hidden; clock shifted, whole |
| 210 px | Bluetooth, Wi-Fi and audio hidden; the clock is hidden (below); workspaces and warnings intact |
| 625 px | The utility gives way (no other route; `layout.omitted`). Bluetooth, Wi-Fi and audio return, the clock is shifted and whole, the status island is 236 px and all five workspace clicks reach their workspace. Before CC8.6.3.2 the island was drawn 771 px wide from x = −133 over the workspaces, and no workspace click reached its workspace |

*The 210 px clock deficit is 42 px.* The time-only clock draws 92 px with
this fixture's font, and the reservation is 93 px (1 px against text-metric
rounding). The launcher and the status island leave 51 px between group
gaps (`test_clockDeficitMeasured`). An earlier estimate of 3 px was wrong:
it used the 54 px elided clock. Existing spacing cannot recover 42 px: all
of the clock's gaps together are 16 px, and gaps below `groupGap` would
merge the islands' 3 px side hit margins. Hiding Battery would free 32 px,
still 10 px short, so Battery keeps its place (and its low-charge warning)
before the clock. Only the 210 px utility itself accounts for the
shortfall.

*No widget gives way for the clock.* The owner accepts losing the clock
when its useful minimum cannot fit, and Battery keeps its priority (and its
low-charge warning) over the clock under extreme pressure.

*Essential minimum.* Below `layout.essentialMinimumWidth` even the essential
layout (workspaces, warnings, Control Center, Battery) does not fit with
every optional widget omitted: `essentialFits` is false, `hostedOverflow`
true, and the status island covers part of the workspaces. That is a
physical limitation, reported and not claimed safe. With the fixture's two
warnings it is 379 logical px (300 px output, `test_essentialLayoutTooWide`).
The warnings stay whole on the output either way.

The practical minimum output width is reported per output as
`layout.minimumWidth`. It is the side margins, the launcher, two group gaps,
the time-only clock and the status island with every redundant shortcut
hidden. On the 650 px output with two warnings and a 44 px utility it is
622 px.

`floating-islands geometry` reports, per output, `layout: { clock
(centered | shifted | hidden), clockMaxWidth, titleShown, mediaShown,
mediaFits, shortcutsHidden, omitted: [{ id, reason: "hostedOverflow",
route: "controlCenterPanel" | "none" }], hostedOverflow, hostedRoom,
minimumWidth, essentialMinimumWidth, essentialFits }` next to the islands'
drawn boxes and hit areas.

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
While the Control Center is enabled, those three stay out of the bar by
default.

**Quick Settings, 5×2.** The grid is Night Light, Stay Awake, Do Not
Disturb, Microphone and Reminder, then Screen Recording, Remote Session,
Passwordless Sudo, Displays and System Update. It uses five even columns
across the dashboard's width, fewer only where it is too narrow, with the
same circular tile, size, glyph size, hover and keyboard model.

Every stateful tile shows authoritative native state, and the action a click
takes follows it (`ControlCenter.tileAction`). A state not read from its
authority is *unknown*: drawn with a muted ring, never as off, and a click
only reads it again.

- **Screen Recording.** There are three kinds of reading:
  - *Explicit reads:* `--status` when the Control Center opens, at the click
    (action-time verification), and once after its own stop.
  - *Passive consumption:* between reads it follows the hosted native Screen
    recording indicator, which the recorder's `omarchy.indicators refresh`
    re-probes on every start and stop (`ControlCenter.nativeIndicatorState`).
    This costs no probe. The native indicator sets `recording = exitCode ===
    0`, so a change to active confirms a recording. A change from active is
    a stop or a failed read, which its contract does not tell apart; the
    tile then shows unknown and reads `--status` once (CC8.6.3.2), unless
    its own explicit read already established that nothing is recording.
    That read joins one already pending (the click's or the post-stop read)
    and starts none while an action runs; it is coalesced, bounded by the
    status timeout and never retried. A confirmed stop restores the record
    glyph; a failed read leaves the tile unknown.
  - *Recurring monitoring:* none. No timer reads the recorder, and the
    confirming read happens only on a native change from active.

  With the native indicator excluded (an explicit `items` list or `hosted`)
  or not hosted, only the explicit reads remain. The tile is correct when
  the Control Center opens and at every click, but does not follow a change
  while it is open.
  - *Idle:* the native record glyph, and a click opens the native start menu.
  - *Recording:* a filled Stop, the active tile, and the name and tooltip
    say *Stop recording*. A click runs the native stop.
  - A click re-reads the status and acts only if it still matches what the
    tile showed. A stop's exit code is not taken as the state: it is read
    again.
  - *Ordering (CC8.6.5, CC8.6.7, CC8.6.9, CC8.6.11).* An *observation* is a change in
    whether the native indicator reports active, either way and across
    hosting changes (an indicator hosted already active counts; its first
    inactive value does not). Active is authoritative; not reported active
    after active (a stop, a failed native read, or no longer hosted) is
    ambiguous. Each read and each click records the observation count.

    | Event | Effect |
    | --- | --- |
    | Click | Records its intent (the state the tile showed) and the count. During a read: waits for it. Busy: refused |
    | Observation | Voids any click recorded before it, queued or reading; a fresh read never revives it. Active: shown at once. Ambiguous: unknown, confirmation pending |
    | Read ends, not superseded | The state; clears a pending confirmation. A queued click whose state still matches starts its own read; a click's own read acts only if it matches |
    | Read ends, superseded | Establishes and authorises nothing: a newer active stays, otherwise unknown with confirmation pending |
    | Read (or its command) fails, times out or fails to start, superseded | Changes nothing the newer observation set (a newer active stays; a newer pending confirmation stays); authorises nothing |
    | Read (or its command) fails, times out or fails to start, not superseded | Unknown; authorises nothing; drops pending confirmation (no retry) |
    | Authorised command exits (any code) or fails to start, superseded | Released by the same rule: its failure is not shown over the newer state; a stop that ran is still read back once (coalesced with the newer confirmation) |
    | Authorised command exits or fails to start, not superseded | Its failure shows; the state stays as read (an exit code is not the state); a stop that ran is read back once |
    | Late exit after a timeout or deactivation | Ignored (Quickshell only sends SIGTERM; `running` stays true until the exit, so nothing starts before it); then a click queued behind it gets its own read, otherwise pending confirmation runs |
    | Adapter free again | A pending confirmation reads once, coalesced with any running read |

    A voided or contradicted click never runs the opposite action: the tile
    shows the newer state and waits for a new click. Reads stay serialized
    and bounded; nothing polls. Under the upstream contract two things
    cannot be made atomic: a recorder change that no native probe reports,
    and the interval between a valid status read and the native command
    it authorises.
- **Remote Session.** Omarchy's remote-session service, with its state and
  peers, as the native indicator reads them. It is informative (a static
  text role, no pointing hand), since there is no native disconnect. While a
  session is active it uses the warning tint, with the peers in its tooltip.
  The service proxy has no loaded flag, and an unloaded one reads inactive.
  So the tile says *No active session reported*, never that none is
  running. With no service, it is unavailable.
- **Passwordless Sudo.** It follows the hosted native Passwordless sudo
  indicator, which the helper refreshes on grant, revoke and expiry, with no
  probe of its own.
  - *Granted:* the native glyph and the warning tint; the name says *Disable
    passwordless sudo*, and a click runs the native indicator's own
    `--disable`, waiting for the native state.
  - *Not reported active:* the tile names *Setup › Security*, and a click
    closes the Control Center and opens Omarchy's menu there
    (`omarchy-menu summon setup.security`, owner-approved CC8.6.3.2). The
    menu's *Passwordless Sudo* entry runs `omarchy-sudo-passwordless` in
    Omarchy's floating terminal, with its own confirmation and password.
    The tile never grants and runs no privilege command.
  - With no hosted native instance to read, it is unknown and offers nothing.
  - Upstream limitation: the native indicator sets `granted = exitCode === 0`
    and its widget reports only active indicators, so a failed read and "not
    granted" look the same. The tile therefore never claims sudo is off: it
    says *Not reported active*. Telling them apart would need a probe of its
    own (each `--active` run is a hardened script and sudo call that can
    log; Omarchy avoids extra probes) or a native status contract.
- **Reminder.** A failed read is unknown, not an empty queue. A click then
  reads again instead of opening the creator.

The bar keeps its own active warnings and native actions. The tiles add
none of them and replace none. The provisional `ControlCenterIndicators`
header strip and its `IndicatorsAdapter` were removed (CC8.6.3.1; the owner
accepted the removal in CC8.6.3.2). They were constructed disabled, no
setting could enable them, and the tiles cover what they would have shown.

**One native instance per indicator.** Each configured indicator entry is
hosted as one native `omarchy.indicators` instance per indicator, through
the native `items` setting with a single item
(`Settings.controlCenterIndicatorRecords`). By default these are Passwordless
sudo, Screen recording, Remote session and Reminder. Each is a separate
status button in its own slot, with the standard footprint, hover and
pressed fill, hit target, native tooltip and native action. The indicators
keep native state, glyphs, probes, refresh (`omarchy.indicators refresh`
fans out to every instance) and registration. An explicit `items` or legacy
`indicators` list keeps its indicators, order and per-item settings. Other
instance settings are copied to each part. Only indicators of the native
inventory become parts, each once, so a group yields at most seven slots.
An unknown id has no native indicator file in either presentation.
`Settings.DEFAULT_INDICATOR_IDS` mirrors the native default inventory, and
the contract fails when upstream changes it.

*Capacity* is charged per configured indicator group, as before splitting,
so the per-indicator slots never displace a configured widget
(`MAX_HOSTED`). Coverage reports `excluded_subset`, not `dropped_capacity`,
when an explicit list names no native indicator.

*Costs.* In steady state each indicator has one native copy per block,
probes on the same native triggers, and refreshes once per
`omarchy.indicators refresh`, as in a single instance. At mount, a native
`omarchy.indicators` instance builds its default inventory before any host
can set its settings: Omarchy's own bar injects settings after the widget
completes, and a registry component offers no earlier hook. The host injects
`settings` before `bar` for this widget, so Passwordless sudo and Screen
recording, which wait for a bar, probe only the configured indicators.
Reminder probes on construction regardless. Measured with the native fixture
when mounting the default Control Center inventory, these are the subprocess
starts per output, as sudo / recording / reminder:

| Presentation | Starts | Expected | Default-inventory extra |
| --- | --- | --- | --- |
| Grouped, one instance, before (CC8.2.1, CC8.5) | 6 (2/2/2) | 3 | 3 |
| Grouped explicit subset, one instance (`items` set) | 4 (1/1/2) | 3 | 1 reminder |
| Native defaults, one instance (no `items`) | 3 (1/1/1) | 3 | none |
| Split, four instances, before (CC8.5) | 15 (5/5/5) | 3 | 12 |
| Split, four instances | 7 (1/1/5) | 3 | 4 reminder |

Each extra is a read-only `omarchy-reminder show --json`. Turning the
Control Center off returns an unconfigured instance to the native defaults,
which is the inventory it builds first anyway: 3 starts, no extra. Turning it
on mounts the split presentation: 7 starts. The split presentation's three
extra read-only reminder reads per output are accepted by the owner
(CC8.6.3.2), kept for independent buttons rather than changing native
internals. The slots it
removes no longer reconfigure on their way out. Before this fix they
received empty settings for an instant and probed the whole default
inventory.

**Active only, including on hover.** The slot's own hover handler blocks
hover from reaching the native widget. That handler is a `HoverHandler`
with `blocking: true`, enabled only for these slots. Presses still reach
the native button's MouseArea. As a result, the native widget never reveals
inactive indicators, and once an activity stops nothing inactive appears
under the pointer. The slot shows the hover fill and the pointing hand. It
also shows the native tooltip, resolved from the native button's registered
hit box and `tooltipText`. Idle instances take no width, gap or hover
target, and the slot clips the native reveal zone. Configuration conflicts:
`alwaysShow: true` (an explicit override) still shows that instance's
inactive glyph, dimmed, as its own button. An explicit list may bring back
Control Center indicators such as Night Light.

**Placement.** The indicator buttons lead the status island, ahead of the
tray, agents and other hosted widgets. They follow the native inventory
order, with item gaps between them and a little extra space after the
group. The island is anchored on the right, so it grows and shrinks on its
left. Every widget to the right of the indicators keeps its position.
When a button closes, the remaining buttons to its right stay put. Buttons
to its left move right into the space it frees, once the 160 ms close ends.

*Crowded output.* The island is anchored on the right. Its room is the
output right of the launcher (`availableWidth`). An active warning may sit
where the configuration puts it while, there, it lies inside that room.
That is decided from how far the first active warning would begin from the
anchored edge in the configured order, not from the island's whole width.
So an explicit order whose warnings fit is kept even when a wide widget
ahead of them does not fit. Otherwise the indicator slots move to the end of
the hosted widgets, right before the Control Center and next to the anchored
edge (`Settings.indicatorsLast`). The slots are moved, not recreated, so
native monitoring continues. The configured placement returns once a status
slot of width is to spare. With no warning active nothing is relocated. Each
output decides for its own width.

`floating-islands geometry` reports, per output, `indicators: { placement,
shown, complete, transitioning, offscreen, buttons }`. Each button carries
`{ id, natural, drawn, hit, scale, transitioning, offscreen, pressWithdrawn
}`. `drawn` is the native button as drawn, mapped and scaled, inside its
slot's clip, which bounds both painting and input. `hit` is that cut to the
window. `complete` counts warnings drawn whole, settled and on the output.
It does not count a warning that is still opening. This is reachability,
which `criticalIndicatorCoverage` (configuration only) does not establish.

*Held press.* A press stays with the item it began on (Qt's grab). The
native button's MouseArea decides `clicked` from a hover state that only a
pointer move updates. A button relocated under a stationary held pointer
would therefore still run its action on release. While a hosted slot is
pressed, its drawn box is checked each frame (`FrameAnimation`, only while
pressed) and, so that no frame is needed, at once whenever the pressed
widget or any ancestor reports a change of position, size or scale (the
layout moving it, the output changing width, the bar changing edge). The
whole drawn rectangle is compared, x, y, width and height (CC8.6.7), and
containment is two-dimensional. A change the native widget makes to its
own private children is not observed; there the native button itself
stops taking the release. The check therefore happens
when the layout changes, before a release that follows can be delivered,
even with no frame in between (CC8.6.5). Once the box has moved and no
longer holds the pointer, the press is withdrawn: the slot's widget is disabled until the release, so Qt cancels
the grab (`MouseArea.canceled`, never `clicked`). Its tooltip and pressed
fill are cleared. The widget that moved under the pointer never had the
press. The layout is never held back. A pointer dragged off an unmoved
button and back keeps the native semantics, and a warning retired during a
press still runs nothing.

**Transitions.** A slot that opens from nothing widens over 200 ms. The
native button is drawn whole from the first frame, scaled to the room
already open. It is never clipped or drawn over a neighbour. Its
legibility and its hit box grow with the transition and reach full size at
its end. The
native button's own 140 ms opacity fade runs too. Closing takes 160 ms. The
button is gone at once and only the emptied space shrinks. Both use
`OutCubic` through `Style.duration`, so with animations off every change is
immediate. Any other change, or an interrupted transition, continues from
the drawn width. The island's drawn width also sets the media budget and
the clock's room, so they move with it.

**Passwordless sudo grant.** The native grant action
(`omarchy-launch-floating-terminal-with-presentation omarchy-sudo-passwordless`)
is the native Omarchy menu entry *Setup → Security → Passwordless Sudo*
(`setup.security.passwordless-sudo`, unconditional). The Control Center
deliberately has no grant action. Its Passwordless Sudo tile revokes only,
and while inactive it is informative and names that route. `alwaysShow: true` or disabling the
Control Center restores the bar glyph. The active warning and its native
revoke click are unchanged.

**Iconography.** The Control Center's Screen Recording, Reminder, Remote
Session and Passwordless Sudo tiles draw the native indicator glyphs
(U+F0EC2, U+F088C, U+F08B9, U+F07F5) in the shell font (`Icons.screenRecord`,
`Icons.reminder`, `Icons.remoteSession`, `Icons.passwordlessSudo`,
`StrokeIcon` `glyph`). Lucide has no faithful equivalent for any of them.
Each glyph is centred on its ink (its tight outline from the shell font's
metrics), in the same 24 x 24 frame as the Lucide icons, as Omarchy's
`OpticalGlyph` centres them in the bar, at the font size it had (CC8.6.3.3).
Centring the text box instead put them up to 3.5 px right and about 1 px
high: a Nerd Font glyph overhangs its advance, and the line box adds the
descent.
While recording, the Screen Recording tile shows the action instead: a
filled Lucide `square` (Stop). The bar glyph says what is happening; the
tile says what a click does. Night Light (moon), Do Not Disturb
(bell-off) and Stay Awake (coffee) keep their Lucide icons, which match the
native symbols in meaning.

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
