import QtQuick
import QtTest
import qs.Commons as Commons
import "../../plugin/theme"
import "../../plugin/widgets"

// The Quick Settings icons are centred on their ink, not on a text line box
// or advance width: each icon's painted bounds (a native glyph's tight
// outline from the shell font's metrics, a Lucide icon's path bounds) are
// mapped into its disc, at 1x and 1.25x, in every state that changes the
// icon (Record and Stop, microphone on and off).
Item {
  id: scene
  width: 800
  height: 200

  Theme { id: testTheme }

  QtObject {
    id: testStrings
    function t(key) { return key }
  }

  component Status: QtObject {
    property bool available: true
    property bool known: true
    property bool enabled: false
    property bool busy: false
    property bool error: false
    property bool checked: true
    property int count: 0
    property string detail: ""
    property var peers: []
    property bool stayAwake: false
    property bool doNotDisturb: false
    function activate() { return false }
  }

  Status { id: testProxy }

  Row {
    id: row
    Repeater {
      id: tiles
      model: ["nightlight", "stayAwake", "doNotDisturb", "microphone", "reminder", "screenRecording",
        "remoteSession", "passwordlessSudo", "displays", "systemUpdate"]
      ControlCenterTile {
        required property string modelData
        theme: testTheme
        strings: testStrings
        key: modelData
        kind: modelData === "displays" ? "action" : (["reminder", "screenRecording", "systemUpdate"].indexOf(modelData) !== -1 ? "statusAction"
          : (["remoteSession", "passwordlessSudo"].indexOf(modelData) !== -1 ? "status" : "toggle"))
        proxy: testProxy
      }
    }
  }

  TextMetrics { id: metrics }

  TestCase {
    name: "QuickSettingsOpticalAlignment"
    when: windowShown

    function find(item, name) {
      if (item.objectName === name) return item
      for (const c of item.children) { const hit = find(c, name); if (hit) return hit }
      return null
    }
    function shapeOf(item) {
      if (item.preferredRendererType !== undefined) return item
      for (const c of item.children) { const hit = shapeOf(c); if (hit) return hit }
      return null
    }
    function mapRect(item, r, to) {
      const a = item.mapToItem(to, r.x, r.y)
      const b = item.mapToItem(to, r.x + r.width, r.y + r.height)
      return { x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), width: Math.abs(b.x - a.x), height: Math.abs(b.y - a.y) }
    }

    // The icon's painted ink in its disc's coordinates.
    function ink(tile) {
      const disc = find(tile, "tileCircle")
      const icon = find(tile, "tileIcon")
      const text = find(icon, "strokeIconGlyph")
      if (text && text.visible && text.parent.visible) {
        metrics.font.family = text.font.family
        metrics.font.pixelSize = text.font.pixelSize * 100
        metrics.text = text.text
        const tb = metrics.tightBoundingRect
        const t = { x: tb.x, y: tb.y, width: tb.width, height: tb.height }
        const advance = metrics.advanceWidth
        // A codepoint no font provides (U+10FFFD, plane 16 private use):
        // when the native glyph measures the same, no installed font has it
        // and the "ink" is the missing-glyph box, not the native symbol.
        metrics.text = "\uDBFF\uDFFD"
        const nb = metrics.tightBoundingRect
        const missing = t.x === nb.x && t.y === nb.y && t.width === nb.width && t.height === nb.height
        metrics.text = text.text
        // Where Qt puts the glyph's origin: a centred line centres the
        // advance, not the (wider) box a Nerd Font glyph reports.
        const offset = text.effectiveHorizontalAlignment === Text.AlignHCenter ? (text.width - advance / 100) / 2 : 0
        return { kind: "glyph", missing: missing, codepoint: text.text.codePointAt(0).toString(16), disc: disc, rect: mapRect(text, { x: offset + t.x / 100, y: text.baselineOffset + t.y / 100, width: t.width / 100, height: t.height / 100 }, disc) }
      }
      const shape = shapeOf(icon)
      return { kind: "lucide", disc: disc, rect: mapRect(shape, shape.boundingRect, disc) }
    }

    // The rendered ink: the bounds of the pixels inside the disc (cropped
    // from one grab of the scene) that stand out from its fill by more than
    // half the icon's contrast.
    function rendered(img, tile) {
      const disc = find(tile, "tileCircle")
      const o = disc.mapToItem(scene, 0, 0)
      const w = disc.width
      const h = disc.height
      const r2 = Math.pow(w / 2 - 4, 2)
      function lum(x, y) {
        const c = img.pixel(Math.round(o.x) + x, Math.round(o.y) + y)
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
      }
      function inside(x, y) { return Math.pow(x + 0.5 - w / 2, 2) + Math.pow(y + 0.5 - h / 2, 2) <= r2 }
      const fill = lum(Math.round(w / 2), 5)
      let peak = 0
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (inside(x, y)) peak = Math.max(peak, Math.abs(lum(x, y) - fill))
      let x0 = w, y0 = h, x1 = -1, y1 = -1
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inside(x, y) || Math.abs(lum(x, y) - fill) < peak / 2) continue
        x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y)
      }
      return { dx: (x0 + x1 + 1) / 2 - w / 2, dy: (y0 + y1 + 1) / 2 - h / 2, w: x1 - x0 + 1, h: y1 - y0 + 1 }
    }

    function measure(label) {
      const out = []
      const img = grabImage(scene)
      for (let i = 0; i < tiles.count; i++) {
        const tile = tiles.itemAt(i)
        const m = ink(tile)
        const r = m.rect
        const px = rendered(img, tile)
        out.push({
          key: tile.key + (tile.action === "stop" ? ":stop" : ""), kind: m.kind,
          missing: m.missing === true, codepoint: m.codepoint || "",
          dx: Math.round((r.x + r.width / 2 - m.disc.width / 2) * 100) / 100,
          dy: Math.round((r.y + r.height / 2 - m.disc.height / 2) * 100) / 100,
          w: Math.round(r.width * 100) / 100, h: Math.round(r.height * 100) / 100, disc: m.disc.width,
          px: px
        })
      }
      console.log("cc8633-alignment " + label + " " + JSON.stringify(out))
      return out
    }

    // Measured outline and rendered pixels: a native glyph's ink is centred
    // to within half a pixel, as the Lucide icons are.
    function test_inkCentred() {
      const all = []
      for (const scale of [1, 1.25]) {
        Commons.Style.spacing.scale = scale
        for (const on of [false, true]) {
          testProxy.enabled = on
          testProxy.stayAwake = on
          testProxy.doNotDisturb = on
          wait(50)
          for (const m of measure((on ? "active@" : "inactive@") + scale)) all.push({ label: (on ? "active@" : "inactive@") + scale, m: m })
        }
      }
      Commons.Style.spacing.scale = 1
      testProxy.enabled = false
      testProxy.stayAwake = false
      testProxy.doNotDisturb = false
      verify(all.some(function(e) { return e.m.key === "screenRecording:stop" }), "Stop measured")
      // The reference is a symmetric stroke icon in the same state: the
      // disc's own whole-pixel centre (an odd disc puts every icon half a
      // pixel off its geometric centre alike).
      for (const e of all) {
        if (e.m.kind !== "glyph" && e.m.key !== "screenRecording:stop") continue
        // Precondition: the shell font provides the native glyph. Without it
        // every native icon is the same fallback box and centring it proves
        // nothing (Omarchy depends on ttf-jetbrains-mono-nerd-basic).
        verify(!e.m.missing, e.label + ": " + e.m.key + " has no glyph for U+" + e.m.codepoint.toUpperCase() + " in the shell font")
        const ref = all.filter(function(r) { return r.label === e.label && r.m.key === "systemUpdate" })[0].m
        verify(Math.abs(e.m.dx - ref.dx) <= 0.25 && Math.abs(e.m.dy - ref.dy) <= 0.25, e.label + ": " + e.m.key + " outline centred as the stroke icons " + JSON.stringify(e.m) + " ref " + JSON.stringify(ref))
        verify(Math.abs(e.m.px.dx - ref.px.dx) <= 0.5 && Math.abs(e.m.px.dy - ref.px.dy) <= 0.5, e.label + ": " + e.m.key + " rendered ink centred as the stroke icons " + JSON.stringify(e.m.px))
      }
    }
  }
}
