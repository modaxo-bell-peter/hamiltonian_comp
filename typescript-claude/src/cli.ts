/** Argument handling, timing and output. */
import { parseArgs } from "node:util";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { loadMap, MapError } from "./loader.js";
import { findRoute, QueryError } from "./finder.js";

const RUNS = 10;
// Compiled to dist/src/, so the project directory is two levels up.
const DEFAULT_FILE = fileURLToPath(new URL("../../states.json", import.meta.url));

export const USAGE = `Usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--file PATH]
  --start    region to start from (default: wdc)
  --regions  regions to visit (default: every region in the file)
  --file     map to read (default: states.json beside run.sh)`;

export function median(values: readonly number[]): number {
  const sorted = [...values].sort((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

/** Runs the program and returns its exit status. */
export function run(
  args: string[],
  out: (line: string) => void = console.log,
  err: (line: string) => void = console.error,
): number {
  try {
    const { values } = parseArgs({
      args,
      options: {
        start: { type: "string", default: "wdc" },
        regions: { type: "string" },
        file: { type: "string", default: DEFAULT_FILE },
        help: { type: "boolean", short: "h" },
      },
    });
    if (values.help) {
      out(USAGE);
      return 0;
    }

    const map = loadMap(values.file);
    const regions = values.regions
      ?.split(",")
      .map((code) => code.trim())
      .filter((code) => code !== "") ?? [...map.keys()];

    let route: string[] | null = null;
    const times: number[] = [];
    for (let i = 0; i < RUNS; i++) {
      const before = performance.now();
      route = findRoute(map, values.start, regions);
      times.push(performance.now() - before);
    }

    out(route ? route.join("->") : "No route exists");
    out(`Median time: ${median(times).toFixed(2)} ms`);
    return 0;
  } catch (error) {
    const usage = (error as NodeJS.ErrnoException).code?.startsWith("ERR_PARSE_ARGS");
    if (!usage && !(error instanceof MapError) && !(error instanceof QueryError)) throw error;
    err(`error: ${(error as Error).message}`);
    if (usage) err(USAGE);
    return usage ? 2 : 1;
  }
}
