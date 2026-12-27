/**
 * Depth-first search for a Hamiltonian path, with strong pruning.
 *
 * All state lives in typed arrays allocated once, so that V8 can compile the
 * search to tight integer code with no garbage collection while it runs.
 *
 * Pruning: the unvisited regions plus the current one (the "head") must still be
 * coverable by one path starting at the head. Such a path passes through the
 * biconnected blocks of that graph one after another, so the blocks must form a
 * chain with the head at one end of it. One linear pass of Tarjan's algorithm
 * checks this, and also catches disconnected regions and multiple dead ends.
 */
export class Solver {
  readonly size: number;

  /** Neighbours of v are targets[offsets[v] .. offsets[v + 1]). */
  private readonly offsets: Int32Array;
  private readonly targets: Int32Array;

  private readonly visited: Uint8Array;
  private readonly path: Int32Array;
  /** Number of unvisited neighbours of each region. */
  private readonly free: Int32Array;
  /** Candidate moves; each depth of the search owns a slice. */
  private readonly moves: Int32Array;
  private readonly width: number;
  private length = 0;

  // Scratch space for Tarjan's algorithm.
  private readonly order: Int32Array;
  private readonly low: Int32Array;
  private readonly cursor: Int32Array;
  private readonly stack: Int32Array;
  private readonly hasBlock: Uint8Array;

  private shouldAbort: (() => boolean) | undefined;
  private steps = 0;
  private aborted = false;

  constructor(neighbours: number[][]) {
    const n = neighbours.length;
    this.size = n;
    this.offsets = new Int32Array(n + 1);
    for (let v = 0; v < n; v++) this.offsets[v + 1] = this.offsets[v] + neighbours[v].length;
    this.targets = Int32Array.from(neighbours.flat());
    this.width = neighbours.reduce((max, list) => Math.max(max, list.length), 0);
    this.visited = new Uint8Array(n);
    this.path = new Int32Array(n);
    this.free = new Int32Array(n);
    this.moves = new Int32Array(n * this.width);
    this.order = new Int32Array(n);
    this.low = new Int32Array(n);
    this.cursor = new Int32Array(n);
    this.stack = new Int32Array(n);
    this.hasBlock = new Uint8Array(n);
  }

  /**
   * Finds a route visiting every region once which begins with `prefix` (a
   * valid partial route, usually just the start region). Returns null if there
   * is none, or if `shouldAbort` asked the search to give up.
   */
  solve(prefix: readonly number[], shouldAbort?: () => boolean): number[] | null {
    this.load(prefix);
    this.shouldAbort = shouldAbort;
    this.steps = 0;
    this.aborted = false;
    const head = prefix[prefix.length - 1];
    return this.viable(head) && this.search(head) ? Array.from(this.path) : null;
  }

  /** The one-step extensions of `prefix` that are not provably dead, best first. */
  extensions(prefix: readonly number[]): number[][] {
    this.load(prefix);
    const count = this.collectMoves(prefix[prefix.length - 1]);
    const base = (this.length - 1) * this.width;
    const result: number[][] = [];
    for (const next of this.moves.slice(base, base + count)) {
      this.visit(next);
      if (this.viable(next)) result.push([...prefix, next]);
      this.unvisit(next);
    }
    return result;
  }

  private load(prefix: readonly number[]): void {
    this.visited.fill(0);
    this.length = 0;
    for (let v = 0; v < this.size; v++) this.free[v] = this.offsets[v + 1] - this.offsets[v];
    for (const v of prefix) this.visit(v);
  }

  private visit(v: number): void {
    this.visited[v] = 1;
    this.path[this.length++] = v;
    for (let e = this.offsets[v]; e < this.offsets[v + 1]; e++) this.free[this.targets[e]]--;
  }

  private unvisit(v: number): void {
    this.visited[v] = 0;
    this.length--;
    for (let e = this.offsets[v]; e < this.offsets[v + 1]; e++) this.free[this.targets[e]]++;
  }

  private search(head: number): boolean {
    if (this.length === this.size) return true;
    if (this.shouldAbort && (++this.steps & 255) === 0 && this.shouldAbort()) this.aborted = true;

    const base = (this.length - 1) * this.width;
    const count = this.collectMoves(head);
    for (let i = 0; i < count && !this.aborted; i++) {
      const next = this.moves[base + i];
      this.visit(next);
      if (this.viable(next) && this.search(next)) return true;
      this.unvisit(next);
    }
    return false;
  }

  /**
   * Writes the unvisited neighbours of `head` into this depth's slice of
   * `moves`, those with fewest onward choices first (Warnsdorff's rule).
   */
  private collectMoves(head: number): number {
    const { moves, free, targets } = this;
    const base = (this.length - 1) * this.width;
    let count = 0;
    for (let e = this.offsets[head]; e < this.offsets[head + 1]; e++) {
      const v = targets[e];
      if (this.visited[v]) continue;
      let i = base + count++;
      while (i > base && free[moves[i - 1]] > free[v]) {
        moves[i] = moves[i - 1];
        i--;
      }
      moves[i] = v;
    }
    return count;
  }

  /** Whether the blocks of (unvisited regions + head) form a chain starting at head. */
  private viable(head: number): boolean {
    const remaining = this.size - this.length;
    if (remaining === 0) return true;

    const { offsets, targets, visited, order, low, cursor, stack, hasBlock } = this;
    order.fill(0);
    let time = 1;
    let top = 0;
    let headChildren = 0;
    let endBlocks = 0;
    stack[0] = head;
    order[head] = low[head] = 1;
    cursor[head] = offsets[head];
    hasBlock[head] = 0;

    while (top >= 0) {
      const v = stack[top];
      if (cursor[v] < offsets[v + 1]) {
        const w = targets[cursor[v]++];
        if (w !== head && visited[w]) continue;
        if (order[w] === 0) {
          order[w] = low[w] = ++time;
          cursor[w] = offsets[w];
          hasBlock[w] = 0;
          stack[++top] = w;
        } else if (order[w] < low[v]) {
          low[v] = order[w];
        }
        continue;
      }

      // All of v's edges are done: report back to its parent.
      if (--top < 0) break;
      const parent = stack[top];
      if (low[v] < low[parent]) low[parent] = low[v];
      if (low[v] >= order[parent]) {
        // parent and part of v's subtree make up a complete block.
        if (parent === head && ++headChildren > 1) return false;
        // A block with no other block below it is a far end of the chain.
        if (!hasBlock[v] && ++endBlocks > 1) return false;
        hasBlock[parent] = 1;
      } else {
        hasBlock[parent] |= hasBlock[v];
      }
    }
    return time === remaining + 1;
  }
}
