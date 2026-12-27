import { test } from "node:test";
import assert from "node:assert/strict";
import { loadMap, MapError, parseMap } from "../src/loader.js";
import { STATES } from "./support.js";

const states = (value: unknown) => JSON.stringify({ states: value });
const region = (...borders: unknown[]) => ({ name: "x", borders });

test("loads the supplied map", () => {
  const map = loadMap(STATES);
  assert.equal(map.size, 49);
  assert.deepEqual([...map.get("wdc")!].sort(), ["md", "va"]);
});

test("rejects malformed input", () => {
  const bad: [string, RegExp][] = [
    ["{", /invalid JSON/],
    ["[]", /"states"/],
    ["{}", /"states"/],
    [states([]), /"states"/],
    [states({ a: 1 }), /not an object/],
    [states({ a: { borders: [] } }), /"name"/],
    [states({ a: { name: "x" } }), /"borders"/],
    [states({ a: region(1) }), /"borders"/],
    [states({ a: region("a") }), /itself/],
    [states({ a: region("b") }), /unknown/],
    [states({ a: region("constructor") }), /unknown/],
    [states({ a: region("b"), b: region() }), /not mutual/],
    [states({ a: region("b", "b"), b: region("a") }), /twice/],
  ];
  for (const [text, message] of bad) {
    assert.throws(() => parseMap(text), { name: "MapError", message }, text);
  }
});

test("reports a missing file", () => {
  assert.throws(() => loadMap("/no/such/file.json"), MapError);
});
