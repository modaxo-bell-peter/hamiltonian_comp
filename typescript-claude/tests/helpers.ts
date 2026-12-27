import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import { type RegionMap, parseMap } from "../src/loader.js";

export const ROOT = fileURLToPath(new URL("../../", import.meta.url));
export const STATES = `${ROOT}states.json`;

/** Checks the four conditions of the task, straight from the map. */
export function assertRoute(map: RegionMap, route: number[] | null, start: number): void {
  assert.ok(route, "expected a route");
  assert.equal(route[0], start);
  assert.equal(route.length, map.codes.length);
  assert.equal(new Set(route).size, map.codes.length);
  route.slice(1).forEach((v, i) => {
    assert.ok(map.neighbours[route[i]].includes(v), `${map.codes[route[i]]} does not border ${map.codes[v]}`);
  });
}

/** JSON text for a map given as a list of borders between two-letter codes. */
export function mapText(codes: string[], borders: [string, string][]): string {
  const states = Object.fromEntries(
    codes.map((code) => [
      code,
      { name: code, borders: borders.flatMap(([a, b]) => (a === code ? [b] : b === code ? [a] : [])) },
    ]),
  );
  return JSON.stringify({ states });
}

export function makeMap(codes: string[], borders: [string, string][]): RegionMap {
  return parseMap(mapText(codes, borders));
}
