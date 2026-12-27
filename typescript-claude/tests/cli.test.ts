import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { loadMap, regionIndex } from "../src/loader.js";
import { assertRoute, mapText, ROOT, STATES } from "./helpers.js";

/** Runs the built program from another directory, as a user might. */
function run(...args: string[]) {
  return spawnSync(process.execPath, [`${ROOT}build/src/main.js`, ...args], { encoding: "utf8", cwd: tmpdir() });
}

const TIME = /^Median time: \d+\.\d\d ms$/;

function outputLines(...args: string[]): string[] {
  const result = run(...args);
  assert.equal(result.status, 0, result.stderr);
  const lines = result.stdout.trimEnd().split("\n");
  assert.equal(lines.length, 2);
  assert.match(lines[1], TIME);
  return lines;
}

for (const args of [[], ["--threads", "1"], ["--threads", "4"], ["--threads=64"]]) {
  test(`prints a valid route with options [${args.join(" ")}]`, () => {
    const map = loadMap(STATES);
    const route = outputLines(...args)[0].split("->").map((code) => regionIndex(map, code));
    assertRoute(map, route, regionIndex(map, "wdc"));
  });
}

test("accepts a different start and list of regions", () => {
  assert.equal(outputLines("--start", "md", "--regions", "wdc,md,va")[0].split("->")[0], "md");
});

test("prints No route exists", () => {
  for (const threads of ["1", "4"]) {
    assert.equal(outputLines("--regions", "wdc,wa", "--threads", threads)[0], "No route exists");
  }
});

test("takes the map from the file, not from the program", () => {
  const directory = mkdtempSync(join(tmpdir(), "tour-"));
  try {
    const file = join(directory, "map.json");
    writeFileSync(file, mapText(["xx", "yy", "zz"], [["xx", "yy"], ["yy", "zz"]]));
    assert.equal(outputLines("--file", file, "--start", "zz")[0], "zz->yy->xx");
  } finally {
    rmSync(directory, { recursive: true });
  }
});

test("rejects bad arguments", () => {
  for (const args of [
    ["--threads", "0"],
    ["--threads", "two"],
    ["--threads"],
    ["--bogus"],
    ["--start", "zz"],
    ["--regions", "md,va"],
    ["--file", "/no/such/file"],
  ]) {
    const result = run(...args);
    assert.equal(result.status, 2, args.join(" "));
    assert.equal(result.stdout, "");
    assert.notEqual(result.stderr, "");
  }
});
