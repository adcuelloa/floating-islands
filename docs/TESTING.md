# Testing

Floating Islands separates **isolated automated verification** (safe to run on any checkout, touching nothing outside `/tmp`) from **supervised live Wayland trials** (explicitly armed with automatic rollback).

## Full Isolated Suite

Install the dev-only TypeScript tooling once before running the suite locally (never required to install or run the plugin):

```bash
pnpm install --frozen-lockfile --ignore-scripts
```

```bash
tests/run-all.sh
```

Stages executed in order:

| Stage | Command | What it verifies |
|---|---|---|
| Plugin validation | `omarchy-plugin-validate` | `plugin/manifest.json` schema, plugin ID rules, entry points |
| QML imports | `tests/imports.sh` | Every QML import resolves and stays within the declared allowlist |
| Static lint | `tests/lint.sh` | `qmllint` against installed `qs` modules with `tests/lint-allowlist.txt` |
| Upstream contract | `tests/contract/check-contract.sh` | Symbol-level check of every Omarchy/Quickshell/Hyprland API in `tests/contract/contract.tsv`; a newer-upstream capability (`F+` row) that is absent is reported `ABSENT`, not failed; one that is present but incompatible fails |
| Contract self-test | `tests/contract/self-test.sh` | Proves unrelated upstream edits pass, simulated symbol removals fail, and capability rows are `ABSENT` when missing, required by `--capabilities`, and failed in every mode when present but incompatible |
| Pure JS unit tests | `node --test tests/unit/*.test.mjs` | Layout geometry, tiers, routes, hosting reconciliation, calendar/media, Control Center logic, theme contrast, upstream capability inventory (schema, states, references against the installed Omarchy tree), read-only upstream watcher and aggregation (detectors, ranges, state validation, report schema, correlation, safe rendering; synthetic fixtures only) |
| Static type checks | `tests/typecheck.sh` | Strict TypeScript `checkJs` (`tsc --noEmit`) over Qt-executed `.mjs` modules (`tsconfig.qml.json`) and Node test consumers (`tsconfig.node.json`), plus isolated negative checks |
| Offscreen QML tests | `tests/qml/run.sh` | `qmltestrunner` offscreen component tests with service stubs; fails on unexpected stderr/warnings |
| Native indicators | `ISLANDS_NATIVE_INDICATOR_TEST=1 tests/qml/run.sh` | The installed Omarchy's own indicator widget, staged offscreen (see below) |
| Sandbox script tests | `tests/scripts/isolated.sh tests/scripts/sandbox.test.sh` | Bubblewrap-isolated tests of `install.sh`, `activate.sh`, `rollback.sh`, `uninstall.sh`, `branch-test.sh`, TTY fallback, and atomic `shell.json` edits |
| Display transaction | `tests/scripts/isolated.sh tests/scripts/display-tx.test.sh` (with `ISLANDS_TRIPWIRE_EXTRA`) | `plugin/scripts/display-tx.sh` against mocked `hyprctl`, watchdog and monitor helpers in temporary state: apply, confirm, revert, recovery, timeouts and the `persist-unsupported` refusal. The sandbox also traps `systemctl` and Omarchy's monitor helpers |
| Privacy gate | `tests/privacy.sh` | Blocks current username, home path, hostname, email-shaped text, or key-shaped text |

### CI-only checks

- **Newer-upstream capabilities:** `check-contract.sh --capabilities` against an extracted, sha256-pinned Omarchy `4.6.0rc1-2` tree (never installed or executed) requires every `F+` row.
- **Isolation tripwire:** `isolated.sh` reports through descriptor 7. Descriptor 9 would collide with `display-tx.sh`'s lock, which closes it for its children and would silence a report.
- **Count guard:** `.github/ci/counts.sh` checks every stage's inventory. On the baseline, the contract count is the required rows only (`F+` rows are absent there); `capabilities` counts the `F+` rows on 4.6.0rc1; `displaytx` counts the display transaction checks.

## Running Subsets Without Omarchy Installed

If you are editing pure JavaScript logic or documentation on a non-Arch machine:

```bash
pnpm install --frozen-lockfile --ignore-scripts # one-time dev-only setup for tsc (never required to install or run the plugin)
node --test tests/unit/*.test.mjs
tests/typecheck.sh
tests/privacy.sh
```

Type checking uses development-only pinned `devDependencies` (`package.json` / `pnpm-lock.yaml`, `packageManager: "pnpm@12.16.1"`) at the repository root and produces no build artifacts (`noEmit: true`). `tsconfig.qml.json` automatically includes all `plugin/**/*.mjs` modules, while `tsconfig.node.json` currently covers `tests/unit/layout.test.mjs` (other Node unit tests execute the migrated `.mjs` modules directly and will adopt strict type checking incrementally). Installing or running the plugin under `omarchy-shell` never requires Node.js, pnpm, or TypeScript.

## Installed Native Indicator Fixture

Run `ISLANDS_NATIVE_INDICATOR_TEST=1 tests/qml/run.sh` with the desired Omarchy
tree at `OMARCHY_PATH`. `run-all.sh` runs it against the installed tree; CI
runs it against the 4.5.0-3 baseline (no outward idle reveal zone) and an
extracted Omarchy 4.6.0rc1 tree (with it). The fixture stages the real indicator widget, its seven
indicators, and their native button components. It substitutes synthetic
services and subprocess results. It never executes a native action. It covers
native reveal, click and tooltip delivery, refresh fan-out, service and widget
availability, and indicator continuity when the Control Center entry changes.
With the Control Center enabled (`HostedIsland.dynamicIndicators`, one native
instance per indicator), it also covers zero idle width, leading placement,
per-button hover, pressed fill, tooltip and native action with several
indicators active, the native widget never seeing hover (no reveal, nothing
inactive under the pointer after a stop), a per-frame check while opening and
closing (each glyph inside its own slot and the island, no overlap, no
movement of the widgets to the right), rapid toggling, reduced motion,
active indicators inside the output on a crowded output and across a sweep
of sibling widths, on two outputs of different widths, with hysteresis and
the leading placement restored, measured native subprocess starts for
grouped and split mounts, a second output and Control Center toggles, the optional Displays slot, and the
restored native hover strip with the Control Center disabled. These states are
synthetic. They do not replace a live recording, remote session or sudo
acceptance.

`tst_bar_layout.qml` runs the production layout (`core/BarLayout.qml`, what
`BarSurface` hosts on each output) with those native indicators and Qt's own
pointer dispatch. It traps every command: `Commons.Util`, `Quickshell`
detached runs, every `Process` start and Hyprland dispatches. It covers the
CC8.6.2 cases on a 650 logical px output:

- **Utility widths of 44, 80, 210 and 625 px.** Clicks reach the clock and
  each workspace, and no command runs. Islands and hit areas are apart. The
  warnings are drawn whole. Shortcuts hide where needed. The 625 px utility
  gives way (CC8.6.3.2) and returns, working, once there is room, with the
  same instance, order, numbering and no new probe.
- **Over-wide widgets (CC8.6.3.2).** A widget with a Control Center route
  gives way before one without; two wide widgets compete and return one at
  a time, the last omitted first; without routes the widest goes first. An
  omitted panel widget still opens. Held presses during omission and
  restoration run nothing and leave no tooltip. Narrower than the essential
  layout, `essentialFits` is false with the practical minimum, and at that
  minimum the workspaces are reachable. The settled-width simulation is
  checked against the laid-out island.
- **Held presses.** A press relocated by a neighbour growing or shrinking
  runs nothing on its release, and its tooltip and fill are cleared. A
  button that arrives under a held pointer takes no action. A warning
  retired during a press runs nothing. Drag off and back keeps the native
  semantics, and an ordinary click still acts. A release with no frame
  after the relocation (neighbour growth, output width, several changes in
  one press) runs nothing, a click right after acts, and a stationary click
  with no frame acts (CC8.6.5). CC8.6.7 makes it a matrix: horizontal,
  vertical (top to bottom and back), both at once, a shift that keeps the
  pointer on the button (the native click runs), and a native retirement.
- **Width sweep, 1700 to 600 px and back.** The flexible islands shrink and
  hide one at a time, the clock shifts, a shortcut hides, and everything
  restores. Stage and per-step frames are saved.
- **Matrix.** Threshold stability; per-frame checks while a warning opens
  and closes on a constrained output; two outputs (each omits for its own
  width); 1.25 spacing scale (with the 625 px utility); the Control Center
  disabled (nothing omitted, overflow reported); an explicit order kept
  while its warnings fit.
- **Bar ↔ Control Center agreement.** Screen Recording (started elsewhere,
  stopped from the tile and from the bar: one coalesced confirming read),
  Remote Session and Passwordless Sudo (inactive opens only the native
  Setup › Security menu; active runs only the native revoke), with no probe
  beyond the native indicators' own and that one read.

`tests/qml/tst_quick_settings.qml` covers Recording read ordering (CC8.6.5;
CC8.6.7 adds a data-driven transition matrix of clicks, observations,
hosting changes and read results, each row checking the command that runs,
the read count, the final tile and recovery by a new click, and a timeout):
an informational read during a click never authorises it, an older idle
result never replaces a newer native active observation, a superseded or
failed action read acts on nothing, a contradicting fresh read waits for a
new click, repeated clicks while pending do nothing, and read counts stay
bounded with no recurring read. CC8.6.9 adds the terminal-outcome matrix:
failure, abnormal exit, timeout, timeout with a late exit, and failure to
start, each after a newer active or ambiguous observation and for the
current refresh, confirmation and action read, plus the authorised
command's timeout. The Process stub's opt-in `testTerminates` models
Quickshell's stop (SIGTERM; still running until a late exit) so
serialisation across termination is asserted. CC8.6.11 adds the
authorised command's ends (success, nonzero, abnormal, failure to start,
timeout, late exit) for the start route and Stop, with no, a newer active
or a newer ambiguous observation, asserting the displayed and accessible
status, reads and commands. Representative cases were also run in the
installed Quickshell with synthetic executables only (private evidence).

`tst_quick_settings_grid.qml` renders the dashboard's 5×2 Quick Settings in
synthetic inactive, active and unknown states at 1.0 and 1.25 scale, in a
dark and a light palette. `tests/qml/tst_quick_settings_alignment.qml`
measures every Quick Settings icon's ink centre in its disc, from the
outline (font metrics, path bounds) and from the rendered pixels, at 1.0 and
1.25, with Record and Stop. It first requires that the shell font has each
native glyph: without it every native icon renders as the same missing-glyph
box, which no centring check can judge. CI therefore installs the pinned
`ttf-jetbrains-mono-nerd-basic` that `omarchy` depends on (the bootstrap
installs `omarchy` itself without dependencies).
For private PNG captures, set `ISLANDS_QML_EVIDENCE_DIR` to an existing private
directory outside the checkout and use `QT_SCALE_FACTOR=1.25` to render at 125%.

## Supervised Live Desktop Testing

Offscreen tests use stubs for Hyprland, Pipewire, NetworkManager, BlueZ, UPower, and sysfs backlight files. Changes affecting compositor layout, focus, panels, or hardware adapters should also be verified live:

1. Read [docs/RECOVERY.md](RECOVERY.md) first.
2. From the stock bar, use `scripts/activate.sh --confirm --watchdog 30`.
3. Over an already-installed Floating Islands bar, follow the local-first workflow:
   implement → `scripts/branch-test.sh --arm 45` + `scripts/install.sh` + `omarchy restart shell` (protected preview) → owner feedback → correct → validate (`tests/run-all.sh`) → either `scripts/branch-test.sh --restore` to revert or `scripts/branch-test.sh --accept` to explicitly retain the current local installation without reinstalling or restarting the shell (preserving the prior snapshot under `~/.local/state/islands-branch-test-backups/`). Accepting a local preview is independent of committing, pushing, merging, or publishing changes in git.
4. In PR descriptions, explicitly distinguish **automated/offscreen evidence** from **live Wayland/hardware evidence**.

## Current Verification Coverage (Live vs. Offscreen)

| Area | Live Wayland / Hardware Status | Automated / Offscreen Coverage |
|---|---|---|
| Core bar (islands, workspaces, title, clock, calendar, media, tooltips, hosted widgets, bottom placement, reduced motion, hot reload) | **Verified** on single display (1920×1080 @ 1.25), including a 24-hour supervised trial with unattended watchdog rollback and zero plugin errors | Full unit + QML + sandbox suite |
| Recovery (`rollback.sh` from TTY/minimal PATH, `activate.sh` watchdog, `branch-test.sh` timer restore) | **Verified** live (except real reboot with `islands-branch-restore-boot.service`, which is pending) | Full bubblewrap sandbox suite |
| Control Center (experimental, `bar.islands.controlCenter: false`): service tiles, Pipewire audio, Bluetooth toggle, Power Profiles (AC), built-in display brightness, keyboard navigation | **Partially verified** live (single display, built-in audio sink, Bluetooth adapter-retained path, AC power profiles, built-in `eDP-1` backlight) | Full unit + QML stub suite |
| **Known untested / open live gaps** | Multi-monitor & mixed-scale setups; suspend/resume; real reboot restore; physical Wi-Fi radio toggle; platform-rfkill Bluetooth adapter disappearance; battery-mode power profiles; external monitors (DDC/CI); real AT-SPI screen reader (Orca) | Stubbed where applicable; community testing welcome |
