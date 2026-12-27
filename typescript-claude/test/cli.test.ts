import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { median, run } from "../src/cli.js";
import { loadMap } from "../src/loader.js";
import { assertRoute, ROOT, STATES } from "./support.js";

function capture(...args: string[]) {
  const out: string[] = [];
  const err: string[] = [];
  const status = run(args, (line) => out.push(line), (line) => err.push(line));
  return { status, out, err };
}

const TIME = /^Median time: \d+\.\d\d ms$/;

test("median of odd and even counts", () => {
  assert.equal(median([3, 1, 2]), 2);
  assert.equal(median([10, 1, 3, 2]), 2.5);
});

test("prints the route and then the median time", () => {
  const { status, out } = capture();
  assert.equal(status, 0);
  assert.equal(out.length, 2);
  assertRoute(loadMap(STATES), out[0].split("->"), "wdc");
  assert.match(out[1], TIME);
});

test("accepts a start region and a list of regions", () => {
  const { out } = capture("--start", "pa", "--regions", "wdc, md,pa");
  assert.equal(out[0], "pa->md->wdc");
});

test("says when no route exists", () => {
  const { status, out } = capture("--start", "ny");
  assert.equal(status, 0);
  assert.equal(out[0], "No route exists");
  assert.match(out[1], TIME);
});

test("reads whichever file it is given", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tour-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const file = join(dir, "map.json");
  writeFileSync(file, JSON.stringify({ states: {
    wdc: { name: "A", borders: ["q"] },
    q: { name: "B", borders: ["wdc"] },
  } }));
  assert.equal(capture("--file", file).out[0], "wdc->q");
});

test("fails cleanly on bad arguments", () => {
  for (const [args, status] of [
    [["--start", "zz"], 1],
    [["--regions", "md,va"], 1],
    [["--file", "/no/such/file"], 1],
    [["--bogus"], 2],
  ] as const) {
    const result = capture(...args);
    assert.equal(result.status, status, args.join(" "));
    assert.equal(result.out.length, 0);
    assert.match(result.err[0], /^error: /);
  }
});

test("the built program runs from any directory", () => {
  const output = execFileSync(process.execPath, [`${ROOT}dist/src/main.js`], {
    cwd: tmpdir(),
    encoding: "utf8",
  });
  const lines = output.trimEnd().split("\n");
  assert.match(lines[0], /^wdc->/);
  assert.match(lines.at(-1)!, TIME);
});
