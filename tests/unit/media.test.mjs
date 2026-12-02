import test from "node:test"
import assert from "node:assert/strict"
import { load } from "./qmljs.mjs"

const Media = load("logic/Media.js")
const plain = (value) => JSON.parse(JSON.stringify(value))

test("Media.formatTime formats mm:ss, h:mm:ss, and rejects invalid inputs", () => {
  assert.equal(Media.formatTime(0), "0:00")
  assert.equal(Media.formatTime(5), "0:05")
  assert.equal(Media.formatTime(75), "1:15")
  assert.equal(Media.formatTime(3661), "1:01:01")
  assert.equal(Media.formatTime(-1), "")
  assert.equal(Media.formatTime(NaN), "")
  assert.equal(Media.formatTime("10"), "")
})

test("Media.artwork extracts album, playerName, and filters artUrl schemes", () => {
  const art = plain(Media.artwork({
    trackAlbum: "  Neon\nRain ",
    trackArtUrl: "file:///tmp/cover.png",
    identity: "Spotify"
  }))
  assert.deepEqual(art, {
    album: "Neon Rain",
    artUrl: "file:///tmp/cover.png",
    playerName: "Spotify"
  })

  const unsafe = plain(Media.artwork({ trackArtUrl: "javascript:alert(1)" }))
  assert.equal(unsafe.artUrl, "")
})
