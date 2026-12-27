/** Command line entry point. */
import { availableParallelism } from "node:os";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { loadMap, MapError, regionIndex, restrictMap } from "./loader.js";
import { SolverPool } from "./parallel.js";
import { Solver } from "./solver.js";

const RUNS = 10;
const USAGE = `usage: run.sh [options]
  --threads N      use up to N threads (default 1)
  --start CODE     region to start from (default wdc)
  --regions A,B,C  visit only these regions (default: all)
  --file PATH      map to read (default: states.json beside the program)`;

class UsageError extends Error {}

function options(args: string[]) {
  let values;
  try {
    ({ values } = parseArgs({
      args,
      options: {
        threads: { type: "string", default: "1" },
        start: { type: "string", default: "wdc" },
        regions: { type: "string" },
        file: { type: "string" },
        help: { type: "boolean", default: false },
      },
    }));
  } catch (error) {
    throw new UsageError((error as Error).message);
  }
  if (!/^[1-9]\d*$/.test(values.threads)) {
    throw new UsageError("--threads needs a positive whole number");
  }
  return {
    ...values,
    threads: Number(values.threads),
    // Compiled to build/src/, so the project directory is two levels up.
    file: values.file ?? fileURLToPath(new URL("../../states.json", import.meta.url)),
    regions: values.regions?.split(",").map((code) => code.trim()).filter(Boolean),
  };
}

function median(values: number[]): number {
  const sorted = [...values].sort((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

async function main(args: string[]): Promise<void> {
  const { threads, start, regions, file, help } = options(args);
  if (help) {
    console.log(USAGE);
    return;
  }

  const whole = loadMap(file);
  const map = regions ? restrictMap(whole, regions) : whole;
  if (regions && !map.codes.includes(start)) {
    throw new MapError(`start region "${start}" is not among --regions`);
  }
  const from = regionIndex(map, start);

  const workers = Math.min(threads, availableParallelism());
  // Threads are started once, before timing, like the rest of program start-up.
  const pool = workers > 1 ? await SolverPool.create(map.neighbours, workers) : undefined;

  let route: number[] | null = null;
  const times: number[] = [];
  try {
    for (let run = 0; run < RUNS; run++) {
      const began = performance.now();
      route = pool ? await pool.solve(from) : new Solver(map.neighbours).solve([from]);
      times.push(performance.now() - began);
    }
  } finally {
    await pool?.close();
  }

  console.log(route ? route.map((v) => map.codes[v]).join("->") : "No route exists");
  console.log(`Median time: ${median(times).toFixed(2)} ms`);
}

try {
  await main(process.argv.slice(2));
} catch (error) {
  if (error instanceof UsageError) console.error(`${error.message}\n${USAGE}`);
  else if (error instanceof MapError) console.error(error.message);
  else throw error;
  process.exitCode = 2;
}
