import assert from "node:assert/strict";
import { test } from "node:test";
import { loadMap, MapError, parseMap, regionIndex, restrictMap } from "../src/loader.js";
import { STATES } from "./helpers.js";

const region = (...borders: unknown[]) => ({ name: "x", borders });
const parse = (states: unknown) => parseMap(JSON.stringify({ states }));

test("loads the supplied data", () => {
  const map = loadMap(STATES);
  assert.equal(map.codes.length, 49);
  assert.equal(map.names[regionIndex(map, "wdc")], "District of Columbia");
});

test("rejects bad input with a MapError", () => {
  const bad: [string, () => unknown][] = [
    ["missing file", () => loadMap("/no/such/file.json")],
    ["not JSON", () => parseMap("{")],
    ["no states", () => parseMap("[]")],
    ["bad code", () => parse({ "a->b": region() })],
    ["no name", () => parse({ aa: { borders: [] } })],
    ["no borders", () => parse({ aa: { name: "x" } })],
    ["unknown neighbour", () => parse({ aa: region("zz") })],
    ["non-string neighbour", () => parse({ aa: region(3) })],
    ["own neighbour", () => parse({ aa: region("aa") })],
    ["repeated border", () => parse({ aa: region("bb", "bb"), bb: region("aa") })],
    ["one-way border", () => parse({ aa: region("bb"), bb: region() })],
    ["unknown region", () => restrictMap(loadMap(STATES), ["zz"])],
  ];
  for (const [label, action] of bad) assert.throws(action, MapError, label);
});

test("restricting keeps only the borders among the chosen regions", () => {
  const map = restrictMap(loadMap(STATES), ["wdc", "md", "va", "md"]);
  assert.deepEqual(map.codes, ["wdc", "md", "va"]);
  assert.deepEqual(map.neighbours.map((list) => [...list].sort()), [[1, 2], [0, 2], [0, 1]]);
});
