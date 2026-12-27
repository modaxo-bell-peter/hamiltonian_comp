import assert from "node:assert/strict";
import { test } from "node:test";
import { loadMap, type RegionMap, regionIndex, restrictMap } from "../src/loader.js";
import { SolverPool } from "../src/parallel.js";
import { Solver } from "../src/solver.js";
import { assertRoute, makeMap, STATES } from "./helpers.js";

const usa = loadMap(STATES);
const solve = (map: RegionMap, start: number) => new Solver(map.neighbours).solve([start]);

/** Unpruned search, as an independent judge of whether a route exists. */
function bruteForce(neighbours: number[][], head: number, seen = new Set([head])): boolean {
  if (seen.size === neighbours.length) return true;
  return neighbours[head].some((v) => {
    if (seen.has(v)) return false;
    seen.add(v);
    const found = bruteForce(neighbours, v, seen);
    seen.delete(v);
    return found;
  });
}

/** A small repeatable pseudo-random generator, giving numbers in [0, 1). */
function random(seed: number): () => number {
  return () => (seed = (seed * 48271) % 2147483647) / 2147483647;
}

function randomMap(rnd: () => number): RegionMap {
  const codes = Array.from({ length: 1 + Math.floor(rnd() * 10) }, (_, i) => `a${"abcdefghij"[i]}`);
  const density = 0.15 + rnd() * 0.5;
  const borders: [string, string][] = [];
  codes.forEach((a, i) => codes.slice(i + 1).forEach((b) => rnd() < density && borders.push([a, b])));
  return makeMap(codes, borders);
}

test("finds a route from the District of Columbia", () => {
  const start = regionIndex(usa, "wdc");
  assertRoute(usa, solve(usa, start), start);
});

test("handles every possible start region", () => {
  // Maine has a single neighbour, so from anywhere else a route must end there.
  let solved = 0;
  usa.codes.forEach((_, start) => {
    const route = solve(usa, start);
    if (route) {
      assertRoute(usa, route, start);
      solved++;
    }
  });
  assert.equal(solved, 42);
});

test("handles a different list of regions", () => {
  const west = restrictMap(usa, ["wa", "or", "ca", "nv", "id", "ut", "az"]);
  const start = regionIndex(west, "wa");
  assertRoute(west, solve(west, start), start);
});

test("reports that there is no route", () => {
  const apart = restrictMap(usa, ["wdc", "md", "wa"]);
  assert.equal(solve(apart, 0), null);
  const star = makeMap(["aa", "bb", "cc", "dd"], [["aa", "bb"], ["aa", "cc"], ["aa", "dd"]]);
  assert.equal(solve(star, 0), null);
});

test("handles a single region", () => {
  assert.deepEqual(solve(makeMap(["aa"], []), 0), [0]);
});

test("handles more than 64 regions", () => {
  const codes = Array.from({ length: 200 }, (_, i) => String.fromCharCode(97 + Math.floor(i / 26), 97 + (i % 26)));
  const line = makeMap(codes, codes.slice(1).map((code, i) => [codes[i], code]));
  assertRoute(line, solve(line, 0), 0);
  assert.equal(solve(line, 100), null);
});

test("agrees with brute force on random maps", () => {
  const rnd = random(1);
  for (let trial = 0; trial < 3000; trial++) {
    const map = randomMap(rnd);
    const start = Math.floor(rnd() * map.codes.length);
    const route = solve(map, start);
    assert.equal(route !== null, bruteForce(map.neighbours, start), `trial ${trial}`);
    if (route) assertRoute(map, route, start);
  }
});

test("can be told to give up", () => {
  // A 6 by 60 grid needs far more than the 256 steps between checks.
  const grid = Array.from({ length: 360 }, (_, v) =>
    [v % 6 > 0 ? v - 1 : -1, v % 6 < 5 ? v + 1 : -1, v - 6, v + 6].filter((u) => u >= 0 && u < 360),
  );
  assert.equal(new Solver(grid).solve([0], () => true), null);
});

test("several threads give the same answers as one", async (t) => {
  for (const threads of [2, 4]) {
    await t.test(`${threads} threads`, async () => {
      const pool = await SolverPool.create(usa.neighbours, threads);
      try {
        for (let start = 0; start < usa.codes.length; start++) {
          const route = await pool.solve(start);
          if (solve(usa, start)) assertRoute(usa, route, start);
          else assert.equal(route, null, usa.codes[start]);
        }
      } finally {
        await pool.close();
      }
    });
  }
});

test("several threads agree with brute force on random maps", async () => {
  const rnd = random(2);
  for (let trial = 0; trial < 30; trial++) {
    const map = randomMap(rnd);
    const pool = await SolverPool.create(map.neighbours, 3);
    try {
      const route = await pool.solve(0);
      assert.equal(route !== null, bruteForce(map.neighbours, 0), `trial ${trial}`);
      if (route) assertRoute(map, route, 0);
    } finally {
      await pool.close();
    }
  }
});
