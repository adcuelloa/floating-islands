import { test } from "node:test";
import assert from "node:assert/strict";
import { load } from "./qmljs.mjs";

const Settings = load("logic/Settings.js");
const Hosted = load("logic/Hosted.js");
const plain = (value) => JSON.parse(JSON.stringify(value));

test("critical indicators are not displaced at MAX_HOSTED saturation and preserve numbered hotkeys", () => {
  const rightWidgets = [];
  for (let i = 0; i < 26; i++) rightWidgets.push("user.widget" + i);
  const barConfig = {
    layout: {
      centerBegin: [{ id: "omarchy.indicators", items: ["PasswordlessSudo", "ScreenRecording", "RemoteSession"], alwaysShow: false }],
      right: rightWidgets,
    },
  };
  const settings = Settings.read(barConfig, "islands");
  const entries = plain(Settings.hostedEntries(barConfig, settings));

  assert.equal(entries.length, Settings.MAX_HOSTED);
  const indicatorEntries = entries.filter((e) => e.id === "omarchy.indicators");
  assert.equal(indicatorEntries.length, 1);
  assert.deepEqual(indicatorEntries[0].settings.items, ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]);
  assert.equal(indicatorEntries[0].extra, true, "remains unnumbered so SUPER+CTRL+1..9 stay intact");

  const coverage = plain(Settings.criticalIndicatorCoverage(barConfig, settings, entries));
  assert.equal(coverage.status, "covered");
  assert.deepEqual(coverage.missingCritical, []);
});

test("optional capacity is independent of indicator ordering and explicit extras", () => {
  const right = Array.from({ length: 26 }, (_, i) => "user.widget" + i);
  const indicator = "omarchy.indicators";
  const layout = { centerBegin: [indicator], right };
  for (const islands of [
    { hosted: [indicator, ...right] },
    { hosted: [...right, indicator] },
    { hosted: right, extraHosted: [indicator, indicator] },
  ]) {
    const barConfig = { layout, islands };
    const settings = Settings.read(barConfig, "islands");
    const entries = plain(Settings.hostedEntries(barConfig, settings));
    assert.equal(entries.length, Settings.MAX_HOSTED);
    assert.equal(entries.filter((entry) => entry.id === indicator).length, 1);
    assert.deepEqual(entries.filter((entry) => entry.id !== indicator).map((entry) => entry.id), right.slice(0, Settings.MAX_HOSTED - 1));
    assert.equal(Settings.criticalIndicatorCoverage(barConfig, settings, entries).status, "covered");
  }
});

test("multiple omarchy.indicators instances preserve subsets, legacy indicators key, alwaysShow, and distinct slot keys", () => {
  const barConfig = {
    layout: {
      centerBegin: [
        { id: "omarchy.indicators", items: ["PasswordlessSudo", "ScreenRecording"], alwaysShow: false },
      ],
      right: [
        "omarchy.power",
        { id: "omarchy.indicators", indicators: ["RemoteSession", "NightLight"], alwaysShow: true },
      ],
    },
  };
  const settings = Settings.read(barConfig, "islands");
  const entries = plain(Settings.hostedEntries(barConfig, settings));
  const indicatorEntries = entries.filter((e) => e.id === "omarchy.indicators");

  assert.equal(indicatorEntries.length, 2);
  assert.deepEqual(indicatorEntries[0].settings, { items: ["PasswordlessSudo", "ScreenRecording"], alwaysShow: false });
  assert.deepEqual(indicatorEntries[1].settings, { indicators: ["RemoteSession", "NightLight"], alwaysShow: true });
  assert.equal(indicatorEntries[1].key, "omarchy.indicators#1");

  const keys = plain(Hosted.uniqueIds(entries));
  assert.deepEqual(keys, ["omarchy.power", "omarchy.indicators", "omarchy.indicators#1"]);
  assert.equal(Hosted.moduleId("omarchy.indicators"), "omarchy.indicators");
  assert.equal(Hosted.moduleId("omarchy.indicators#1"), "omarchy.indicators");

  const byKey = plain(Hosted.settingsById(entries));
  assert.deepEqual(byKey["omarchy.indicators"], { items: ["PasswordlessSudo", "ScreenRecording"], alwaysShow: false });
  assert.deepEqual(byKey["omarchy.indicators#1"], { indicators: ["RemoteSession", "NightLight"], alwaysShow: true });

  const coverage = plain(Settings.criticalIndicatorCoverage(barConfig, settings, entries));
  assert.equal(coverage.status, "covered");
  assert.equal(coverage.hostedCount, 2);
  assert.deepEqual(coverage.missingCritical, []);
});

test("criticalIndicatorCoverage distinguishes explicit exclusions from accidental omission", () => {
  const baseLayout = {
    layout: {
      centerBegin: ["omarchy.indicators"],
      right: ["omarchy.power"],
    },
  };

  // 1. hostWidgets: false
  const disabledSettings = Settings.read({ islands: { hostWidgets: false } }, "islands");
  assert.equal(
    Settings.criticalIndicatorCoverage(baseLayout, disabledSettings, Settings.hostedEntries(baseLayout, disabledSettings)).status,
    "excluded_host_disabled",
  );

  // 2. Explicit hosted list omitting omarchy.indicators (not overridden)
  const explicitSettings = Settings.read({ islands: { hosted: ["omarchy.power"] } }, "islands");
  const explicitEntries = plain(Settings.hostedEntries(baseLayout, explicitSettings));
  assert.deepEqual(explicitEntries.map((e) => e.id), ["omarchy.power"]);
  assert.equal(
    Settings.criticalIndicatorCoverage(baseLayout, explicitSettings, explicitEntries).status,
    "excluded_explicit_hosted",
  );

  // 3. Removed from bar.layout
  const noIndicatorsLayout = { layout: { right: ["omarchy.power"] } };
  const defaultSettings = Settings.read({}, "islands");
  assert.equal(
    Settings.criticalIndicatorCoverage(noIndicatorsLayout, defaultSettings, Settings.hostedEntries(noIndicatorsLayout, defaultSettings)).status,
    "excluded_layout",
  );

  // 4. Explicit subset omitting critical indicators
  const subsetLayout = {
    layout: {
      centerBegin: [{ id: "omarchy.indicators", items: ["NightLight", "Dnd"] }],
      right: ["omarchy.power"],
    },
  };
  const subsetCoverage = plain(
    Settings.criticalIndicatorCoverage(subsetLayout, defaultSettings, Settings.hostedEntries(subsetLayout, defaultSettings)),
  );
  assert.equal(subsetCoverage.status, "excluded_subset");
  assert.deepEqual(subsetCoverage.missingCritical, ["PasswordlessSudo", "ScreenRecording", "RemoteSession"]);
});

test("Control Center leaves its covered indicators out of the default native inventory only", () => {
  const indicator = (extra) => ({ layout: { centerBegin: [{ id: "omarchy.indicators", ...extra }], right: ["omarchy.network"] } });
  const settingsFor = (barConfig, cc) => Settings.read({ ...barConfig, islands: { controlCenter: cc } }, "islands");

  const defaultConfig = indicator({});
  const off = plain(Settings.hostedEntries(defaultConfig, settingsFor(defaultConfig, false)));
  assert.deepEqual(off.find((e) => e.id === "omarchy.indicators").settings, {}, "native defaults without the Control Center");

  const on = plain(Settings.hostedEntries(defaultConfig, settingsFor(defaultConfig, true)));
  assert.deepEqual(on.find((e) => e.id === "omarchy.indicators").settings.items,
    ["PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder"]);
  const coverage = plain(Settings.criticalIndicatorCoverage(defaultConfig, settingsFor(defaultConfig, true), on));
  assert.equal(coverage.status, "covered");

  // Other native settings survive; explicit lists are the user's choice.
  const always = indicator({ alwaysShow: true });
  assert.deepEqual(plain(Settings.hostedEntries(always, settingsFor(always, true)))[1].settings,
    { alwaysShow: true, items: ["PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder"] });
  for (const explicit of [{ items: ["NightLight", "ScreenRecording"] }, { indicators: ["Dnd"] }]) {
    const config = indicator(explicit);
    assert.deepEqual(plain(Settings.hostedEntries(config, settingsFor(config, true)))[1].settings, explicit);
  }
  // An empty list means the native default inventory.
  const empty = indicator({ items: [] });
  assert.deepEqual(plain(Settings.hostedEntries(empty, settingsFor(empty, true)))[1].settings.items,
    ["PasswordlessSudo", "ScreenRecording", "RemoteSession", "Reminder"]);
  assert.deepEqual(plain(Settings.CONTROL_CENTER_INDICATOR_IDS.filter((id) => Settings.CRITICAL_INDICATOR_IDS.includes(id))), [],
    "no critical indicator is ever left to the Control Center");
});

test("presentation order puts the status utilities last and keeps configured order otherwise", () => {
  const right = ["omarchy.tray", "omarchy.keyboard-layout", "user.agents", "omarchy.bluetooth", "omarchy.network",
    "omarchy.mv7plus", "user.audio", "omarchy.monitor", "omarchy.power"];
  const barConfig = { layout: { centerBegin: [{ id: "omarchy.indicators" }], right } };
  const categories = { "omarchy.mv7plus": "Audio", "user.audio": "Audio", "omarchy.power": "System", "omarchy.tray": "Status" };
  const read = (islands) => Settings.read({ ...barConfig, islands }, "islands");
  const ids = (islands) => {
    const settings = read(islands);
    return plain(Settings.presentationOrder(Settings.hostedEntries(barConfig, settings), settings, categories)).map((e) => e.id);
  };

  assert.deepEqual(ids({ controlCenter: true }), [
    "omarchy.tray", "omarchy.keyboard-layout", "user.agents", "omarchy.power",
    "omarchy.indicators", "omarchy.bluetooth", "omarchy.network", "omarchy.mv7plus", "user.audio", "omarchy.monitor",
  ]);
  // Without the Control Center, the configured order with indicators last, as before.
  assert.deepEqual(ids({}), [...right, "omarchy.indicators"]);
  // An explicit hosted list is the user's order.
  const hosted = ["omarchy.network", "omarchy.indicators", "omarchy.bluetooth"];
  assert.deepEqual(ids({ controlCenter: true, hosted }), hosted);
  // Unknown categories and missing registries fall back to the configured order.
  const settings = read({ controlCenter: true });
  assert.deepEqual(plain(Settings.presentationOrder(Settings.hostedEntries(barConfig, settings), settings, null)).map((e) => e.id).slice(-4),
    ["omarchy.indicators", "omarchy.bluetooth", "omarchy.network", "omarchy.monitor"]);
  // Numbered hotkeys keep counting in configured order.
  assert.deepEqual(plain(Settings.hostedOrder(Settings.hostedEntries(barConfig, settings))), [...right, "omarchy.indicators"]);
});

test("Displays is hidden by default with the Control Center and kept mounted", () => {
  const read = (islands) => Settings.read({ islands }, "islands");
  assert.deepEqual(plain(Settings.replacedIds(read({}), true)), []);
  assert.deepEqual(plain(Settings.replacedIds(read({ controlCenter: true }), true)), ["omarchy.power", "omarchy.monitor"]);
  assert.deepEqual(plain(Settings.replacedIds(read({ controlCenter: true }), false)), ["omarchy.monitor"]);
  assert.deepEqual(plain(Settings.replacedIds(read({ controlCenter: true, showDisplays: true }), true)), ["omarchy.power"]);
  assert.deepEqual(plain(Settings.replacedIds(read({ controlCenter: true, hosted: ["omarchy.monitor"] }), true)), ["omarchy.power"]);
  assert.equal(read({ showDisplays: "yes" }).showDisplays, false);
});
