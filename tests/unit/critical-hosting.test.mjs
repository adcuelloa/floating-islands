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

test("Control Center hosts one native instance per indicator, without its covered ones", () => {
  const indicator = (extra) => ({ layout: { centerBegin: [{ id: "omarchy.indicators", ...extra }], right: ["omarchy.network"] } });
  const settingsFor = (barConfig, cc) => Settings.read({ ...barConfig, islands: { controlCenter: cc } }, "islands");
  const indicators = (barConfig, cc) => plain(Settings.hostedEntries(barConfig, settingsFor(barConfig, cc)))
    .filter((e) => e.id === "omarchy.indicators");

  const defaultConfig = indicator({});
  assert.deepEqual(indicators(defaultConfig, false), [{ id: "omarchy.indicators", settings: {}, extra: true }],
    "native defaults in one instance without the Control Center");

  const on = indicators(defaultConfig, true);
  assert.deepEqual(on.map((e) => [e.key, e.settings.items]), [
    ["omarchy.indicators#PasswordlessSudo", ["PasswordlessSudo"]],
    ["omarchy.indicators#ScreenRecording", ["ScreenRecording"]],
    ["omarchy.indicators#RemoteSession", ["RemoteSession"]],
    ["omarchy.indicators#Reminder", ["Reminder"]],
  ]);
  assert.ok(on.every((e) => e.extra === true && e.instance === 0));
  assert.deepEqual(plain(Hosted.uniqueIds(on).map((k) => Hosted.moduleId(k))), Array(4).fill("omarchy.indicators"));
  const coverage = plain(Settings.criticalIndicatorCoverage(defaultConfig, settingsFor(defaultConfig, true),
    plain(Settings.hostedEntries(defaultConfig, settingsFor(defaultConfig, true)))));
  assert.equal(coverage.status, "covered");
  assert.equal(coverage.hostedCount, 1, "one configured instance, hosted");
  assert.equal(coverage.hostedSlots, 4);

  // Other native settings reach every part; explicit lists keep their own
  // indicators, order and per-item settings; duplicates and bad ids drop.
  assert.deepEqual(indicators(indicator({ alwaysShow: true }), true)[0].settings, { alwaysShow: true, items: ["PasswordlessSudo"] });
  assert.deepEqual(indicators(indicator({ items: ["NightLight", { id: "ScreenRecording", x: 1 }, "NightLight", "../x"] }), true)
    .map((e) => e.settings.items), [["NightLight"], [{ id: "ScreenRecording", x: 1 }]]);
  assert.deepEqual(indicators(indicator({ indicators: ["Dnd"] }), true).map((e) => e.settings), [{ items: ["Dnd"] }]);
  // An empty list means the native default inventory.
  assert.equal(indicators(indicator({ items: [] }), true).length, 4);
  assert.deepEqual(plain(Settings.CONTROL_CENTER_INDICATOR_IDS.filter((id) => Settings.CRITICAL_INDICATOR_IDS.includes(id))), [],
    "no critical indicator is ever left to the Control Center");

  // Several configured instances keep distinct keys.
  const two = { layout: { centerBegin: [{ id: "omarchy.indicators", items: ["ScreenRecording"] }],
    right: [{ id: "omarchy.indicators", items: ["ScreenRecording", "Reminder"] }] } };
  assert.deepEqual(indicators(two, true).map((e) => e.key),
    ["omarchy.indicators#ScreenRecording", "omarchy.indicators#1:ScreenRecording", "omarchy.indicators#1:Reminder"]);
});

test("presentation order leads with the indicators and ends with the status utilities", () => {
  const right = ["omarchy.tray", "omarchy.keyboard-layout", "user.agents", "omarchy.bluetooth", "omarchy.network",
    "omarchy.mv7plus", "user.audio", "omarchy.monitor", "omarchy.power"];
  const barConfig = { layout: { centerBegin: [{ id: "omarchy.indicators" }], right } };
  const categories = { "omarchy.mv7plus": "Audio", "user.audio": "Audio", "omarchy.power": "System", "omarchy.tray": "Status" };
  const read = (islands) => Settings.read({ ...barConfig, islands }, "islands");
  const keys = (islands) => {
    const settings = read(islands);
    return plain(Settings.presentationOrder(Settings.hostedEntries(barConfig, settings), settings, categories)).map((e) => e.key || e.id);
  };

  assert.deepEqual(keys({ controlCenter: true }), [
    "omarchy.indicators#PasswordlessSudo", "omarchy.indicators#ScreenRecording", "omarchy.indicators#RemoteSession", "omarchy.indicators#Reminder",
    "omarchy.tray", "omarchy.keyboard-layout", "user.agents", "omarchy.power",
    "omarchy.bluetooth", "omarchy.network", "omarchy.mv7plus", "user.audio", "omarchy.monitor",
  ]);
  // Without the Control Center, the configured order with indicators last, as before.
  assert.deepEqual(keys({}), [...right, "omarchy.indicators"]);
  // An explicit hosted list is the user's order.
  const hosted = ["omarchy.network", "omarchy.indicators", "omarchy.bluetooth"];
  assert.deepEqual(keys({ controlCenter: true, hosted }), ["omarchy.network",
    "omarchy.indicators#PasswordlessSudo", "omarchy.indicators#ScreenRecording", "omarchy.indicators#RemoteSession", "omarchy.indicators#Reminder",
    "omarchy.bluetooth"]);
  // Numbered hotkeys keep counting in configured order.
  const settings = read({ controlCenter: true });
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

// CC8.6 review, finding C: splitting the indicator presentation must not
// spend the configured widget budget.
test("per-indicator slots do not displace configured widgets", () => {
  const right = Array.from({ length: 23 }, (_, i) => i === 22 ? "omarchy.network" : "user.widget" + i);
  const hostedIds = (config, cc) => {
    const settings = Settings.read({ ...config, islands: { controlCenter: cc } }, "islands");
    return plain(Settings.hostedEntries(config, settings));
  };
  const one = { layout: { centerBegin: [{ id: "omarchy.indicators" }], right } };
  for (const cc of [false, true]) {
    const entries = hostedIds(one, cc);
    assert.deepEqual(entries.filter((e) => e.id !== "omarchy.indicators").map((e) => e.id), right,
      `all 23 configured widgets hosted (controlCenter ${cc})`);
  }
  assert.equal(hostedIds(one, true).filter((e) => e.id === "omarchy.indicators").length, 4, "four slots, one group");

  // Seven default groups: capacity is charged per group, as before splitting.
  const seven = { layout: { centerBegin: Array.from({ length: 7 }, () => ({ id: "omarchy.indicators" })), right } };
  const before = hostedIds(seven, false).filter((e) => e.id !== "omarchy.indicators").length;
  const after = hostedIds(seven, true).filter((e) => e.id !== "omarchy.indicators").length;
  assert.equal(before, Settings.MAX_HOSTED - 7);
  assert.equal(after, before, "the same widgets as the grouped presentation");
  assert.equal(hostedIds(seven, true).filter((e) => e.id === "omarchy.indicators").length, 28, "slots bounded by the native inventory per group");

  // A group never yields more slots than the native inventory has indicators.
  const long = { layout: { centerBegin: [{ id: "omarchy.indicators", items: [
    ...Settings.DEFAULT_INDICATOR_IDS, ...Settings.DEFAULT_INDICATOR_IDS, "Unknown", "Other" ] }], right: [] } };
  assert.equal(hostedIds(long, true).length, Settings.DEFAULT_INDICATOR_IDS.length);
});

test("coverage classifies an explicit list with no valid indicator as an excluded subset", () => {
  const config = (items) => ({ layout: { centerBegin: [{ id: "omarchy.indicators", items }], right: ["omarchy.network"] } });
  const coverage = (barConfig, cc) => {
    const settings = Settings.read({ ...barConfig, islands: { controlCenter: cc } }, "islands");
    return plain(Settings.criticalIndicatorCoverage(barConfig, settings, plain(Settings.hostedEntries(barConfig, settings))));
  };
  for (const cc of [false, true]) {
    const invalid = coverage(config(["../x", "Unknown"]), cc);
    assert.equal(invalid.status, "excluded_subset", `invalid-only list (controlCenter ${cc})`);
    assert.deepEqual(invalid.coveredCritical.filter((id) => id !== "Unknown"), cc ? [] : []);
  }
  assert.equal(coverage(config(["ScreenRecording"]), true).status, "excluded_subset", "a valid subset is still a subset");
  assert.equal(coverage(config(["PasswordlessSudo", "ScreenRecording", "RemoteSession"]), true).status, "covered");
  // Two groups, one of them invalid-only: the valid group is hosted, nothing was lost to capacity.
  const two = { layout: { centerBegin: [{ id: "omarchy.indicators" }, { id: "omarchy.indicators", items: ["../x"] }] } };
  assert.equal(coverage(two, true).status, "covered");
  assert.equal(coverage(two, true).hostedCount, 1);
});

test("indicatorsLast moves only the indicator slots to the end, keeping both orders", () => {
  const entries = [
    { id: "omarchy.indicators", key: "omarchy.indicators#PasswordlessSudo" },
    { id: "omarchy.indicators", key: "omarchy.indicators#ScreenRecording" },
    { id: "user.agents" }, { id: "omarchy.bluetooth" }, { id: "omarchy.monitor" },
  ];
  assert.deepEqual(plain(Settings.indicatorsLast(entries)).map((e) => e.key || e.id),
    ["user.agents", "omarchy.bluetooth", "omarchy.monitor", "omarchy.indicators#PasswordlessSudo", "omarchy.indicators#ScreenRecording"]);
  assert.deepEqual(plain(Settings.indicatorsLast([])), []);
});
