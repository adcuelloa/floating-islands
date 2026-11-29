// Pure geometry for the Floating Islands bar. Everything here is in logical
// pixels (what Quickshell reports as screen.width), so a 1920 px panel at 1.25
// scale is 1536 wide. Native ECMAScript module executed directly by Qt/QML and
// Node.js with no build step.

/** @typedef {"full" | "compact" | "minimal"} Tier */
/** @typedef {"compact" | "comfortable"} Density */
/** @typedef {"top" | "bottom"} Edge */

/**
 * @typedef {{
 *   readonly full: number,
 *   readonly compact: number,
 *   readonly minimal: number
 * }} TitleMaxByTier
 */

/**
 * @typedef {{
 *   readonly scale: number,
 *   readonly density: Density,
 *   readonly islandHeight: number,
 *   readonly edgeGap: number,
 *   readonly sideMargin: number,
 *   readonly groupGap: number,
 *   readonly centerClearance: number,
 *   readonly islandRadius: number,
 *   readonly islandPaddingX: number,
 *   readonly itemGap: number,
 *   readonly buttonInset: number,
 *   readonly buttonMinWidth: number,
 *   readonly statusSlot: number,
 *   readonly workspaceSlot: number,
 *   readonly buttonPaddingX: number,
 *   readonly buttonRadius: number,
 *   readonly contentGap: number,
 *   readonly dividerHeight: number,
 *   readonly dividerMargin: number,
 *   readonly hitSide: number,
 *   readonly hitInner: number,
 *   readonly titleMin: number,
 *   readonly titleMax: TitleMaxByTier,
 *   readonly panelGap: number,
 *   readonly panelMargin: number,
 *   readonly hysteresis: number
 * }} Metrics
 */

/**
 * @typedef {{
 *   readonly center: number,
 *   readonly leftFixed: number,
 *   readonly titleMin?: number,
 *   readonly rightFixed: number
 * }} TierDemand
 */

/** @typedef {Partial<Record<Tier, TierDemand | null | undefined>>} TierDemands */

/**
 * @typedef {{
 *   readonly center: number,
 *   readonly leftFixed: number
 * }} TitleDemand
 */

/**
 * @typedef {{
 *   readonly fits: boolean,
 *   readonly budget: number,
 *   readonly slack: number
 * }} FitResult
 */

/**
 * @typedef {{
 *   readonly x: number,
 *   readonly y: number,
 *   readonly width: number,
 *   readonly height: number
 * }} Rect
 */

/**
 * @typedef {{
 *   readonly top: number,
 *   readonly bottom: number
 * }} ButtonReach
 */

/** @type {readonly Tier[]} */
export const TIERS = ["full", "compact", "minimal"];

// Design values from the approved V2 prototype, at a 12 px Omarchy base font.
export const DESIGN = {
  islandHeight: { compact: 40, comfortable: 46 },
  edgeGap: 10,          // screen edge to island
  sideMargin: 12,       // screen side to the outer groups
  groupGap: 8,          // between islands of one group
  centerClearance: 16,  // minimum gap between the clock and a side group
  islandRadius: 12,
  islandPaddingX: 4,
  itemGap: 2,
  buttonInset: 4,       // island edge to button edge
  buttonMinWidth: 40,
  statusSlot: 30,       // a hosted status widget's minimum slot (hover and press fill)
  workspaceSlot: 28,    // a workspace's pointer slot: the 24 px pill plus 2 px a side
  buttonPaddingX: 10,
  buttonRadius: 8,
  contentGap: 8,        // between a button's icon and label
  dividerHeight: 18,
  dividerMargin: 4,
  hitSide: 3,           // a button's pointer target reaches this far sideways
  hitInner: 5,          // and this far past the island's inner edge
  titleMin: 120,
  titleMax: { full: 480, compact: 240, minimal: 0 },
  panelGap: 8,
  panelMargin: 12,
  hysteresis: 24
};

/**
 * @param {number} value
 * @param {number} scale
 * @returns {number}
 */
function scaled(value, scale) {
  return Math.max(1, Math.round(value * scale));
}

/**
 * Every length the bar draws with, for a spacing scale (Style.spacing.scale,
 * which follows the Omarchy font size) and a density.
 *
 * @param {number} scale
 * @param {string} [density]
 * @returns {Metrics}
 */
export function metrics(scale, density) {
  const s = Number(scale) > 0 ? Number(scale) : 1;
  /** @type {Density} */
  const resolvedDensity = density === "comfortable" ? "comfortable" : "compact";
  const height = DESIGN.islandHeight[resolvedDensity];
  return {
    scale: s,
    density: resolvedDensity,
    islandHeight: scaled(height, s),
    edgeGap: scaled(DESIGN.edgeGap, s),
    sideMargin: scaled(DESIGN.sideMargin, s),
    groupGap: scaled(DESIGN.groupGap, s),
    centerClearance: scaled(DESIGN.centerClearance, s),
    islandRadius: scaled(DESIGN.islandRadius, s),
    islandPaddingX: scaled(DESIGN.islandPaddingX, s),
    itemGap: scaled(DESIGN.itemGap, s),
    buttonInset: scaled(DESIGN.buttonInset, s),
    buttonMinWidth: scaled(DESIGN.buttonMinWidth, s),
    statusSlot: scaled(DESIGN.statusSlot, s),
    workspaceSlot: scaled(DESIGN.workspaceSlot, s),
    buttonPaddingX: scaled(DESIGN.buttonPaddingX, s),
    buttonRadius: scaled(DESIGN.buttonRadius, s),
    contentGap: scaled(DESIGN.contentGap, s),
    dividerHeight: scaled(DESIGN.dividerHeight, s),
    dividerMargin: scaled(DESIGN.dividerMargin, s),
    hitSide: scaled(DESIGN.hitSide, s),
    hitInner: scaled(DESIGN.hitInner, s),
    titleMin: scaled(DESIGN.titleMin, s),
    titleMax: {
      full: scaled(DESIGN.titleMax.full, s),
      compact: scaled(DESIGN.titleMax.compact, s),
      minimal: 0
    },
    panelGap: scaled(DESIGN.panelGap, s),
    panelMargin: scaled(DESIGN.panelMargin, s),
    hysteresis: scaled(DESIGN.hysteresis, s)
  };
}

/**
 * Only horizontal edges are supported; a vertical position set for the stock
 * bar falls back to the top.
 *
 * @param {string | null | undefined} position
 * @returns {Edge}
 */
export function normalizeEdge(position) {
  return position === "bottom" ? "bottom" : "top";
}

/**
 * The space windows keep clear of: the gap plus the islands. Hyprland adds
 * its own gaps_out beyond this.
 *
 * @param {Metrics} m
 * @returns {number}
 */
export function exclusiveZone(m) {
  return m.edgeGap + m.islandHeight;
}

/**
 * Where the islands' outer edge sits inside a surface that spans the screen.
 * The bar size reported to Omarchy (barSizeFor, screenBarSizes). Its panels
 * and toasts place themselves at that size plus Style.gapsOut, half of
 * Hyprland's gaps_out, which Super+Shift+Backspace turns to 0. Reporting the
 * island edge plus the difference keeps every panel panelGap from the islands.
 *
 * @param {Metrics} m
 * @param {number} platformGap
 * @returns {number}
 */
export function panelBarSize(m, platformGap) {
  const gap = isFinite(platformGap) && platformGap > 0 ? platformGap : 0;
  return Math.max(0, exclusiveZone(m) + m.panelGap - gap);
}

/**
 * @param {Edge} edge
 * @param {number} surfaceHeight
 * @param {Metrics} m
 * @returns {number}
 */
export function islandY(edge, surfaceHeight, m) {
  return edge === "bottom" ? surfaceHeight - m.edgeGap - m.islandHeight : m.edgeGap;
}

/**
 * Room on each side of the centred clock.
 *
 * @param {number} screenWidth
 * @param {number} centerWidth
 * @param {Metrics} m
 * @returns {number}
 */
export function sideBudget(screenWidth, centerWidth, m) {
  return screenWidth / 2 - centerWidth / 2 - m.centerClearance - m.sideMargin;
}

/**
 * Maximum width the centred clock may occupy without overlapping either fixed
 * side group (respecting sideMargin and centerClearance). Returns 0 when the
 * fixed side groups alone already leave no room for a centred slot.
 *
 * @param {number} screenWidth
 * @param {number} leftFixed
 * @param {number} rightFixed
 * @param {Metrics} m
 * @returns {number}
 */
export function maxCenterWidth(screenWidth, leftFixed, rightFixed, m) {
  if (!isFinite(screenWidth) || screenWidth <= 0) return 0;
  const left = isFinite(leftFixed) && leftFixed > 0 ? leftFixed : 0;
  const right = isFinite(rightFixed) && rightFixed > 0 ? rightFixed : 0;
  const widestSide = Math.max(left, right);
  const available = Math.floor(screenWidth - 2 * (m.sideMargin + widestSide + m.centerClearance));
  return Math.max(0, available);
}

/**
 * @param {number} screenWidth
 * @param {TierDemand} demand
 * @param {Metrics} m
 * @returns {FitResult}
 */
export function fit(screenWidth, demand, m) {
  const budget = sideBudget(screenWidth, demand.center, m);
  const leftNeed = demand.leftFixed + (demand.titleMin || 0);
  const slack = Math.min(budget - leftNeed, budget - demand.rightFixed);
  return { fits: slack >= 0, budget: budget, slack: slack };
}

/**
 * Effective upward-recovery hysteresis for a tier: normally `hysteresis`,
 * capped at `observedSlack` when the bar was already stably in that tier with
 * positive slack below `hysteresis`, so returning to that steady state recovers
 * instead of deadlocking.
 *
 * @param {number} hysteresis
 * @param {number | null | undefined} observedSlack
 * @returns {number}
 */
export function recoveryHysteresis(hysteresis, observedSlack) {
  if (typeof observedSlack === "number" && isFinite(observedSlack) && observedSlack >= 0) {
    return Math.min(hysteresis, observedSlack);
  }
  return hysteresis;
}

/**
 * The richest tier whose fixed islands fit beside the clock. Growing back to
 * a richer tier needs `hysteresis` px of slack (capped at any previously
 * observed steady-state slack for that tier), so a width that hovers at a
 * boundary (a tray icon appearing) does not flip the layout back and forth
 * while returning to a prior collapsed state still recovers cleanly.
 *
 * @param {number} screenWidth
 * @param {TierDemands | null | undefined} demands
 * @param {Metrics} m
 * @param {Tier | null | undefined} [previous]
 * @param {Partial<Record<Tier, number>> | null | undefined} [observedSlack]
 * @returns {Tier}
 */
export function chooseTier(screenWidth, demands, m, previous, observedSlack) {
  const previousIndex = previous ? TIERS.indexOf(previous) : -1;
  for (let i = 0; i < TIERS.length; i++) {
    const tier = TIERS[i];
    if (!tier) continue;
    const demand = demands ? demands[tier] : null;
    if (!demand) continue;
    const result = fit(screenWidth, demand, m);
    if (!result.fits) continue;
    const threshold = recoveryHysteresis(m.hysteresis, observedSlack ? observedSlack[tier] : undefined);
    if (previousIndex > i && result.slack < threshold) continue;
    return tier;
  }
  return "minimal";
}

/**
 * The window title is the only island that gives way: it takes what is left
 * of its side, up to the tier's cap.
 *
 * @param {Tier} tier
 * @param {number} screenWidth
 * @param {TitleDemand | null | undefined} demand
 * @param {Metrics} m
 * @returns {number}
 */
export function titleWidth(tier, screenWidth, demand, m) {
  if (tier === "minimal" || !demand) return 0;
  const budget = sideBudget(screenWidth, demand.center, m);
  const cap = m.titleMax[tier] || 0;
  return Math.max(0, Math.floor(Math.min(cap, budget - demand.leftFixed)));
}

/**
 * @typedef {{
 *   readonly visible: boolean,
 *   readonly placement: "centered" | "shifted" | "hidden",
 *   readonly center: number,
 *   readonly left: number,
 *   readonly right: number,
 *   readonly maxWidth: number,
 *   readonly spacing: number
 * }} ClockPlacement
 */

/**
 * Where the clock goes between the islands that never give way: the
 * launcher's end (`leftEnd`) and the hosted island's start (`rightStart`),
 * in surface coordinates. The clock keeps `reserve` (its widest form in the
 * tier, so hovering never moves it) centred on the output while that leaves
 * centerClearance to both neighbours; otherwise the whole box shifts into the
 * room there is, with groupGap at the tighter side; when even `minimum` (the
 * time alone) does not fit between groupGaps the clock is hidden, never drawn
 * over a neighbour. `left`/`right` bound the reserved box, `maxWidth` is the
 * widest the clock may draw centred at `center`, and `spacing` is the gap the
 * flexible islands keep from the box.
 *
 * @param {number} screenWidth
 * @param {number} leftEnd
 * @param {number} rightStart
 * @param {number} reserve
 * @param {number} minimum
 * @param {Metrics} m
 * @returns {ClockPlacement}
 */
export function placeClock(screenWidth, leftEnd, rightStart, reserve, minimum, m) {
  const want = Math.max(0, isFinite(reserve) ? reserve : 0);
  const least = Math.max(0, isFinite(minimum) ? Math.min(minimum, want || minimum) : 0);
  const middle = screenWidth / 2;
  const room = rightStart - leftEnd;
  if (!(screenWidth > 0) || room - 2 * m.groupGap < least || room - 2 * m.groupGap <= 0) {
    return { visible: false, placement: "hidden", center: middle, left: middle, right: middle, maxWidth: 0, spacing: m.groupGap };
  }
  // The gap to each neighbour narrows smoothly from centerClearance to
  // groupGap as the room runs out, so the clock never jumps.
  const spacing = Math.max(m.groupGap, Math.min(m.centerClearance, (room - want) / 2));
  const lo = leftEnd + spacing;
  const hi = rightStart - spacing;
  const box = Math.min(want, hi - lo);
  const center = Math.min(Math.max(middle, lo + box / 2), hi - box / 2);
  const maxWidth = Math.max(0, Math.floor(2 * Math.min(center - lo, hi - center)));
  return {
    visible: true,
    placement: Math.abs(center - middle) < 0.5 ? "centered" : "shifted",
    center: center,
    left: center - box / 2,
    right: center + box / 2,
    maxWidth: maxWidth,
    spacing: spacing
  };
}

/**
 * How many of the redundant status shortcuts (in their hiding order) stay
 * hidden. `deficit` is how much wider the room between the launcher and the
 * hosted island must be for the time-only clock, with the shortcuts hidden so
 * far; `restoreWidth` is what showing the last hidden one again would add.
 * One step at a time: hide the next while there is a deficit, show the last
 * hidden one again once it fits with `hysteresis` to spare, so a width near
 * the limit does not flip it back and forth.
 *
 * @param {number} level
 * @param {number} count
 * @param {number} deficit
 * @param {number} restoreWidth
 * @param {number} hysteresis
 * @returns {number}
 */
export function shortcutLevel(level, count, deficit, restoreWidth, hysteresis) {
  const current = Math.max(0, Math.min(Math.floor(level) || 0, count));
  if (deficit > 0 && current < count) return current + 1;
  if (current > 0 && -deficit >= Math.max(0, restoreWidth) + hysteresis) return current - 1;
  return current;
}

/**
 * An optional hosted widget that may give way when the hosted island does not
 * fit beside the workspaces: its module id, the width its presentation adds,
 * whether the Control Center still reaches it (its panel under All panels)
 * and its position in the configured order.
 *
 * @typedef {{ id: string, width: number, route: boolean, index: number }} OmissionCandidate
 */

/**
 * The order in which optional hosted widgets give way: a widget the Control
 * Center still reaches before one it does not, then the widest first (it is
 * what does not fit), then the later one in the configured order.
 *
 * @param {OmissionCandidate[]} candidates
 * @returns {OmissionCandidate[]}
 */
export function omissionOrder(candidates) {
  return candidates.slice().sort(function(a, b) {
    if (a.route !== b.route) return a.route ? -1 : 1;
    if (a.width !== b.width) return b.width - a.width;
    return b.index - a.index;
  });
}

/**
 * Which optional hosted widgets stay omitted, in the order they were omitted.
 * `overflow` is how much wider than its room the hosted island is with
 * `omitted` hidden; `restoreOverflow` the same with the last omitted one shown
 * again. One step at a time: omit the next one (in `order`, drawn, not yet
 * omitted) while the island overflows, show the last omitted one again once
 * it fits with `hysteresis` to spare. Ids no longer among the candidates are
 * dropped first. Omissions stick until their own restore fits, so a change in
 * another widget's width never swaps which one is omitted.
 *
 * @param {string[]} omitted
 * @param {OmissionCandidate[]} order
 * @param {number} overflow
 * @param {number} restoreOverflow
 * @param {number} hysteresis
 * @returns {string[]}
 */
export function omissionStep(omitted, order, overflow, restoreOverflow, hysteresis) {
  const ids = order.map(function(c) { return c.id; });
  const keep = omitted.filter(function(id) { return ids.indexOf(id) !== -1; });
  if (keep.length !== omitted.length) return keep;
  if (overflow > 0) {
    const next = order.find(function(c) { return c.width > 0 && keep.indexOf(c.id) === -1; });
    return next ? keep.concat([next.id]) : keep;
  }
  if (keep.length > 0 && restoreOverflow + hysteresis <= 0) return keep.slice(0, -1);
  return keep;
}

/**
 * Tallest a future panel may grow on this screen.
 *
 * @param {number} screenHeight
 * @param {Metrics} m
 * @returns {number}
 */
export function panelMaxHeight(screenHeight, m) {
  return Math.max(0, screenHeight - exclusiveZone(m) - m.panelGap - m.panelMargin);
}

/**
 * The pointer target of an island: out to the screen edge it hangs from (so a
 * flick to the edge still lands), a few px past its inner side, and a few px
 * sideways. rect is the island in surface coordinates.
 *
 * @param {Rect} rect
 * @param {Edge} edge
 * @param {number} surfaceHeight
 * @param {Metrics} m
 * @returns {Rect}
 */
export function hitRect(rect, edge, surfaceHeight, m) {
  const x = rect.x - m.hitSide;
  const width = rect.width + 2 * m.hitSide;
  if (rect.width <= 0 || rect.height <= 0) return { x: 0, y: 0, width: 0, height: 0 };
  if (edge === "bottom") {
    const top = rect.y - m.hitInner;
    return { x: x, y: top, width: width, height: surfaceHeight - top };
  }
  return { x: x, y: 0, width: width, height: rect.y + rect.height + m.hitInner };
}

/**
 * How far a button's own pointer area reaches past its top and bottom, so its
 * hit area meets the island's hitRect.
 *
 * @param {Edge} edge
 * @param {Metrics} m
 * @returns {ButtonReach}
 */
export function buttonReach(edge, m) {
  const towardEdge = m.buttonInset + m.edgeGap;
  return edge === "bottom"
    ? { top: m.hitInner, bottom: towardEdge }
    : { top: towardEdge, bottom: m.hitInner };
}
