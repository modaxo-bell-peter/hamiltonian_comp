/** Reads and validates a states.json file. Knows nothing about route finding. */
import { readFileSync } from "node:fs";

/** Region code -> codes of the regions that share a border with it. */
export type RegionMap = ReadonlyMap<string, readonly string[]>;

export class MapError extends Error {
  override name = "MapError";
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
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

  // A Map, so that codes such as "constructor" are not confused with Object members.
  const map = new Map<string, readonly string[]>();
  for (const [code, region] of Object.entries(data.states)) {
    if (!isObject(region)) throw new MapError(`region "${code}" is not an object`);
    if (typeof region.name !== "string") {
      throw new MapError(`region "${code}" has no "name" string`);
    }
    const borders = region.borders;
    if (!Array.isArray(borders) || !borders.every((b): b is string => typeof b === "string")) {
      throw new MapError(`region "${code}" has no "borders" list of codes`);
    }
    if (new Set(borders).size !== borders.length) {
      throw new MapError(`region "${code}" lists a border twice`);
    }
    map.set(code, borders);
  }

  for (const [code, borders] of map) {
    for (const other of borders) {
      if (other === code) throw new MapError(`region "${code}" borders itself`);
      const back = map.get(other);
      if (!back) throw new MapError(`region "${code}" borders unknown region "${other}"`);
      if (!back.includes(code)) {
        throw new MapError(`border is not mutual: "${code}" lists "${other}" but not the reverse`);
      }
    }
  }
  return map;
}

export function loadMap(path: string): RegionMap {
  let text: string;
  try {
    text = readFileSync(path, "utf8");
  } catch (error) {
    throw new MapError(`cannot read ${path}: ${(error as Error).message}`);
  }
  return parseMap(text);
}
