/**
 * Hamiltonian path search: depth-first backtracking with
 *  - Warnsdorff ordering (try the most constrained neighbour first),
 *  - block-cut-tree pruning (abandon a partial route as soon as the unvisited
 *    regions can no longer be strung on one path),
 *  - memoisation of states already proved to be dead ends.
 *
 * Everything on the hot path lives in preallocated typed arrays, which V8
 * compiles to tight integer code without garbage collection.
 */
import type { RegionMap } from "./loader.js";

export class QueryError extends Error {
  override name = "QueryError";
}

/**
 * Returns a route from `start` visiting every region of `regions` exactly once,
 * using only borders between those regions, or null if there is none.
 */
export function findRoute(
  map: RegionMap,
  start: string,
  regions: Iterable<string> = map.keys(),
): string[] | null {
  const codes = [...new Set(regions)];
  const index = new Map(codes.map((code, i) => [code, i]));
  for (const code of codes) {
    if (!map.has(code)) throw new QueryError(`unknown region "${code}"`);
  }
  const first = index.get(start);
  if (first === undefined) {
    throw new QueryError(`start region "${start}" is not among the regions to visit`);
  }

  const n = codes.length;
  const adjacent = codes.map((code) =>
    Int32Array.from(
      map.get(code)!.flatMap((other) => index.get(other) ?? []),
    ),
  );

  const route = search(adjacent, first, n);
  return route && Array.from(route, (i) => codes[i]);
}

function search(adjacent: Int32Array[], first: number, n: number): Int32Array | null {
  const visited = new Uint8Array(n);
  const visitedBits = new Uint16Array(Math.ceil(n / 16)); // same set, for memo keys
  const route = new Int32Array(n);
  const dead = new Set<string>();

  // Scratch space for Tarjan's biconnected components algorithm.
  const order = new Int32Array(n); // discovery time, 0 = not yet seen
  const low = new Int32Array(n);
  const stack = new Int32Array(n);
  const isCut = new Uint8Array(n);
  let time = 0;
  let top = 0;
  let root = 0;

  /**
   * Explores the graph of unvisited regions plus `root`. Returns false if its
   * blocks do not form a single chain with `root` in an end block, which every
   * Hamiltonian path starting at `root` requires.
   */
  function chain(v: number): boolean {
    order[v] = low[v] = ++time;
    stack[top++] = v;
    isCut[v] = 0;
    let children = 0;
    for (const w of adjacent[v]) {
      if (visited[w] && w !== root) continue;
      if (order[w]) {
        if (order[w] < low[v]) low[v] = order[w];
        continue;
      }
      children++;
      if (!chain(w)) return false;
      if (low[w] < low[v]) low[v] = low[w];
      if (low[w] < order[v]) continue;

      // v separates w's block from the rest.
      if (v === root) {
        if (children > 1) return false; // the route could never get back
      } else {
        if (isCut[v]) return false; // v splits the graph three ways
        isCut[v] = 1;
      }
      let cuts = v === root ? 0 : 1;
      let u: number;
      do {
        u = stack[--top];
        cuts += isCut[u];
      } while (u !== w);
      // A block in the middle of the chain has two cut regions; the root's has one.
      if (cuts > (v === root ? 1 : 2)) return false;
    }
    return true;
  }

  function feasible(current: number, remaining: number): boolean {
    order.fill(0);
    time = top = 0;
    root = current;
    return chain(current) && time === remaining + 1;
  }

  function freeNeighbours(v: number): number {
    let count = 0;
    for (const w of adjacent[v]) count += visited[w] ^ 1;
    return count;
  }

  function extend(current: number, length: number): boolean {
    route[length - 1] = current;
    if (length === n) return true;
    if (!feasible(current, n - length)) return false;

    const key = String.fromCharCode(current, ...visitedBits);
    if (dead.has(key)) return false;

    const next: number[] = [];
    const rank: number[] = [];
    for (const w of adjacent[current]) {
      if (visited[w]) continue;
      const free = freeNeighbours(w);
      let i = next.length;
      while (i > 0 && rank[i - 1] > free) i--;
      next.splice(i, 0, w);
      rank.splice(i, 0, free);
    }

    for (const w of next) {
      visit(w);
      if (extend(w, length + 1)) return true;
      visit(w); // toggles back
    }
    dead.add(key);
    return false;
  }

  function visit(v: number): void {
    visited[v] ^= 1;
    visitedBits[v >> 4] ^= 1 << (v & 15);
  }

  visit(first);
  return extend(first, 1) ? route : null;
}
