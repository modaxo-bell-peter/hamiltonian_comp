/** Reads and validates a map of regions from a JSON file such as states.json. */
import { readFileSync } from "node:fs";

/** A validated map. Regions are numbered 0..n-1; all arrays are indexed by that number. */
export interface RegionMap {
  codes: string[];
  names: string[];
  neighbours: number[][];
}

/** Raised for any problem with the input data or with a request about it. */
export class MapError extends Error {
  override name = "MapError";
}

const CODE_PATTERN = /^[a-z]{2,3}$/;

export function loadMap(path: string): RegionMap {
  let text: string;
  try {
    text = readFileSync(path, "utf8");
  } catch (error) {
    throw new MapError(`cannot read ${path}: ${(error as Error).message}`);
  }
  return parseMap(text);
}

export function parseMap(text: string): RegionMap {
  let data: unknown;
  try {
    data = JSON.parse(text);
  } catch (error) {
    throw new MapError(`invalid JSON: ${(error as Error).message}`);
  }
  if (!isObject(data) || !isObject(data.states)) {
    throw new MapError('expected an object with a "states" object');
  }

  const entries = Object.entries(data.states);
  const codes = entries.map(([code]) => code);
  const index = new Map(codes.map((code, i) => [code, i]));
  const names: string[] = [];
  const neighbours: number[][] = [];

  for (const [code, region] of entries) {
    if (!CODE_PATTERN.test(code)) {
      throw new MapError(`region code "${code}" is not two or three lower-case letters`);
    }
    if (!isObject(region) || typeof region.name !== "string" || !Array.isArray(region.borders)) {
      throw new MapError(`region "${code}" needs a string "name" and an array "borders"`);
    }
    const borders = region.borders.map((other: unknown) => {
      const i = typeof other === "string" ? index.get(other) : undefined;
      if (i === undefined) {
        throw new MapError(`region "${code}" borders unknown region ${JSON.stringify(other)}`);
      }
      if (other === code) throw new MapError(`region "${code}" borders itself`);
      return i;
    });
    if (new Set(borders).size !== borders.length) {
      throw new MapError(`region "${code}" lists a border twice`);
    }
    names.push(region.name);
    neighbours.push(borders);
  }

  neighbours.forEach((borders, a) => {
    for (const b of borders) {
      if (!neighbours[b].includes(a)) {
        throw new MapError(`border "${codes[a]}" -> "${codes[b]}" is not mutual`);
      }
    }
  });
  return { codes, names, neighbours };
}

/** The number of the region with the given code. */
export function regionIndex(map: RegionMap, code: string): number {
  const i = map.codes.indexOf(code);
  if (i < 0) throw new MapError(`unknown region "${code}"`);
  return i;
}

/** The part of the map made up of the listed regions and the borders among them. */
export function restrictMap(map: RegionMap, wanted: string[]): RegionMap {
  const kept = [...new Set(wanted.map((code) => regionIndex(map, code)))];
  const renumbered = new Map(kept.map((old, i) => [old, i]));
  return {
    codes: kept.map((i) => map.codes[i]),
    names: kept.map((i) => map.names[i]),
    neighbours: kept.map((i) => map.neighbours[i].flatMap((j) => renumbered.get(j) ?? [])),
  };
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
