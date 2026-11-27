// Pure display-state mapping, custom-scale validation, draft management,
// native-inspired spatial arrangement, and transaction payload generation
// for the Control Center Displays experience (CC7.1 + CC7.2).
//
// Executed directly by both Qt/QML (QJSEngine, ES2016 stdlib ceiling) and Node
// unit tests (`tests/unit/`), and type-checked by `tsconfig.qml.json`.

/** @typedef {{ label: string, rate: string }} RefreshOption */

/**
 * @typedef {{
 *   value: string,
 *   label: string,
 *   active: boolean,
 *   custom: boolean
 * }} ScaleChipOption
 */

/**
 * @typedef {{
 *   valid: boolean,
 *   scale: number,
 *   normalized: string,
 *   cleanSuggestion: string,
 *   logicalWidth: number,
 *   logicalHeight: number,
 *   reason: string
 * }} ScaleValidation
 */

/**
 * @typedef {{
 *   name: string,
 *   x: number,
 *   y: number,
 *   w: number,
 *   h: number
 * }} LogicalRect
 */

/**
 * @typedef {{
 *   x: number,
 *   y: number,
 *   right: number,
 *   bottom: number,
 *   w: number,
 *   h: number
 * }} LayoutBounds
 */

/**
 * @typedef {{
 *   name: string,
 *   title: string,
 *   make: string,
 *   model: string,
 *   description: string,
 *   builtIn: boolean,
 *   enabled: boolean,
 *   focused: boolean,
 *   width: number,
 *   height: number,
 *   logicalWidth: number,
 *   logicalHeight: number,
 *   physicalWidth: number,
 *   physicalHeight: number,
 *   refreshRate: number,
 *   scale: number,
 *   effectiveScale: string,
 *   scaleValid: boolean,
 *   scaleSuggestion: string,
 *   x: number,
 *   y: number,
 *   transform: number,
 *   rotation: number,
 *   flipped: boolean,
 *   mirrorOf: string,
 *   mirroredBy: string[],
 *   brightness: number,
 *   vrr: boolean,
 *   vrrCapable: boolean,
 *   hdr: boolean,
 *   colorManagement: string,
 *   currentMode: string,
 *   availableModes: string[],
 *   scales: string[],
 *   scaleChips: ScaleChipOption[],
 *   scaleIndex: number,
 *   resolutions: string[],
 *   refreshes: RefreshOption[],
 *   specs: string
 * }} DisplayEntry
 */

/**
 * @typedef {{
 *   name: string,
 *   title: string,
 *   builtIn: boolean,
 *   focused: boolean,
 *   logicalX: number,
 *   logicalY: number,
 *   logicalW: number,
 *   logicalH: number,
 *   x: number,
 *   y: number,
 *   width: number,
 *   height: number,
 *   mirroredBy: string[],
 *   scaleLabel: string,
 *   modeLabel: string
 * }} CanvasRect
 */

/**
 * @typedef {{
 *   rects: CanvasRect[],
 *   bounds: LayoutBounds,
 *   ratio: number,
 *   stackDepth: number,
 *   contentWidth: number,
 *   contentHeight: number
 * }} CanvasGeometry
 */

/**
 * @typedef {{
 *   available: boolean,
 *   brightnessPercent: number,
 *   brightnessAvailable: boolean,
 *   internalMonitor: string,
 *   externalMonitor: string,
 *   internalEnabled: boolean,
 *   mirrorTarget: string,
 *   focusedMonitor: string,
 *   monitorScale: string,
 *   mirrorManaged: boolean,
 *   displays: any[]
 * }} ParsedMonitorState
 */

/**
 * @typedef {{
 *   displays: DisplayEntry[],
 *   enabledDisplays: DisplayEntry[],
 *   disabledDisplays: DisplayEntry[],
 *   layoutRects: LogicalRect[],
 *   mirroredBy: Record<string, string[]>,
 *   mirrored: boolean,
 *   mirrorAvailable: boolean,
 *   bounds: LayoutBounds
 * }} DisplaySnapshot
 */

/**
 * @typedef {{
 *   ok: boolean,
 *   errors: string[]
 * }} DraftValidation
 */

/**
 * @typedef {{
 *   name: string,
 *   mode: string,
 *   position: string,
 *   scale: string,
 *   transform: number,
 *   changed: boolean,
 *   width: number,
 *   height: number,
 *   refreshRate: number,
 *   x: number,
 *   y: number
 * }} TransactionTarget
 */

/**
 * @typedef {{
 *   txId: string,
 *   timeoutSeconds: number,
 *   targets: TransactionTarget[]
 * }} TransactionPayload
 */

/** @type {readonly string[]} */
export const SCALE_PRESETS = ["1", "1.25", "1.6", "2", "3", "4"];

/** @type {readonly number[]} */
export const TEXT_SIZE_STOPS = [9, 10, 11, 12, 14, 16, 20];

const RESOLUTION_LIMIT = 5;
const RESOLUTION_MIN_HEIGHT = 1080;
const REFRESH_MIN = 59.5;
const SAFE_CONNECTOR_RE = /^[A-Za-z0-9._-]+$/;

/**
 * Whether a connector name belongs to a built-in laptop panel, matching
 * Omarchy's `omarchy-monitor-state` and `Model.js` regex.
 * @param {unknown} name
 * @returns {boolean}
 */
export function isInternalConnector(name) {
  return /^(eDP|LVDS|DSI)-/.test(String(name || ""));
}

/**
 * Whether a connector name is safe to pass into Hyprland Lua rules and CLI args.
 * @param {unknown} name
 * @returns {boolean}
 */
export function isSafeConnectorName(name) {
  return SAFE_CONNECTOR_RE.test(String(name || ""));
}

/**
 * Normalizes a numeric scale to at most 2 decimal places as a compact string.
 * @param {unknown} scale
 * @returns {string}
 */
export function normalizeScale(scale) {
  const n = parseFloat(String(scale === undefined || scale === null ? "" : scale));
  if (!Number.isFinite(n) || n <= 0) return "";
  return String(Math.round(n * 100) / 100);
}

/**
 * @param {number} a
 * @param {number} b
 * @returns {number}
 */
function gcd(a, b) {
  let x = Math.abs(Math.round(a));
  let y = Math.abs(Math.round(b));
  while (y) {
    const rem = x % y;
    x = y;
    y = rem;
  }
  return x || 1;
}

/**
 * Rounds a requested scale up to the nearest Hyprland-clean 1/120 divisor for
 * the given pixel mode, matching Omarchy's `Model.cleanScale`.
 * @param {unknown} scale
 * @param {unknown} width
 * @param {unknown} height
 * @returns {string}
 */
export function cleanScale(scale, width, height) {
  const requested = Number(scale);
  const modeWidth = Number(width);
  const modeHeight = Number(height);
  if (
    !Number.isFinite(requested) ||
    !Number.isFinite(modeWidth) ||
    !Number.isFinite(modeHeight) ||
    requested <= 0 ||
    modeWidth <= 0 ||
    modeHeight <= 0
  ) {
    return "";
  }
  const divisor = gcd(Math.round(modeWidth * 120), Math.round(modeHeight * 120));
  let scaleUnits = Math.round(requested * 120);
  if (scaleUnits < 1) scaleUnits = 1;
  if (scaleUnits > divisor) scaleUnits = divisor;
  while (divisor % scaleUnits !== 0) scaleUnits++;
  return normalizeScale(scaleUnits / 120);
}

/**
 * Validates a user-entered or active scale strictly against Hyprland's 1/120
 * whole-logical-pixel divisibility rule and Omarchy's [1, 4] range.
 * Never silently rounds or mutates the requested value; instead reports
 * `cleanSuggestion` and the resulting logical dimensions.
 * @param {unknown} input
 * @param {number} width
 * @param {number} height
 * @param {number} [transform]
 * @returns {ScaleValidation}
 */
export function validateCustomScale(input, width, height, transform) {
  const raw = String(input === undefined || input === null ? "" : input)
    .trim()
    .replace(/[x×]$/i, "")
    .trim();
  if (!raw) {
    return {
      valid: false,
      scale: NaN,
      normalized: "",
      cleanSuggestion: "",
      logicalWidth: 0,
      logicalHeight: 0,
      reason: "empty"
    };
  }
  if (!/^[0-9]+(\.[0-9]+)?$/.test(raw)) {
    return {
      valid: false,
      scale: NaN,
      normalized: "",
      cleanSuggestion: "",
      logicalWidth: 0,
      logicalHeight: 0,
      reason: "nan"
    };
  }
  const value = Number(raw);
  if (!Number.isFinite(value) || value < 1 || value > 4) {
    return {
      valid: false,
      scale: value,
      normalized: normalizeScale(value),
      cleanSuggestion: "",
      logicalWidth: 0,
      logicalHeight: 0,
      reason: "range"
    };
  }
  const w = Number(width);
  const h = Number(height);
  if (!(w > 0 && h > 0)) {
    return {
      valid: false,
      scale: value,
      normalized: normalizeScale(value),
      cleanSuggestion: "",
      logicalWidth: 0,
      logicalHeight: 0,
      reason: "mode"
    };
  }

  const turned = Math.floor(Number(transform) || 0) % 2 === 1;
  const logicalW = Math.round((turned ? h : w) / value);
  const logicalH = Math.round((turned ? w : h) / value);
  const divisor = gcd(Math.round(w * 120), Math.round(h * 120));
  const exactUnits = value * 120;
  const units = Math.round(exactUnits);
  const compatible = units >= 120 && units <= 480 && Math.abs(exactUnits - units) < 0.05 && divisor % units === 0;
  const suggestion = cleanScale(value, w, h);

  return {
    valid: compatible,
    scale: value,
    normalized: normalizeScale(value),
    cleanSuggestion: suggestion,
    logicalWidth: logicalW,
    logicalHeight: logicalH,
    reason: compatible ? "" : "incompatible"
  };
}

/**
 * Deduplicates scale presets that collapse to the same Hyprland-clean scale.
 * @param {readonly string[] | null | undefined} scales
 * @param {number} width
 * @param {number} height
 * @returns {string[]}
 */
export function availableScales(scales, width, height) {
  const list = scales && typeof scales.length === "number" ? scales : SCALE_PRESETS;
  if (!(Number(width) > 0 && Number(height) > 0)) {
    /** @type {string[]} */
    const out = [];
    for (let i = 0; i < list.length; i++) out.push(String(list[i]));
    return out;
  }

  /** @type {Record<string, { value: string, index: number, distance: number }>} */
  const byEffective = {};
  for (let i = 0; i < list.length; i++) {
    const raw = String(list[i]);
    const requested = Number(raw);
    const effective = Number(cleanScale(requested, width, height));
    if (!Number.isFinite(requested) || !Number.isFinite(effective)) continue;
    const key = normalizeScale(effective);
    const distance = Math.abs(requested - effective);
    const existing = byEffective[key];
    if (!existing || distance < existing.distance) {
      byEffective[key] = { value: raw, index: i, distance: distance };
    }
  }

  const keys = Object.keys(byEffective);
  /** @type {{ value: string, index: number, distance: number }[]} */
  const items = [];
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (k !== undefined && byEffective[k] !== undefined) {
      items.push(/** @type {{ value: string, index: number, distance: number }} */ (byEffective[k]));
    }
  }
  items.sort(function (a, b) {
    return a.index - b.index;
  });
  return items.map(function (c) {
    return c.value;
  });
}

/**
 * Finds the index in `scales` whose clean scale matches `currentScale`.
 * @param {readonly string[] | null | undefined} scales
 * @param {number} currentScale
 * @param {number} width
 * @param {number} height
 * @returns {number}
 */
export function matchingScaleIndex(scales, currentScale, width, height) {
  const current = Number(currentScale);
  if (!scales || typeof scales.length !== "number" || !Number.isFinite(current)) return -1;
  let bestIndex = -1;
  let bestDistance = Infinity;
  const normalizedCurrent = normalizeScale(current);
  for (let i = 0; i < scales.length; i++) {
    if (cleanScale(scales[i], width, height) !== normalizedCurrent) continue;
    const distance = Math.abs(Number(scales[i]) - current);
    if (distance < bestDistance) {
      bestIndex = i;
      bestDistance = distance;
    }
  }
  return bestIndex;
}

/**
 * Builds the scale chip list for a display, always including native clean
 * presets AND injecting the active scale (marked `custom: true`) when it is
 * not already represented among the presets (e.g. `1.5×`).
 * @param {readonly string[] | null | undefined} presets
 * @param {number} activeScale
 * @param {number} width
 * @param {number} height
 * @returns {ScaleChipOption[]}
 */
export function scaleChipOptions(presets, activeScale, width, height) {
  const base = availableScales(presets, width, height);
  const activeNorm = normalizeScale(activeScale);
  /** @type {ScaleChipOption[]} */
  const chips = [];
  let matched = false;

  for (let i = 0; i < base.length; i++) {
    const cleanVal = width > 0 && height > 0 ? cleanScale(base[i], width, height) : normalizeScale(base[i]);
    if (!cleanVal) continue;
    const isActive = activeNorm !== "" && cleanVal === activeNorm;
    if (isActive) matched = true;
    chips.push({
      value: cleanVal,
      label: cleanVal + "×",
      active: isActive,
      custom: false
    });
  }

  if (activeNorm !== "" && !matched) {
    chips.push({
      value: activeNorm,
      label: activeNorm + "×",
      active: true,
      custom: true
    });
    chips.sort(function (a, b) {
      return Number(a.value) - Number(b.value);
    });
  }

  return chips;
}

/**
 * Curated resolution choices for a display (same aspect ratio down to 1080p,
 * smallest first, always including the active mode), matching Omarchy's Model.js.
 * @param {readonly unknown[] | null | undefined} availableModes
 * @param {number} width
 * @param {number} height
 * @returns {string[]}
 */
export function resolutionOptions(availableModes, width, height) {
  if (!availableModes || typeof availableModes.length !== "number") return [];

  /** @type {Record<string, { w: number, h: number }>} */
  const sizes = {};
  for (let i = 0; i < availableModes.length; i++) {
    const match = /^(\d+)x(\d+)@/.exec(String(availableModes[i]));
    if (!match) continue;
    const w = Number(match[1]);
    const h = Number(match[2]);
    if (w > 0 && h > 0) sizes[w + "x" + h] = { w: w, h: h };
  }

  const keys = Object.keys(sizes);
  if (keys.length === 0) return [];
  /** @type {{ w: number, h: number }[]} */
  const all = [];
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (k !== undefined && sizes[k] !== undefined) {
      all.push(/** @type {{ w: number, h: number }} */ (sizes[k]));
    }
  }
  all.sort(function (a, b) {
    return b.w * b.h - a.w * a.h || b.w - a.w;
  });

  const nativeMode = all[0];
  if (!nativeMode) return [];
  const aspect = nativeMode.w / nativeMode.h;
  const options = all
    .filter(function (size) {
      return size.h >= RESOLUTION_MIN_HEIGHT && Math.abs(size.w / size.h - aspect) < 0.01;
    })
    .slice(0, RESOLUTION_LIMIT)
    .map(function (size) {
      return size.w + "x" + size.h;
    });

  const current = Number(width) + "x" + Number(height);
  if (sizes[current] && options.indexOf(current) < 0) {
    options.push(current);
    options.sort(function (a, b) {
      const sa = sizes[a];
      const sb = sizes[b];
      if (!sa || !sb) return 0;
      return sb.w * sb.h - sa.w * sa.h;
    });
  }
  return options.reverse();
}

/**
 * Compact pill label for a pixel resolution (`4K`, `1440p`, `1080p`, etc.).
 * @param {unknown} resolution
 * @returns {string}
 */
export function resolutionLabel(resolution) {
  const match = /^(\d+)x(\d+)$/.exec(String(resolution || ""));
  if (!match) return String(resolution || "");
  const w = Number(match[1]);
  const h = Number(match[2]);
  if (h >= 4320) return "8K";
  if (w >= 6000) return "6K";
  if (w >= 5120 && h >= 2880) return "5K";
  if (w >= 5120 && h >= 2160) return "5K2K";
  if (w >= 3840 && h >= 2160) return "4K";
  return h + "p";
}

/**
 * Available refresh rates at the display's active resolution (slowest first).
 * @param {readonly unknown[] | null | undefined} availableModes
 * @param {number} width
 * @param {number} height
 * @returns {RefreshOption[]}
 */
export function refreshOptions(availableModes, width, height) {
  if (!availableModes || typeof availableModes.length !== "number") return [];
  const prefix = Number(width) + "x" + Number(height) + "@";
  /** @type {Record<string, number>} */
  const rates = {};
  for (let i = 0; i < availableModes.length; i++) {
    const mode = String(availableModes[i]);
    if (mode.indexOf(prefix) !== 0) continue;
    const rate = parseFloat(mode.slice(prefix.length));
    if (!(rate >= REFRESH_MIN)) continue;
    const whole = String(Math.round(rate));
    const prev = rates[whole];
    if (prev === undefined || rate > prev) rates[whole] = rate;
  }

  const wholes = Object.keys(rates)
    .map(function (k) {
      return Number(k);
    })
    .sort(function (a, b) {
      return a - b;
    });
  const highest = wholes.length > 0 ? wholes[wholes.length - 1] : 0;
  if (wholes.length < 2 || highest === undefined || highest <= 60) return [];
  return wholes.map(function (whole) {
    const exact = rates[String(whole)] || whole;
    return { label: String(whole), rate: String(Number(exact.toFixed(2))) };
  });
}

/**
 * Best advertised refresh rate for a target pixel size (keeping current rate if
 * supported, otherwise picking the fastest advertised rate for that size).
 * @param {readonly unknown[] | null | undefined} availableModes
 * @param {number} width
 * @param {number} height
 * @param {number} preferredRate
 * @returns {number}
 */
export function bestRefreshForMode(availableModes, width, height, preferredRate) {
  if (!availableModes || typeof availableModes.length !== "number") return preferredRate || 60;
  const prefix = Number(width) + "x" + Number(height) + "@";
  let fastest = 0;
  let matched = 0;
  for (let i = 0; i < availableModes.length; i++) {
    const mode = String(availableModes[i]);
    if (mode.indexOf(prefix) !== 0) continue;
    const rate = parseFloat(mode.slice(prefix.length));
    if (!Number.isFinite(rate) || rate <= 0) continue;
    if (rate > fastest) fastest = rate;
    if (preferredRate > 0 && Math.abs(rate - preferredRate) < 0.5) matched = rate;
  }
  return matched > 0 ? matched : (fastest > 0 ? fastest : (preferredRate || 60));
}

/**
 * Rotation angle in degrees (0, 90, 180, 270) from a Hyprland transform 0..7.
 * @param {unknown} transform
 * @returns {number}
 */
export function rotationDegrees(transform) {
  const t = Number(transform);
  if (!Number.isFinite(t) || t < 0) return 0;
  return (Math.floor(t) % 4) * 90;
}

/**
 * Whether a Hyprland transform (4..7) includes a horizontal flip.
 * @param {unknown} transform
 * @returns {boolean}
 */
export function isFlippedTransform(transform) {
  const t = Number(transform);
  return Number.isFinite(t) && Math.floor(t) >= 4;
}

/**
 * Logical footprint of a display in Hyprland layout space (post-scale and
 * post-rotation).
 * @param {{ name?: unknown, x?: unknown, y?: unknown, width?: unknown, height?: unknown, scale?: unknown, transform?: unknown }} display
 * @returns {LogicalRect}
 */
export function logicalRect(display) {
  const scale = Number(display && display.scale) > 0 ? Number(display.scale) : 1;
  let w = Math.max(1, Math.round(Number(display && display.width) / scale) || 1);
  let h = Math.max(1, Math.round(Number(display && display.height) / scale) || 1);
  const transform = Number(display && display.transform) || 0;
  if (Math.floor(transform) % 2 === 1) {
    const tmp = w;
    w = h;
    h = tmp;
  }
  return {
    name: String((display && display.name) || ""),
    x: Number(display && display.x) || 0,
    y: Number(display && display.y) || 0,
    w: w,
    h: h
  };
}

/**
 * Plain copy of logical rects.
 * @param {readonly LogicalRect[] | null | undefined} rects
 * @returns {LogicalRect[]}
 */
export function copyRects(rects) {
  /** @type {LogicalRect[]} */
  const list = [];
  if (!rects) return list;
  for (let i = 0; i < rects.length; i++) {
    const r = rects[i];
    if (r) list.push({ name: r.name, x: r.x, y: r.y, w: r.w, h: r.h });
  }
  return list;
}

/**
 * Whether two logical rectangles overlap.
 * @param {LogicalRect} a
 * @param {LogicalRect} b
 * @returns {boolean}
 */
export function overlaps(a, b) {
  return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

/**
 * Bounding box of a list of logical rects.
 * @param {readonly LogicalRect[]} rects
 * @returns {LayoutBounds}
 */
export function layoutBounds(rects) {
  if (!rects || rects.length === 0) {
    return { x: 0, y: 0, right: 0, bottom: 0, w: 0, h: 0 };
  }
  let minX = Infinity;
  let minY = Infinity;
  let maxR = -Infinity;
  let maxB = -Infinity;
  for (let i = 0; i < rects.length; i++) {
    const r = rects[i];
    if (!r) continue;
    if (r.x < minX) minX = r.x;
    if (r.y < minY) minY = r.y;
    if (r.x + r.w > maxR) maxR = r.x + r.w;
    if (r.y + r.h > maxB) maxB = r.y + r.h;
  }
  if (!Number.isFinite(minX)) {
    return { x: 0, y: 0, right: 0, bottom: 0, w: 0, h: 0 };
  }
  return {
    x: minX,
    y: minY,
    right: maxR,
    bottom: maxB,
    w: Math.max(1, maxR - minX),
    h: Math.max(1, maxB - minY)
  };
}

/**
 * Shifts a layout so its top-left corner starts at 0x0.
 * @param {readonly LogicalRect[]} rects
 * @returns {LogicalRect[]}
 */
export function normalizeLayout(rects) {
  const bounds = layoutBounds(rects);
  return rects.map(function (r) {
    return { name: r.name, x: r.x - bounds.x, y: r.y - bounds.y, w: r.w, h: r.h };
  });
}

/**
 * @param {number} pos
 * @param {number} size
 * @param {number} start
 * @param {number} length
 * @param {number} snap
 * @returns {number}
 */
function alignAlong(pos, size, start, length, snap) {
  const aligned = Math.round(Math.max(start - size + 1, Math.min(start + length - 1, pos)));
  const targets = [start, start + (length - size) / 2, start + length - size];
  let best = aligned;
  let bestDist = snap;
  for (let i = 0; i < targets.length; i++) {
    const t = targets[i];
    if (t === undefined) continue;
    const dist = Math.abs(aligned - t);
    if (dist <= bestDist) {
      best = Math.round(t);
      bestDist = dist;
    }
  }
  return best;
}

/**
 * Snaps a dragged display against an edge of another display without overlaps,
 * normalizing the resulting layout to 0x0 (matching Omarchy's `Model.dropDisplay`).
 * @param {readonly LogicalRect[]} rects
 * @param {string} name
 * @param {number} x
 * @param {number} y
 * @param {number} snap
 * @returns {LogicalRect[] | null}
 */
export function dropDisplay(rects, name, x, y, snap) {
  const all = copyRects(rects);
  /** @type {LogicalRect | null} */
  let moving = null;
  /** @type {LogicalRect[]} */
  const others = [];
  for (let i = 0; i < all.length; i++) {
    const r = all[i];
    if (!r) continue;
    if (r.name === name) moving = r;
    else others.push(r);
  }
  if (!moving || others.length === 0) return null;

  /** @type {LogicalRect | null} */
  let best = null;
  let bestDist = Infinity;
  for (let j = 0; j < others.length; j++) {
    const other = others[j];
    if (!other) continue;
    const alongY = alignAlong(y, moving.h, other.y, other.h, snap);
    const alongX = alignAlong(x, moving.w, other.x, other.w, snap);
    const candidates = [
      { x: other.x - moving.w, y: alongY },
      { x: other.x + other.w, y: alongY },
      { x: alongX, y: other.y - moving.h },
      { x: alongX, y: other.y + other.h }
    ];
    for (let c = 0; c < candidates.length; c++) {
      const cand = candidates[c];
      if (!cand) continue;
      /** @type {LogicalRect} */
      const placed = { name: name, x: cand.x, y: cand.y, w: moving.w, h: moving.h };
      let hit = false;
      for (let k = 0; k < others.length; k++) {
        const o = others[k];
        if (o && overlaps(placed, o)) {
          hit = true;
          break;
        }
      }
      if (hit) continue;
      const dx = placed.x - x;
      const dy = placed.y - y;
      const dist = Math.sqrt(dx * dx + dy * dy);
      if (dist < bestDist) {
        best = placed;
        bestDist = dist;
      }
    }
  }
  if (!best) return null;
  const chosen = best;
  return normalizeLayout(
    all.map(function (r) {
      return r.name === name ? chosen : r;
    })
  );
}

/**
 * Places a display to one side (`"left" | "right" | "above" | "below"`) of all
 * other displays, centered along that edge (matching Omarchy's `Model.placeDisplay`).
 * @param {readonly LogicalRect[]} rects
 * @param {string} name
 * @param {string} side
 * @returns {LogicalRect[] | null}
 */
export function placeDisplay(rects, name, side) {
  const all = copyRects(rects);
  /** @type {LogicalRect | null} */
  let moving = null;
  /** @type {LogicalRect[]} */
  const others = [];
  for (let i = 0; i < all.length; i++) {
    const r = all[i];
    if (!r) continue;
    if (r.name === name) moving = r;
    else others.push(r);
  }
  if (!moving || others.length === 0) return null;

  const bounds = layoutBounds(others);
  const centerX = Math.round(bounds.x + (bounds.w - moving.w) / 2);
  const centerY = Math.round(bounds.y + (bounds.h - moving.h) / 2);
  const point =
    side === "left"
      ? { x: bounds.x - moving.w, y: centerY }
      : side === "right"
        ? { x: bounds.right, y: centerY }
        : side === "above"
          ? { x: centerX, y: bounds.y - moving.h }
          : { x: centerX, y: bounds.bottom };
  return dropDisplay(all, name, point.x, point.y, Infinity);
}

/**
 * Whether two layouts place every display at the exact same coordinates.
 * @param {readonly LogicalRect[] | null | undefined} a
 * @param {readonly LogicalRect[] | null | undefined} b
 * @returns {boolean}
 */
export function sameLayout(a, b) {
  if (!a || !b || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) {
    const ra = a[i];
    if (!ra) return false;
    /** @type {LogicalRect | null} */
    let match = null;
    for (let j = 0; j < b.length; j++) {
      const rb = b[j];
      if (rb && rb.name === ra.name) {
        match = rb;
        break;
      }
    }
    if (!match || match.x !== ra.x || match.y !== ra.y) return false;
  }
  return true;
}

/**
 * Trusted pixel density (ppi) from EDID physical size, or 0 when unreliable.
 * @param {number} width
 * @param {number} height
 * @param {number} physicalWidth
 * @param {number} physicalHeight
 * @returns {number}
 */
export function pixelDensity(width, height, physicalWidth, physicalHeight) {
  if (!(width > 0 && height > 0 && physicalWidth > 0 && physicalHeight > 0)) return 0;
  const across = width / (physicalWidth / 25.4);
  const down = height / (physicalHeight / 25.4);
  if (Math.abs(across - down) / Math.max(across, down) > 0.1) return 0;
  const ppi = Math.round((across + down) / 2);
  return ppi >= 50 && ppi <= 600 ? ppi : 0;
}

/**
 * Human-friendly display title: built-in label for internal panels, else model
 * (skipping hex panel codes), else make, else connector name.
 * @param {{ name?: unknown, make?: unknown, model?: unknown } | null | undefined} display
 * @param {string} [builtInLabel]
 * @returns {string}
 */
export function displayTitle(display, builtInLabel) {
  const name = String((display && display.name) || "");
  if (isInternalConnector(name)) return builtInLabel || "Built-in Display";
  const model = String((display && display.model) || "").trim();
  if (model && !/^(0x)?[0-9a-f]+$/i.test(model)) return model;
  return String((display && display.make) || "").trim() || name;
}

/**
 * Concise technical summary string: e.g. `1920×1080 · 144 Hz · 145 ppi`.
 * @param {{ width?: unknown, height?: unknown, refreshRate?: unknown, physicalWidth?: unknown, physicalHeight?: unknown } | null | undefined} display
 * @returns {string}
 */
export function displaySpecs(display) {
  if (!display) return "";
  /** @type {string[]} */
  const parts = [];
  const width = Number(display.width);
  const height = Number(display.height);
  if (width > 0 && height > 0) parts.push(width + "×" + height);
  const refresh = Math.round(Number(display.refreshRate));
  if (refresh > 0) parts.push(refresh + " Hz");
  const ppi = pixelDensity(width, height, Number(display.physicalWidth), Number(display.physicalHeight));
  if (ppi > 0) parts.push(ppi + " ppi");
  return parts.join(" · ");
}

/**
 * Parses the 9-line stdout format emitted by `omarchy-monitor-state`.
 * @param {unknown} raw
 * @returns {ParsedMonitorState}
 */
export function parseMonitorStateOutput(raw) {
  const text = String(raw || "");
  if (!text.trim()) {
    return {
      available: false,
      brightnessPercent: 0,
      brightnessAvailable: false,
      internalMonitor: "",
      externalMonitor: "",
      internalEnabled: false,
      mirrorTarget: "",
      focusedMonitor: "",
      monitorScale: "",
      mirrorManaged: false,
      displays: []
    };
  }
  const lines = text.split("\n");
  const brightnessStr = String(lines[0] || "").trim();
  const parsedBrightness = parseInt(brightnessStr, 10);
  const brightnessAvailable =
    brightnessStr !== "" && brightnessStr !== "unavailable" && Number.isFinite(parsedBrightness);

  /** @type {any[]} */
  let displays = [];
  try {
    const parsed = JSON.parse(String(lines[7] || "[]").trim() || "[]");
    if (Array.isArray(parsed)) displays = parsed;
  } catch (_e) {
    displays = [];
  }

  return {
    available: displays.length > 0,
    brightnessPercent: brightnessAvailable ? Math.max(0, Math.min(100, parsedBrightness)) : 0,
    brightnessAvailable: brightnessAvailable,
    internalMonitor: String(lines[1] || "").trim(),
    externalMonitor: String(lines[2] || "").trim(),
    internalEnabled: String(lines[3] || "").trim() !== "",
    mirrorTarget: String(lines[4] || "").trim(),
    focusedMonitor: String(lines[5] || "").trim(),
    monitorScale: normalizeScale(String(lines[6] || "").trim()),
    mirrorManaged: String(lines[8] || "").trim() === "on",
    displays: displays
  };
}

/**
 * Extracts raw display objects from Quickshell's reactive `Hyprland.monitors`.
 * @param {readonly any[] | null | undefined} monitors
 * @returns {any[]}
 */
export function fromHyprlandMonitors(monitors) {
  if (!monitors || typeof monitors.length !== "number") return [];
  /** @type {Record<string, string>} */
  const idToName = {};
  for (let i = 0; i < monitors.length; i++) {
    const m = monitors[i];
    if (!m) continue;
    const ipc = m.lastIpcObject || {};
    const id = m.id !== undefined ? m.id : ipc.id;
    const name = String(m.name || ipc.name || "");
    if (id !== undefined && name) idToName[String(id)] = name;
  }

  /** @type {any[]} */
  const out = [];
  for (let i = 0; i < monitors.length; i++) {
    const m = monitors[i];
    if (!m) continue;
    const ipc = m.lastIpcObject || {};
    const name = String(m.name || ipc.name || "");
    if (!name) continue;
    const rawMirror = ipc.mirrorOf !== undefined && ipc.mirrorOf !== null ? String(ipc.mirrorOf) : "none";
    const resolvedMirror = rawMirror === "none" || rawMirror === "" ? "none" : (idToName[rawMirror] || rawMirror);
    const hw = ipc.hardwareDetails || {};
    out.push({
      name: name,
      make: String(ipc.make || ""),
      model: String(ipc.model || ""),
      description: String(m.description || ipc.description || ""),
      enabled: ipc.disabled !== true,
      focused: m.focused === true || ipc.focused === true,
      width: Number(m.width || ipc.width || 0),
      height: Number(m.height || ipc.height || 0),
      physicalWidth: Number(ipc.physicalWidth || 0),
      physicalHeight: Number(ipc.physicalHeight || 0),
      refreshRate: Number(ipc.refreshRate || 0),
      scale: Number(m.scale || ipc.scale || 1),
      x: Number(m.x !== undefined ? m.x : (ipc.x || 0)),
      y: Number(m.y !== undefined ? m.y : (ipc.y || 0)),
      transform: Number(ipc.transform || 0),
      mirrorOf: resolvedMirror,
      availableModes: Array.isArray(ipc.availableModes) ? ipc.availableModes : [],
      brightness: null,
      vrr: ipc.vrr === true,
      vrrCapable: hw.vrrCapable === true,
      hdr: hw.hdr === true,
      colorManagement: String(ipc.colorManagementPreset || "")
    });
  }
  return out;
}

/**
 * Normalizes a single raw display record into a UI-ready `DisplayEntry`.
 * @param {any} raw
 * @param {Record<string, string[]>} mirroredByMap
 * @param {string} [builtInLabel]
 * @returns {DisplayEntry}
 */
export function normalizeDisplay(raw, mirroredByMap, builtInLabel) {
  const name = String((raw && raw.name) || "");
  const width = Math.max(0, Number(raw && raw.width) || 0);
  const height = Math.max(0, Number(raw && raw.height) || 0);
  const scale = Number(raw && raw.scale) > 0 ? Number(raw.scale) : 1;
  const transform = Number(raw && raw.transform) || 0;
  const enabled = raw ? (raw.enabled !== undefined ? raw.enabled === true : raw.disabled !== true) : false;
  const rect = width > 0 && height > 0
    ? logicalRect({ name: name, x: raw.x, y: raw.y, width: width, height: height, scale: scale, transform: transform })
    : { name: name, x: Number(raw && raw.x) || 0, y: Number(raw && raw.y) || 0, w: 0, h: 0 };
  /** @type {string[]} */
  const modes = [];
  if (raw && raw.availableModes && typeof raw.availableModes.length === "number") {
    for (let i = 0; i < raw.availableModes.length; i++) modes.push(String(raw.availableModes[i]));
  }
  const scales = width > 0 && height > 0 ? availableScales(SCALE_PRESETS, width, height) : [];
  const scaleChips = width > 0 && height > 0 ? scaleChipOptions(SCALE_PRESETS, scale, width, height) : [];
  const scaleCheck = width > 0 && height > 0
    ? validateCustomScale(scale, width, height, transform)
    : { valid: true, cleanSuggestion: "" };
  const resolutions = width > 0 && height > 0 ? resolutionOptions(modes, width, height) : [];
  const refreshes = width > 0 && height > 0 ? refreshOptions(modes, width, height) : [];
  const mirrorRaw = raw && raw.mirrorOf ? String(raw.mirrorOf) : "none";
  const mirrorOf = mirrorRaw === "none" ? "" : mirrorRaw;
  const hw = raw && raw.hardwareDetails ? raw.hardwareDetails : null;
  const brightnessNum = raw && typeof raw.brightness === "number" && Number.isFinite(raw.brightness)
    ? Math.max(0, Math.min(100, Math.round(raw.brightness)))
    : -1;

  return {
    name: name,
    title: displayTitle(raw, builtInLabel),
    make: String((raw && raw.make) || ""),
    model: String((raw && raw.model) || ""),
    description: String((raw && raw.description) || ""),
    builtIn: isInternalConnector(name),
    enabled: enabled,
    focused: !!(raw && raw.focused),
    width: width,
    height: height,
    logicalWidth: rect.w,
    logicalHeight: rect.h,
    physicalWidth: Number(raw && raw.physicalWidth) || 0,
    physicalHeight: Number(raw && raw.physicalHeight) || 0,
    refreshRate: Number(raw && raw.refreshRate) || 0,
    scale: scale,
    effectiveScale: normalizeScale(scale),
    scaleValid: !enabled || width <= 0 || height <= 0 ? true : scaleCheck.valid,
    scaleSuggestion: scaleCheck.cleanSuggestion || "",
    x: rect.x,
    y: rect.y,
    transform: transform,
    rotation: rotationDegrees(transform),
    flipped: isFlippedTransform(transform),
    mirrorOf: mirrorOf,
    mirroredBy: (mirroredByMap && mirroredByMap[name]) ? mirroredByMap[name].slice() : [],
    brightness: brightnessNum,
    vrr: !!(raw && raw.vrr),
    vrrCapable: !!(raw && (raw.vrrCapable === true || (hw && hw.vrrCapable === true))),
    hdr: !!(raw && (raw.hdr === true || (hw && hw.hdr === true))),
    colorManagement: String((raw && (raw.colorManagement || raw.colorManagementPreset)) || ""),
    currentMode: width > 0 && height > 0 ? width + "x" + height : "",
    availableModes: modes,
    scales: scales,
    scaleChips: scaleChips,
    scaleIndex: matchingScaleIndex(scales, scale, width, height),
    resolutions: resolutions,
    refreshes: refreshes,
    specs: displaySpecs(raw)
  };
}

/**
 * Builds a complete, normalized display snapshot for the Displays view.
 * @param {readonly any[] | null | undefined} rawDisplays
 * @param {string} [builtInLabel]
 * @returns {DisplaySnapshot}
 */
export function buildSnapshot(rawDisplays, builtInLabel) {
  const source = rawDisplays && typeof rawDisplays.length === "number" ? rawDisplays : [];
  /** @type {Record<string, string[]>} */
  const mirroredBy = {};
  let mirrored = false;
  let internalEnabled = false;
  let hasExternal = false;

  for (let i = 0; i < source.length; i++) {
    const d = source[i];
    if (!d || !d.name) continue;
    const enabled = d.enabled !== undefined ? d.enabled === true : d.disabled !== true;
    const isInt = isInternalConnector(d.name);
    if (enabled && isInt) internalEnabled = true;
    if (!isInt) hasExternal = true;
    const target = d.mirrorOf ? String(d.mirrorOf) : "none";
    if (enabled && target && target !== "none") {
      mirrored = true;
      if (!mirroredBy[target]) mirroredBy[target] = [];
      /** @type {string[]} */ (mirroredBy[target]).push(String(d.name));
    }
  }

  /** @type {DisplayEntry[]} */
  const enabledDisplays = [];
  /** @type {DisplayEntry[]} */
  const disabledDisplays = [];
  /** @type {LogicalRect[]} */
  const layoutRects = [];

  for (let i = 0; i < source.length; i++) {
    const raw = source[i];
    if (!raw || !raw.name) continue;
    const entry = normalizeDisplay(raw, mirroredBy, builtInLabel);
    if (entry.enabled) {
      enabledDisplays.push(entry);
      if (entry.width > 0 && entry.height > 0 && entry.mirrorOf === "") {
        layoutRects.push(logicalRect(raw));
      }
    } else {
      disabledDisplays.push(entry);
    }
  }

  const displays = enabledDisplays.concat(disabledDisplays);
  return {
    displays: displays,
    enabledDisplays: enabledDisplays,
    disabledDisplays: disabledDisplays,
    layoutRects: layoutRects,
    mirroredBy: mirroredBy,
    mirrored: mirrored,
    mirrorAvailable: internalEnabled && hasExternal,
    bounds: layoutBounds(layoutRects)
  };
}

/**
 * Resolves which display should be selected in the view.
 * @param {readonly DisplayEntry[] | null | undefined} displays
 * @param {string} requestedName
 * @param {string} [focusedName]
 * @returns {string}
 */
export function resolveSelectedName(displays, requestedName, focusedName) {
  if (!displays || displays.length === 0) return "";
  if (requestedName) {
    for (let i = 0; i < displays.length; i++) {
      const d = displays[i];
      if (d && d.name === requestedName) return d.name;
    }
  }
  if (focusedName) {
    for (let i = 0; i < displays.length; i++) {
      const d = displays[i];
      if (d && d.name === focusedName && d.enabled) return d.name;
    }
  }
  for (let i = 0; i < displays.length; i++) {
    const d = displays[i];
    if (d && d.focused && d.enabled) return d.name;
  }
  for (let i = 0; i < displays.length; i++) {
    const d = displays[i];
    if (d && d.enabled) return d.name;
  }
  const first = displays[0];
  return first ? first.name : "";
}

/**
 * Maps logical monitor rects into proportional pixel rectangles inside a
 * bounded spatial canvas, centered with headroom for mirrored stack cards.
 * @param {readonly DisplayEntry[] | null | undefined} enabledDisplays
 * @param {number} canvasWidth
 * @param {number} canvasHeight
 * @param {number} [padding]
 * @param {number} [stackStep]
 * @returns {CanvasGeometry}
 */
export function computeCanvasGeometry(enabledDisplays, canvasWidth, canvasHeight, padding, stackStep) {
  const pad = Math.max(0, Number(padding) || 0);
  const step = Math.max(0, Number(stackStep) || 0);
  const availW = Math.max(1, Number(canvasWidth) - 2 * pad);
  const availH = Math.max(1, Number(canvasHeight) - 2 * pad);

  /** @type {DisplayEntry[]} */
  const primary = [];
  /** @type {LogicalRect[]} */
  const logical = [];
  let maxStackDepth = 0;

  if (enabledDisplays) {
    for (let i = 0; i < enabledDisplays.length; i++) {
      const d = enabledDisplays[i];
      if (!d || !d.enabled || d.logicalWidth <= 0 || d.logicalHeight <= 0 || d.mirrorOf !== "") continue;
      primary.push(d);
      logical.push({ name: d.name, x: d.x, y: d.y, w: d.logicalWidth, h: d.logicalHeight });
      if (d.mirroredBy.length > maxStackDepth) maxStackDepth = d.mirroredBy.length;
    }
  }

  const bounds = layoutBounds(logical);
  if (primary.length === 0 || bounds.w <= 0 || bounds.h <= 0) {
    return {
      rects: [],
      bounds: bounds,
      ratio: 0,
      stackDepth: 0,
      contentWidth: 0,
      contentHeight: 0
    };
  }

  const stackReserve = maxStackDepth * step;
  const usableW = Math.max(1, availW - stackReserve);
  const usableH = Math.max(1, availH - stackReserve);
  const ratio = Math.min(usableW / bounds.w, usableH / bounds.h);
  const contentWidth = bounds.w * ratio + stackReserve;
  const contentHeight = bounds.h * ratio + stackReserve;
  const offsetX = pad + (availW - contentWidth) / 2;
  const offsetY = pad + (availH - contentHeight) / 2 + stackReserve;

  const gapInset = primary.length > 1 ? 2 : 0;
  /** @type {CanvasRect[]} */
  const rects = primary.map(function (d) {
    const rawW = d.logicalWidth * ratio - gapInset;
    const rawH = d.logicalHeight * ratio - gapInset;
    return {
      name: d.name,
      title: d.title,
      builtIn: d.builtIn,
      focused: d.focused,
      logicalX: d.x,
      logicalY: d.y,
      logicalW: d.logicalWidth,
      logicalH: d.logicalHeight,
      x: Math.round(offsetX + (d.x - bounds.x) * ratio),
      y: Math.round(offsetY + (d.y - bounds.y) * ratio),
      width: Math.max(24, Math.round(rawW)),
      height: Math.max(18, Math.round(rawH)),
      mirroredBy: d.mirroredBy.slice(),
      scaleLabel: d.effectiveScale ? d.effectiveScale + "×" : "",
      modeLabel: d.width > 0 && d.height > 0 ? d.width + "×" + d.height : ""
    };
  });

  return {
    rects: rects,
    bounds: bounds,
    ratio: ratio,
    stackDepth: maxStackDepth,
    contentWidth: Math.round(contentWidth),
    contentHeight: Math.round(contentHeight)
  };
}

// ------------------------------------------------------------ draft helpers

/**
 * Shallow-clones raw displays for in-memory draft editing without mutating live state.
 * @param {readonly any[] | null | undefined} rawDisplays
 * @returns {any[]}
 */
export function cloneRawDisplays(rawDisplays) {
  if (!rawDisplays || typeof rawDisplays.length !== "number") return [];
  /** @type {any[]} */
  const out = [];
  for (let i = 0; i < rawDisplays.length; i++) {
    const d = rawDisplays[i];
    if (!d) continue;
    /** @type {Record<string, any>} */
    const copy = {};
    const keys = Object.keys(d);
    for (let k = 0; k < keys.length; k++) {
      const key = keys[k];
      if (key !== undefined) copy[key] = d[key];
    }
    if (d.availableModes && typeof d.availableModes.length === "number") {
      /** @type {string[]} */
      const modes = [];
      for (let m = 0; m < d.availableModes.length; m++) modes.push(String(d.availableModes[m]));
      copy.availableModes = modes;
    }
    out.push(copy);
  }
  return out;
}

/**
 * Shifts neighbors away/closer when a display's logical footprint changes so
 * multi-monitor draft layouts stay contiguous and non-overlapping.
 * @param {any[]} draftDisplays
 * @param {string} name
 * @param {LogicalRect} oldRect
 * @param {LogicalRect} newRect
 * @returns {any[]}
 */
function reflowAfterResize(draftDisplays, name, oldRect, newRect) {
  const dx = newRect.w - oldRect.w;
  const dy = newRect.h - oldRect.h;
  if (dx === 0 && dy === 0) return draftDisplays;
  return draftDisplays.map(function (d) {
    if (!d || d.name === name || d.enabled === false || (d.mirrorOf && d.mirrorOf !== "none")) return d;
    let nx = Number(d.x) || 0;
    let ny = Number(d.y) || 0;
    if (nx >= oldRect.x + oldRect.w) nx += dx;
    if (ny >= oldRect.y + oldRect.h) ny += dy;
    return Object.assign({}, d, { x: nx, y: ny });
  });
}

/**
 * Applies a draft edit to a display's scale, resolution, refresh rate, or rotation.
 * Never silently rounds scale; revalidates scale compatibility via `buildSnapshot`.
 * @param {readonly any[]} rawDisplays
 * @param {string} name
 * @param {{ scale?: number, resolution?: string, refreshRate?: number, rotation?: number }} patch
 * @returns {any[]}
 */
export function updateDraftDisplay(rawDisplays, name, patch) {
  const list = cloneRawDisplays(rawDisplays);
  /** @type {LogicalRect | null} */
  let oldRect = null;
  /** @type {LogicalRect | null} */
  let newRect = null;

  for (let i = 0; i < list.length; i++) {
    const d = list[i];
    if (!d || d.name !== name) continue;
    oldRect = logicalRect(d);

    if (patch.resolution) {
      const m = /^(\d+)x(\d+)$/.exec(String(patch.resolution));
      if (m) {
        const nw = Number(m[1]);
        const nh = Number(m[2]);
        d.width = nw;
        d.height = nh;
        d.refreshRate = bestRefreshForMode(d.availableModes, nw, nh, Number(d.refreshRate) || 60);
      }
    }
    if (patch.refreshRate !== undefined && Number.isFinite(Number(patch.refreshRate)) && Number(patch.refreshRate) > 0) {
      d.refreshRate = Number(patch.refreshRate);
    }
    if (patch.scale !== undefined && Number.isFinite(Number(patch.scale)) && Number(patch.scale) > 0) {
      d.scale = Number(patch.scale);
    }
    if (patch.rotation !== undefined && Number.isFinite(Number(patch.rotation))) {
      const deg = ((Math.round(Number(patch.rotation) / 90) % 4) + 4) % 4;
      d.transform = deg;
    }

    newRect = logicalRect(d);
    break;
  }

  if (oldRect && newRect) {
    return reflowAfterResize(list, name, oldRect, newRect);
  }
  return list;
}

/**
 * Applies updated logical positions from `dropDisplay` or `placeDisplay` onto draft displays.
 * @param {readonly any[]} rawDisplays
 * @param {readonly LogicalRect[] | null} newRects
 * @returns {any[]}
 */
export function applyDraftRects(rawDisplays, newRects) {
  if (!newRects || newRects.length === 0) return cloneRawDisplays(rawDisplays);
  const list = cloneRawDisplays(rawDisplays);
  for (let i = 0; i < list.length; i++) {
    const d = list[i];
    if (!d) continue;
    for (let j = 0; j < newRects.length; j++) {
      const r = newRects[j];
      if (r && r.name === d.name) {
        d.x = r.x;
        d.y = r.y;
        break;
      }
    }
  }
  return list;
}

/**
 * Normalizes Hyprland's `mirrorOf` field consistently: "none", "", null, or
 * undefined all normalize to "".
 * @param {unknown} value
 * @returns {string}
 */
export function normalizeMirrorOf(value) {
  const s = String(value === undefined || value === null ? "" : value).trim();
  return s === "" || s === "none" ? "" : s;
}

/**
 * Whether a mode (width x height @ refreshRate) is advertised in `availableModes`.
 * Returns true when `availableModes` is empty only if width/height/rate are
 * already the display's current live mode (never synthesizes an unsupported mode).
 * @param {readonly string[] | null | undefined} availableModes
 * @param {number} width
 * @param {number} height
 * @param {number} refreshRate
 * @returns {boolean}
 */
export function isAdvertisedMode(availableModes, width, height, refreshRate) {
  if (!(width > 0 && height > 0)) return false;
  if (!availableModes || availableModes.length === 0) return false;
  const prefix = width + "x" + height + "@";
  for (let i = 0; i < availableModes.length; i++) {
    const mode = String(availableModes[i]);
    if (mode.indexOf(prefix) !== 0) continue;
    const rate = parseFloat(mode.slice(prefix.length));
    if (Number.isFinite(rate) && (!(refreshRate > 0) || Math.abs(rate - refreshRate) < 0.75)) {
      return true;
    }
  }
  return false;
}

/**
 * Whether changing the internal laptop display's scale while docked (at least
 * one external display is active) would conflict with Omarchy's native 2-second
 * `omarchy-hyprland-monitor-watch` / `omarchy-hyprland-monitor-clamshell`
 * `sync_internal_scale` reconciliation loop.
 * @param {DisplaySnapshot | null | undefined} appliedSnapshot
 * @param {DisplaySnapshot | null | undefined} draftSnapshot
 * @returns {boolean}
 */
export function hasDockedInternalScaleConflict(appliedSnapshot, draftSnapshot) {
  if (!appliedSnapshot || !draftSnapshot) return false;
  let hasExternalActive = false;
  for (let i = 0; i < appliedSnapshot.enabledDisplays.length; i++) {
    const d = appliedSnapshot.enabledDisplays[i];
    if (d && !d.builtIn) {
      hasExternalActive = true;
      break;
    }
  }
  if (!hasExternalActive) return false;

  for (let i = 0; i < draftSnapshot.enabledDisplays.length; i++) {
    const d = draftSnapshot.enabledDisplays[i];
    if (!d || !d.builtIn) continue;
    for (let j = 0; j < appliedSnapshot.enabledDisplays.length; j++) {
      const a = appliedSnapshot.enabledDisplays[j];
      if (a && a.name === d.name && Math.abs(a.scale - d.scale) > 0.001) {
        return true;
      }
    }
  }
  return false;
}

/**
 * Returns the active multi-display mode: "mirror" | "single" | "extend".
 * @param {DisplaySnapshot | null | undefined} snap
 * @returns {string}
 */
export function displayModeOf(snap) {
  if (!snap) return "extend";
  if (snap.mirrored) return "mirror";
  if (snap.displays.length > 1 && snap.enabledDisplays.length === 1) return "single";
  return "extend";
}

/**
 * Whether any active non-mirrored display in `draft` differs from `applied`
 * (mode, refresh rate, scale, transform, or position).
 * @param {readonly DisplayEntry[] | null | undefined} appliedDisplays
 * @param {readonly DisplayEntry[] | null | undefined} draftDisplays
 * @returns {boolean}
 */
export function draftHasChanges(appliedDisplays, draftDisplays) {
  if (!appliedDisplays || !draftDisplays) return false;
  for (let i = 0; i < draftDisplays.length; i++) {
    const d = draftDisplays[i];
    if (!d || !d.enabled) continue;
    /** @type {DisplayEntry | null} */
    let a = null;
    for (let j = 0; j < appliedDisplays.length; j++) {
      const cand = appliedDisplays[j];
      if (cand && cand.name === d.name) {
        a = cand;
        break;
      }
    }
    if (!a) return true;
    if (a.width !== d.width || a.height !== d.height) return true;
    if (Math.abs(a.refreshRate - d.refreshRate) > 0.5) return true;
    if (Math.abs(a.scale - d.scale) > 0.001) return true;
    if (a.transform !== d.transform) return true;
    if (normalizeMirrorOf(d.mirrorOf) === "" && (a.x !== d.x || a.y !== d.y)) return true;
  }
  return false;
}

/**
 * Validates a complete draft snapshot before issuing a live transaction.
 * Supported transaction scope (CC7.4): active non-mirrored displays only.
 * Rejects unsafe connectors, unadvertised/modeless modes, incompatible scales,
 * overlapping displays, mirrored topology (delegate to native panel), docked
 * internal scale conflicts (native clamshell sync), or zero usable displays.
 * @param {DisplaySnapshot | null | undefined} draftSnapshot
 * @param {DisplaySnapshot | null | undefined} [appliedSnapshot]
 * @returns {DraftValidation}
 */
export function validateDraft(draftSnapshot, appliedSnapshot) {
  /** @type {string[]} */
  const errors = [];
  if (!draftSnapshot || !draftSnapshot.enabledDisplays || draftSnapshot.enabledDisplays.length === 0) {
    return { ok: false, errors: ["no-enabled-displays"] };
  }
  if (draftSnapshot.mirrored) {
    errors.push("mirrored-native-handover");
  }

  /** @type {LogicalRect[]} */
  const nonMirrored = [];
  for (let i = 0; i < draftSnapshot.enabledDisplays.length; i++) {
    const d = draftSnapshot.enabledDisplays[i];
    if (!d) continue;
    if (!isSafeConnectorName(d.name)) {
      errors.push("unsafe-connector:" + d.name);
      continue;
    }
    if (normalizeMirrorOf(d.mirrorOf) !== "") continue;
    if (!(d.width > 0 && d.height > 0)) {
      errors.push("invalid-mode:" + d.name);
      continue;
    }
    if (d.availableModes.length > 0 && !isAdvertisedMode(d.availableModes, d.width, d.height, d.refreshRate)) {
      errors.push("unadvertised-mode:" + d.name);
    }
    const sc = validateCustomScale(d.scale, d.width, d.height, d.transform);
    if (!sc.valid) {
      errors.push("invalid-scale:" + d.name);
    }
    nonMirrored.push({ name: d.name, x: d.x, y: d.y, w: d.logicalWidth, h: d.logicalHeight });
  }

  if (nonMirrored.length === 0) {
    errors.push("no-primary-display");
  }

  for (let i = 0; i < nonMirrored.length; i++) {
    for (let j = i + 1; j < nonMirrored.length; j++) {
      const a = nonMirrored[i];
      const b = nonMirrored[j];
      if (a && b && overlaps(a, b)) {
        errors.push("overlap:" + a.name + ":" + b.name);
      }
    }
  }

  if (appliedSnapshot && hasDockedInternalScaleConflict(appliedSnapshot, draftSnapshot)) {
    errors.push("docked-internal-scale-conflict");
  }

  return { ok: errors.length === 0, errors: errors };
}

/**
 * Builds the validated JSON transaction payload for `plugin/scripts/display-tx.sh`.
 * Strictly scoped to active non-mirrored displays (Mirror/Single/docked-internal-scale
 * delegate to Omarchy's native monitor panel).
 * @param {string} txId
 * @param {DisplaySnapshot} appliedSnapshot
 * @param {DisplaySnapshot} draftSnapshot
 * @param {number} [timeoutSeconds]
 * @returns {TransactionPayload | null}
 */
export function buildTransactionPayload(txId, appliedSnapshot, draftSnapshot, timeoutSeconds) {
  const check = validateDraft(draftSnapshot, appliedSnapshot);
  if (!check.ok || !txId) return null;

  const timeout = Math.max(5, Math.min(60, Math.round(Number(timeoutSeconds) || 15)));
  /** @type {TransactionTarget[]} */
  const targets = [];

  for (let i = 0; i < draftSnapshot.enabledDisplays.length; i++) {
    const d = draftSnapshot.enabledDisplays[i];
    if (!d || normalizeMirrorOf(d.mirrorOf) !== "") continue;
    /** @type {DisplayEntry | null} */
    let a = null;
    for (let j = 0; j < appliedSnapshot.enabledDisplays.length; j++) {
      const cand = appliedSnapshot.enabledDisplays[j];
      if (cand && cand.name === d.name) {
        a = cand;
        break;
      }
    }
    const changed =
      !a ||
      a.width !== d.width ||
      a.height !== d.height ||
      Math.abs(a.refreshRate - d.refreshRate) > 0.5 ||
      Math.abs(a.scale - d.scale) > 0.001 ||
      a.transform !== d.transform ||
      a.x !== d.x ||
      a.y !== d.y;
    const rate = Number(d.refreshRate) > 0 ? Number(d.refreshRate.toFixed(2)) : 60;
    targets.push({
      name: d.name,
      mode: d.width + "x" + d.height + "@" + rate,
      position: d.x + "x" + d.y,
      scale: normalizeScale(d.scale) || "1",
      transform: d.transform,
      changed: changed,
      width: d.width,
      height: d.height,
      refreshRate: rate,
      x: d.x,
      y: d.y
    });
  }

  if (targets.length === 0) return null;
  return {
    txId: txId,
    timeoutSeconds: timeout,
    targets: targets
  };
}
