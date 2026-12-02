.pragma library

// General-purpose 24x24 stroke icons for QtQuick.Shapes PathSvg.
//
// Upstream provenance:
//   Source:   https://github.com/lucide-icons/lucide
//   Version:  1.79.0 (six icons from 0.469.0, marked below; Lucide later
//             redrew them; see docs/LICENSING.md)
//   Commit:   c26ce5515667640ca2753e095ba319d225fc0d8d
//   License:  ISC License (Lucide Icons and Contributors) and MIT License
//             (Feather-derived icons, listed in THIRD_PARTY_LICENSES.md).
//             Full license texts live in THIRD_PARTY_LICENSES.md.
//
// Modifications from upstream SVG files:
//   1. SVG <rect>, <circle>, and <line> primitives are converted to equivalent
//      SVG path data so QtQuick.Shapes PathSvg can render them without an SVG
//      or web runtime.
//   2. Leading relative `m` commands on multi-element icons are normalized to
//      absolute `M` (+ `l` when implicit lineto pairs follow) so multiple
//      subpaths concatenate safely inside a single PathSvg string.
//   3. `play` (stroke + fill) and `pause` (fill) use filled rendering to match
//      the media island's visual emphasis; StrokeIcon.qml renders strokes at
//      width 1.8 with round caps and joins.
//
// Native Omarchy icons (launcher logo glyph in LauncherIsland, hosted stock
// widgets) and real DesktopEntries application icons (TitleIsland) are NOT
// defined here and remain untouched.

var provenance = {
  family: "Lucide",
  version: "1.79.0",
  commit: "c26ce5515667640ca2753e095ba319d225fc0d8d",
  license: "ISC AND MIT"
}

// Launcher alternative to the Omarchy logo glyph: Lucide `layout-grid` (ISC).
var grid = {
  stroke: "M4 3h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1z" +
          "M15 3h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1z" +
          "M15 14h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1z" +
          "M4 14h5a1 1 0 0 1 1 1v5a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-5a1 1 0 0 1 1 -1z"
}

// Window-kind fallback symbols (used when titleIcon === "symbol" or no
// DesktopEntries app icon resolves).
// Lucide `terminal` (Feather MIT).
var terminal = { stroke: "M12 19h8M4 17l6 -6 -6 -6" }

// Lucide `globe` (ISC).
var browser = {
  stroke: "M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20M2 12h20"
}

// Lucide `code-xml` (ISC).
var code = { stroke: "M18 16l4 -4 -4 -4M6 8l-4 4 4 4M14.5 4l-5 16" }

// Lucide `file-text` (ISC).
var note = {
  stroke: "M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z" +
          "M14 2v5a1 1 0 0 0 1 1h5M10 9H8M16 13H8M16 17H8"
}

// Desktop with no active window: Lucide `monitor` (Feather MIT).
var empty = {
  stroke: "M4 3h16a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2zM8 21L16 21M12 17L12 21"
}

// Any other application: Lucide `app-window` (ISC).
var generic = {
  stroke: "M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-16a2 2 0 0 1 -2 -2v-12a2 2 0 0 1 2 -2zM10 4v4M2 8h20M6 4v4"
}

// Media controls: Lucide `skip-back`, `skip-forward`, `play`, `pause` (ISC).
// `play` and `pause` are filled for primary transport emphasis.
var previous = {
  stroke: "M17.971 4.285A2 2 0 0 1 21 6v12a2 2 0 0 1-3.029 1.715l-9.997-5.998a2 2 0 0 1-.003-3.432zM3 20V4"
}
var next = {
  stroke: "M21 4v16M6.029 4.285A2 2 0 0 0 3 6v12a2 2 0 0 0 3.029 1.715l9.997-5.998a2 2 0 0 0 .003-3.432z"
}
var play = {
  stroke: "M5 5a2 2 0 0 1 3.008-1.728l11.997 6.998a2 2 0 0 1 .003 3.458l-12 7A2 2 0 0 1 5 19z",
  fill:   "M5 5a2 2 0 0 1 3.008-1.728l11.997 6.998a2 2 0 0 1 .003 3.458l-12 7A2 2 0 0 1 5 19z"
}
var pause = {
  stroke: "",
  fill: "M15 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1 -1 1h-3a1 1 0 0 1 -1 -1v-16a1 1 0 0 1 1 -1z" +
        "M6 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1 -1 1h-3a1 1 0 0 1 -1 -1v-16a1 1 0 0 1 1 -1z"
}

function forKind(kind) {
  if (kind === "terminal") return terminal
  if (kind === "browser") return browser
  if (kind === "code") return code
  if (kind === "note") return note
  if (kind === "empty") return empty
  return generic
}

// Control Center icons (standardized on Lucide 1.79.0 for consistent geometry).
// Lucide `sliders-horizontal` (ISC).
var controlCenter = { stroke: "M10 5H3M12 19H3M14 3v4M16 17v4M21 12h-9M21 19h-5M21 5h-7M8 10v4M8 12H3" }
// Compact two-toggle Control Center symbol on a 24x24 grid. Origin not
// established (no recorded source; matches no Lucide icon): see
// docs/LICENSING.md. Optically centered at 12,12 with a 17x17 footprint
// (~11.3px at 16px).
var controlCenterToggles = {
  stroke: "M7 3.5h10a3.5 3.5 0 0 1 0 7H7a3.5 3.5 0 0 1 0-7z" +
          "M7 13.5h10a3.5 3.5 0 0 1 0 7H7a3.5 3.5 0 0 1 0-7z",
  fill:   "M17 5.35a1.65 1.65 0 1 0 0 3.3a1.65 1.65 0 1 0 0-3.3" +
          "M7 15.35a1.65 1.65 0 1 0 0 3.3a1.65 1.65 0 1 0 0-3.3"
}
// Lucide `moon` (Feather MIT).
var nightlight = {
  stroke: "M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401"
}
// Lucide `coffee` (ISC).
var stayAwake = {
  stroke: "M10 2v2M14 2v2M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1M6 2v2"
}
// Lucide `bell-off` (ISC).
var doNotDisturb = {
  stroke: "M10.268 21a2 2 0 0 0 3.464 0M17 17H4a1 1 0 0 1-.74-1.673C4.59 13.956 6 12.499 6 8a6 6 0 0 1 .258-1.742" +
          "M2 2l20 20M8.668 3.01A6 6 0 0 1 18 8c0 2.687.77 4.653 1.707 6.05"
}
// Lucide `volume-2` (ISC).
var speaker = {
  stroke: "M11 4.702a.705.705 0 0 0-1.203-.498L6.413 7.587A1.4 1.4 0 0 1 5.416 8H3a1 1 0 0 0-1 1v6a1 1 0 0 0 1 1" +
          "h2.416a1.4 1.4 0 0 1 .997.413l3.383 3.384A.705.705 0 0 0 11 19.298z" +
          "M16 9a5 5 0 0 1 0 6M19.364 18.364a9 9 0 0 0 0-12.728"
}
// Lucide `volume-x` (ISC).
var speakerMuted = {
  stroke: "M11 4.702a.7.7 0 0 0-1.203-.498L6.413 7.587A1.4 1.4 0 0 1 5.416 8H3a1 1 0 0 0-1 1v6a1 1 0 0 0 1 1" +
          "h2.416a1.4 1.4 0 0 1 .997.413l3.383 3.384A.7.7 0 0 0 11 19.298z" +
          "M16.5 14.5l5 -5M16.5 9.5l5 5"
}
// Lucide `sun` (ISC).
var brightness = {
  stroke: "M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0M12 2v2M12 20v2M4.93 4.93l1.41 1.41" +
          "M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"
}
// Lucide `wifi` (ISC).
var wifi = {
  stroke: "M12 20h.01M2 8.82a15 15 0 0 1 20 0M5 12.859a10 10 0 0 1 14 0M8.5 16.429a5 5 0 0 1 7 0"
}
// Lucide `bluetooth` (ISC).
var bluetooth = { stroke: "M7 7l10 10 -5 5V2l5 5L7 17" }
// Lucide `chevron-right` (Feather MIT).
var chevron = { stroke: "M9 18l6 -6 -6 -6" }
// Lucide `battery`, tag 0.469.0 (ISC).
var battery = { stroke: "M4 7h12a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2zM22 11v2" }
// Lucide `battery-charging`, tag 0.469.0 (ISC; Feather MIT lineage).
var batteryCharging = { stroke: "M15 7h1a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2h-2M6 7H4a2 2 0 0 0-2 2v6a2 2 0 0 0 2 2h1M11 7l-3 5h4l-3 5M22 11v2" }
// Lucide `music`, tag 0.469.0 (Feather MIT).
var music = { stroke: "M9 18V5l12-2v13M3 18a3 3 0 1 0 6 0a3 3 0 1 0 -6 0M15 16a3 3 0 1 0 6 0a3 3 0 1 0 -6 0" }
// Critical indicator icon: Lucide `mic` (ISC).
var mic = { stroke: "M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3zM19 10v2a7 7 0 0 1-14 0v-2M12 19v3" }
// Native glyphs: where a function shared with Omarchy's own indicators has
// no faithful Lucide equivalent, the Control Center draws the native glyph
// itself (StrokeIcon `glyph`, in the shell's font), so the bar and the
// Control Center show the same symbol. Codepoints are those of the native
// indicator's activeText (tests/contract/contract.tsv).
// Screen Recording: Omarchy's record glyph (U+F0EC2), not a camera.
var screenRecord = { glyph: "\uDB83\uDEC2", stroke: "" }
var screenRecording = screenRecord
// Remote Session: Omarchy's remote-session glyph (U+F08B9).
var remoteSession = { glyph: "\uDB82\uDCB9", stroke: "" }
// Passwordless Sudo: Omarchy's passwordless-sudo glyph (U+F07F5).
var passwordlessSudo = { glyph: "\uDB81\uDFF5", stroke: "" }
// Lucide `square` (Feather MIT), filled: the action of an active recording, Stop.
var stop = { stroke: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z", fill: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z" }
// Lucide `zap`, tag 0.469.0 (ISC; Feather MIT lineage), for Power / Battery & Power.
var power = {
  stroke: "M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z"
}
// Lucide `lock` (Feather MIT) for secured Wi-Fi networks.
var lock = {
  stroke: "M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2zM7 11V7a5 5 0 0 1 10 0v4"
}
// Lucide `check` (Feather MIT) for connected / selected items.
var check = {
  stroke: "M20 6L9 17l-5-5"
}
// Lucide `refresh-cw` (ISC) for Wi-Fi scan / refresh.
var refresh = {
  stroke: "M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8M21 3v5h-5M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16M8 16H3v5"
}
// Lucide `mic` (ISC) / `mic-off`, tag 0.469.0 (ISC; Feather MIT lineage), for Microphone quick toggle.
var microphone = mic
var microphoneOff = {
  stroke: "M2 2l20 20M18.89 13.23A7.12 7.12 0 0 0 19 12v-2M5 10v2a7 7 0 0 0 12 5M15 9.34V5a3 3 0 0 0-5.68-1.33M9 9v3a3 3 0 0 0 5.12 2.12M12 19v3"
}
// Reminder: Omarchy's reminder glyph (U+F088C), not an alarm clock.
var reminder = { glyph: "\uDB82\uDC8C", stroke: "" }
// Lucide `monitor` (Feather MIT) for Displays quick access.
var displays = empty
// Lucide `download` (Feather MIT) for System Update status & action.
var systemUpdate = {
  stroke: "M12 15V3M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M7 10l5 5 5-5"
}
// Lucide `trash`, tag 0.469.0 (Feather MIT), for forgetting a paired Bluetooth device.
var forget = {
  stroke: "M3 6h18M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"
}
