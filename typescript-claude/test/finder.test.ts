import { test } from "node:test";
import assert from "node:assert/strict";
import { findRoute, QueryError } from "../src/finder.js";
import { loadMap, type RegionMap } from "../src/loader.js";
import { assertRoute, graph, STATES } from "./support.js";

const usa = loadMap(STATES);

/** Obviously correct, unpruned search used as a reference. */
function bruteForce(map: RegionMap, start: string, regions: readonly string[]): boolean {
  const left = new Set(regions);
  const walk = (v: string): boolean => {
    left.delete(v);
    const found = left.size === 0 || map.get(v)!.some((w) => left.has(w) && walk(w));
    left.add(v);
    return found;
  };
  return walk(start);
}

function random(seed: number): () => number {
  return () => (seed = (seed * 48271) % 2147483647) / 2147483647;
}

test("finds a tour of the supplied map from the District of Columbia", () => {
  assert.equal(usa.size, 49);
  assertRoute(usa, findRoute(usa, "wdc"), "wdc");
});

test("answers from every start region, in reasonable time", () => {
  const began = performance.now();
  let found = 0;
  for (const start of usa.keys()) {
    const route = findRoute(usa, start);
    if (route) {
      assertRoute(usa, route, start);
      found++;
    }
  }
  assert.ok(found > 0);
  // Maine has one neighbour, so a tour from elsewhere must end there.
  assertRoute(usa, findRoute(usa, "me"), "me");
  // New York is the only way out of New England.
  assert.equal(findRoute(usa, "ny"), null);
  assert.ok(performance.now() - began < 30_000);
});

test("restricts the tour to the regions of interest", () => {
  const west = ["wa", "or", "ca", "nv", "id", "ut", "az"];
  assertRoute(usa, findRoute(usa, "wa", west), "wa", west);
  // Washington and Arizona are not connected without the states between them.
  assert.equal(findRoute(usa, "wa", ["wa", "az"]), null);
  assert.deepEqual(findRoute(usa, "wdc", ["wdc"]), ["wdc"]);
  assert.deepEqual(findRoute(usa, "wdc", ["md", "wdc", "md"]), ["wdc", "md"]);
});

test("rejects unknown regions and a start outside the list", () => {
  assert.throws(() => findRoute(usa, "zz"), QueryError);
  assert.throws(() => findRoute(usa, "wdc", ["wdc", "zz"]), QueryError);
  assert.throws(() => findRoute(usa, "wdc", ["md", "va"]), QueryError);
});

test("reports dead ends and splits as having no route", () => {
  assert.equal(findRoute(graph("hub-a hub-b hub-c"), "hub"), null);
  assert.equal(findRoute(graph("a-b b-c"), "b"), null);
  assert.equal(findRoute(graph("a-b c-d"), "a"), null);
  assert.equal(findRoute(graph("a-b", ["island"]), "a"), null);
});

test("handles maps with more regions than fit in a machine word", () => {
  const edges = Array.from({ length: 199 }, (_, i) => `${i}-${i + 1}`).join(" ");
  const line = graph(edges);
  assertRoute(line, findRoute(line, "0"), "0");
  assert.equal(findRoute(line, "100"), null);
});

test("agrees with brute force on random graphs", () => {
  const next = random(12345);
  for (let trial = 0; trial < 3000; trial++) {
    const names = Array.from({ length: 2 + Math.floor(next() * 8) }, (_, i) => `r${i}`);
    const density = 0.15 + next() * 0.6;
    const edges = names.flatMap((a, i) =>
      names.slice(i + 1).filter(() => next() < density).map((b) => `${a}-${b}`),
    );
    const map = graph(edges.join(" "), names);
    const start = names[Math.floor(next() * names.length)];
    const route = findRoute(map, start);
    assert.equal(route !== null, bruteForce(map, start, names), `${edges} from ${start}`);
    if (route) assertRoute(map, route, start);
  }
});

test("agrees with brute force on connected pieces of the supplied map", () => {
  const next = random(999);
  const pick = <T>(list: readonly T[]) => list[Math.floor(next() * list.length)];
  for (let trial = 0; trial < 1000; trial++) {
    const region = new Set([pick([...usa.keys()])]);
    const size = 2 + Math.floor(next() * 14);
    while (region.size < size) region.add(pick(usa.get(pick([...region]))!));
    const regions = [...region];
    const start = pick(regions);
    const route = findRoute(usa, start, regions);
    assert.equal(route !== null, bruteForce(usa, start, regions), `${regions} from ${start}`);
    if (route) assertRoute(usa, route, start, regions);
  }
});
