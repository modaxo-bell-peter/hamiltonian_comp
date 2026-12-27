import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import type { RegionMap } from "../src/loader.js";

export const ROOT = fileURLToPath(new URL("../../", import.meta.url));
export const STATES = `${ROOT}states.json`;

export function graph(edges: string, extra: string[] = []): Map<string, string[]> {
  const map = new Map<string, string[]>(extra.map((code) => [code, []]));
  for (const edge of edges.split(" ").filter(Boolean)) {
    const [a, b] = edge.split("-");
    for (const [from, to] of [[a, b], [b, a]]) {
      if (!map.has(from)) map.set(from, []);
      map.get(from)!.push(to);
    }
  }
  return map;
}

export function assertRoute(
  map: RegionMap,
  route: string[] | null,
  start: string,
  regions: readonly string[] = [...map.keys()],
): void {
  assert.ok(route, `expected a route from ${start}`);
  assert.equal(route[0], start);
  assert.deepEqual([...route].sort(), [...regions].sort());
  for (let i = 1; i < route.length; i++) {
    assert.ok(map.get(route[i - 1])!.includes(route[i]), `${route[i - 1]}->${route[i]} is no border`);
  }
}
