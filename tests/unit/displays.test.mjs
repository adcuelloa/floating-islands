import { describe, it } from "node:test";
import assert from "node:assert/strict";
import * as Displays from "../../plugin/logic/Displays.mjs";

const SINGLE_INTERNAL = [
  {
    name: "eDP-1",
    make: "Chimei Innolux Corporation",
    model: "0x1521",
    enabled: true,
    focused: true,
    width: 1920,
    height: 1080,
    physicalWidth: 340,
    physicalHeight: 190,
    refreshRate: 144.003,
    scale: 1.25,
    x: 0,
    y: 0,
    transform: 0,
    mirrorOf: "none",
    availableModes: ["1920x1080@144.00Hz", "1920x1080@60.00Hz"],
    brightness: 60,
    vrr: false,
    vrrCapable: true,
    hdr: false
  }
];

const DUAL_MIXED = [
  {
    name: "eDP-1",
    make: "Chimei Innolux Corporation",
    model: "0x1521",
    enabled: true,
    focused: false,
    width: 1920,
    height: 1080,
    physicalWidth: 340,
    physicalHeight: 190,
    refreshRate: 144.0,
    scale: 1.25,
    x: 0,
    y: 360,
    transform: 0,
    mirrorOf: "none",
    availableModes: ["1920x1080@144.00Hz", "1920x1080@60.00Hz"],
    brightness: 65
  },
  {
    name: "DP-1",
    make: "Dell Inc.",
    model: "DELL U2723QE",
    enabled: true,
    focused: true,
    width: 3840,
    height: 2160,
    physicalWidth: 600,
    physicalHeight: 340,
    refreshRate: 60.0,
    scale: 1.5,
    x: 1536,
    y: 0,
    transform: 0,
    mirrorOf: "none",
    availableModes: ["3840x2160@60.00Hz", "2560x1440@60.00Hz", "1920x1080@60.00Hz"],
    brightness: 80,
    vrr: true,
    vrrCapable: true,
    hdr: true
  }
];

describe("Displays.mjs pure logic", () => {
  it("parses omarchy-monitor-state 9-line output and handles unavailable input", () => {
    const raw = [
      "60",
      "eDP-1",
      "DP-1",
      "eDP-1",
      "",
      "DP-1",
      "1.5",
      JSON.stringify(DUAL_MIXED),
      "on"
    ].join("\n");

    const parsed = Displays.parseMonitorStateOutput(raw);
    assert.equal(parsed.available, true);
    assert.equal(parsed.brightnessAvailable, true);
    assert.equal(parsed.brightnessPercent, 60);
    assert.equal(parsed.internalMonitor, "eDP-1");
    assert.equal(parsed.externalMonitor, "DP-1");
    assert.equal(parsed.internalEnabled, true);
    assert.equal(parsed.focusedMonitor, "DP-1");
    assert.equal(parsed.monitorScale, "1.5");
    assert.equal(parsed.mirrorManaged, true);
    assert.equal(parsed.displays.length, 2);

    const empty = Displays.parseMonitorStateOutput("");
    assert.equal(empty.available, false);
    assert.equal(empty.displays.length, 0);

    const malformed = Displays.parseMonitorStateOutput("unavailable\n\n\n\n\n\n\nnot-json\n");
    assert.equal(malformed.available, false);
    assert.equal(malformed.brightnessAvailable, false);
  });

  it("extracts monitors from Hyprland.monitors objects including mirrorOf id resolution", () => {
    const extracted = Displays.fromHyprlandMonitors([
      {
        id: 0,
        name: "eDP-1",
        width: 1920,
        height: 1080,
        scale: 1.25,
        x: 0,
        y: 0,
        focused: true,
        lastIpcObject: {
          make: "BOE",
          model: "0x091A",
          refreshRate: 60,
          transform: 0,
          disabled: false,
          mirrorOf: "none",
          availableModes: ["1920x1080@60.00Hz"],
          hardwareDetails: { vrrCapable: true, hdr: false }
        }
      },
      {
        id: 1,
        name: "HDMI-A-1",
        width: 1920,
        height: 1080,
        scale: 1,
        x: 0,
        y: 0,
        focused: false,
        lastIpcObject: {
          make: "LG",
          model: "LG ULTRAGEAR",
          refreshRate: 60,
          transform: 0,
          disabled: false,
          mirrorOf: "0",
          availableModes: ["1920x1080@60.00Hz"]
        }
      }
    ]);

    assert.equal(extracted.length, 2);
    assert.equal(extracted[0].vrrCapable, true);
    assert.equal(extracted[1].mirrorOf, "eDP-1");
  });

  it("computes clean scales, resolutions, refresh options, and titles", () => {
    assert.equal(Displays.cleanScale(1.25, 1920, 1080), "1.25");
    assert.equal(Displays.cleanScale(1.6, 1920, 1080), "1.6");
    const scales = Displays.availableScales(Displays.SCALE_PRESETS, 1920, 1080);
    assert.ok(scales.includes("1.25"));
    assert.equal(Displays.matchingScaleIndex(scales, 1.25, 1920, 1080), scales.indexOf("1.25"));

    const res = Displays.resolutionOptions(
      ["3840x2160@60.00Hz", "2560x1440@60.00Hz", "1920x1080@60.00Hz", "1280x720@60.00Hz"],
      3840,
      2160
    );
    assert.deepEqual(res, ["1920x1080", "2560x1440", "3840x2160"]);
    assert.equal(Displays.resolutionLabel("3840x2160"), "4K");
    assert.equal(Displays.resolutionLabel("2560x1440"), "1440p");

    const hz = Displays.refreshOptions(["1920x1080@144.00Hz", "1920x1080@60.00Hz"], 1920, 1080);
    assert.deepEqual(hz, [
      { label: "60", rate: "60" },
      { label: "144", rate: "144" }
    ]);

    assert.equal(Displays.displayTitle(SINGLE_INTERNAL[0], "Built-in Display"), "Built-in Display");
    assert.equal(Displays.displayTitle(DUAL_MIXED[1], "Built-in Display"), "DELL U2723QE");
  });

  it("computes logical rects with scale and 90-degree rotation", () => {
    const landscape = Displays.logicalRect({ name: "eDP-1", x: 0, y: 0, width: 1920, height: 1080, scale: 1.25, transform: 0 });
    assert.deepEqual(landscape, { name: "eDP-1", x: 0, y: 0, w: 1536, h: 864 });

    const portrait = Displays.logicalRect({ name: "DP-2", x: 1536, y: 0, width: 2560, height: 1440, scale: 1, transform: 1 });
    assert.deepEqual(portrait, { name: "DP-2", x: 1536, y: 0, w: 1440, h: 2560 });
    assert.equal(Displays.rotationDegrees(1), 90);
    assert.equal(Displays.isFlippedTransform(5), true);
  });

  it("builds snapshots for dual, mirrored, and disabled displays and maps proportional canvas geometry", () => {
    const dualSnap = Displays.buildSnapshot(DUAL_MIXED, "Built-in Display");
    assert.equal(dualSnap.enabledDisplays.length, 2);
    assert.equal(dualSnap.disabledDisplays.length, 0);
    assert.equal(dualSnap.mirrored, false);
    assert.equal(dualSnap.mirrorAvailable, true);

    const geom = Displays.computeCanvasGeometry(dualSnap.enabledDisplays, 340, 132, 12, 6);
    assert.equal(geom.rects.length, 2);
    // DP-1 (2560x1440 logical) must be proportionally larger than eDP-1 (1536x864 logical)
    assert.ok(geom.rects[1].width > geom.rects[0].width);
    assert.ok(geom.rects[1].height > geom.rects[0].height);
    // DP-1 sits to the right of eDP-1
    assert.ok(geom.rects[1].x > geom.rects[0].x);

    const mirroredSnap = Displays.buildSnapshot([
      SINGLE_INTERNAL[0],
      { ...DUAL_MIXED[1], mirrorOf: "eDP-1", x: 0, y: 0 }
    ]);
    assert.equal(mirroredSnap.mirrored, true);
    assert.deepEqual(mirroredSnap.mirroredBy["eDP-1"], ["DP-1"]);
    const mirrorGeom = Displays.computeCanvasGeometry(mirroredSnap.enabledDisplays, 340, 132, 12, 6);
    assert.equal(mirrorGeom.rects.length, 1);
    assert.equal(mirrorGeom.stackDepth, 1);
    assert.deepEqual(mirrorGeom.rects[0].mirroredBy, ["DP-1"]);

    const disabledSnap = Displays.buildSnapshot([
      { ...SINGLE_INTERNAL[0], enabled: false, focused: false },
      DUAL_MIXED[1]
    ]);
    assert.equal(disabledSnap.enabledDisplays.length, 1);
    assert.equal(disabledSnap.disabledDisplays.length, 1);
    assert.equal(Displays.resolveSelectedName(disabledSnap.displays, "", "DP-1"), "DP-1");
    assert.equal(Displays.resolveSelectedName(disabledSnap.displays, "eDP-1", "DP-1"), "eDP-1");
  });

  it("includes active non-preset scales, validates custom scale strictly, and revalidates on resolution change", () => {
    // Active 1.5x on 3840x2160 is not in SCALE_PRESETS but must appear and be highlighted.
    const chips = Displays.scaleChipOptions(Displays.SCALE_PRESETS, 1.5, 3840, 2160);
    const chip15 = chips.find((c) => c.value === "1.5");
    assert.ok(chip15, "1.5x chip must be included");
    assert.equal(chip15.active, true);
    assert.equal(chip15.custom, true);

    // Valid custom scale 1.5 on 3840x2160 -> 2560x1440 logical.
    const ok = Displays.validateCustomScale("1.5", 3840, 2160, 0);
    assert.equal(ok.valid, true);
    assert.equal(ok.logicalWidth, 2560);
    assert.equal(ok.logicalHeight, 1440);

    // Invalid inputs: empty, non-numeric, out of range, and non-divisor 1.37 (never silently rounded).
    assert.equal(Displays.validateCustomScale("", 1920, 1080).reason, "empty");
    assert.equal(Displays.validateCustomScale("abc", 1920, 1080).reason, "nan");
    assert.equal(Displays.validateCustomScale("0.5", 1920, 1080).reason, "range");
    assert.equal(Displays.validateCustomScale("5", 1920, 1080).reason, "range");
    const bad = Displays.validateCustomScale("1.37", 1920, 1080);
    assert.equal(bad.valid, false);
    assert.equal(bad.reason, "incompatible");
    assert.equal(bad.scale, 1.37);
    assert.equal(bad.cleanSuggestion, "1.5");

    // Resolution-dependent scale revalidation: 1.6x is valid on 1920x1080, incompatible on 1366x768.
    assert.equal(Displays.validateCustomScale("1.6", 1920, 1080).valid, true);
    const draft = Displays.updateDraftDisplay(
      [{ ...SINGLE_INTERNAL[0], scale: 1.6, availableModes: ["1920x1080@60.00Hz", "1366x768@60.00Hz"] }],
      "eDP-1",
      { resolution: "1366x768" }
    );
    const snap = Displays.buildSnapshot(draft);
    assert.equal(snap.enabledDisplays[0].scale, 1.6); // never silently rounded!
    assert.equal(snap.enabledDisplays[0].scaleValid, false);
    assert.equal(Displays.validateDraft(snap).ok, false);
  });

  it("handles draft changes, mixed-scale rotated arrangement, and transaction payload building", () => {
    const applied = Displays.buildSnapshot(DUAL_MIXED);
    assert.equal(Displays.draftHasChanges(applied.displays, applied.displays), false);

    // Rotate DP-1 by 90 degrees and move it above eDP-1.
    let draftRaw = Displays.updateDraftDisplay(DUAL_MIXED, "DP-1", { rotation: 90 });
    let draftSnap = Displays.buildSnapshot(draftRaw);
    assert.equal(draftSnap.enabledDisplays[1].rotation, 90);
    assert.equal(draftSnap.enabledDisplays[1].logicalWidth, 1440);
    assert.equal(draftSnap.enabledDisplays[1].logicalHeight, 2560);

    const moved = Displays.placeDisplay(draftSnap.layoutRects, "DP-1", "above");
    assert.ok(moved !== null);
    draftRaw = Displays.applyDraftRects(draftRaw, moved);
    draftSnap = Displays.buildSnapshot(draftRaw);
    assert.equal(Displays.draftHasChanges(applied.displays, draftSnap.displays), true);
    assert.equal(Displays.validateDraft(draftSnap).ok, true);

    const payload = Displays.buildTransactionPayload("tx-unit-1", applied, draftSnap, 15);
    assert.ok(payload !== null);
    assert.equal(payload.txId, "tx-unit-1");
    assert.equal(payload.timeoutSeconds, 15);
    assert.equal(payload.targets.length, 2);

    // CC7.4: Docked internal scale conflict detected & blocked by validateDraft.
    const dockedInternalScale = Displays.updateDraftDisplay(DUAL_MIXED, "eDP-1", { scale: 1.6 });
    const dockedSnap = Displays.buildSnapshot(dockedInternalScale);
    assert.equal(Displays.hasDockedInternalScaleConflict(applied, dockedSnap), true);
    assert.equal(Displays.validateDraft(dockedSnap, applied).ok, false);
    assert.equal(Displays.buildTransactionPayload("tx-conflict", applied, dockedSnap, 15), null);

    // CC7.4: Unadvertised mode rejected (never synthesizes 1920x1080@60).
    const badModeSnap = Displays.buildSnapshot([{ ...DUAL_MIXED[1], width: 1366, height: 768, refreshRate: 60 }]);
    assert.equal(Displays.isAdvertisedMode(DUAL_MIXED[1].availableModes, 1366, 768, 60), false);
    assert.equal(Displays.validateDraft(badModeSnap).ok, false);

    // CC7.4: Mirrored topology rejected for custom tx (delegated to native panel).
    const mirrorSnap = Displays.buildSnapshot([
      SINGLE_INTERNAL[0],
      { ...DUAL_MIXED[1], mirrorOf: "eDP-1", x: 0, y: 0 }
    ]);
    assert.equal(Displays.displayModeOf(mirrorSnap), "mirror");
    assert.equal(Displays.validateDraft(mirrorSnap).ok, false);
    assert.equal(Displays.normalizeMirrorOf("none"), "");
    assert.equal(Displays.normalizeMirrorOf("eDP-1"), "eDP-1");
  });
});
