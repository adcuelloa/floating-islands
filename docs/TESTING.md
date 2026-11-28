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
| Upstream contract | `tests/contract/check-contract.sh` | Symbol-level check of every Omarchy/Quickshell/Hyprland API in `tests/contract/contract.tsv` |
| Contract self-test | `tests/contract/self-test.sh` | Proves unrelated upstream edits pass and simulated symbol removals fail |
| Pure JS unit tests | `node --test tests/unit/*.test.mjs` | Layout geometry, tiers, routes, hosting reconciliation, calendar/media, Control Center logic, theme contrast, upstream capability inventory (schema, states, references against the installed Omarchy tree), read-only upstream watcher and aggregation (detectors, ranges, state validation, report schema, correlation, safe rendering; synthetic fixtures only) |
| Static type checks | `tests/typecheck.sh` | Strict TypeScript `checkJs` (`tsc --noEmit`) over Qt-executed `.mjs` modules (`tsconfig.qml.json`) and Node test consumers (`tsconfig.node.json`), plus isolated negative checks |
| Offscreen QML tests | `tests/qml/run.sh` | `qmltestrunner` offscreen component tests with service stubs; fails on unexpected stderr/warnings |
| Sandbox script tests | `tests/scripts/isolated.sh tests/scripts/sandbox.test.sh` | Bubblewrap-isolated tests of `install.sh`, `activate.sh`, `rollback.sh`, `uninstall.sh`, `branch-test.sh`, TTY fallback, and atomic `shell.json` edits |
| Privacy gate | `tests/privacy.sh` | Blocks current username, home path, hostname, email-shaped text, or key-shaped text |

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
tree at `OMARCHY_PATH`. The fixture stages the real indicator widget, its seven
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
