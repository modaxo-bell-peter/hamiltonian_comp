"""Read and validate a states file."""

import json


class LoadError(Exception):
    """The states file cannot be read or does not describe a valid map."""


def _reject_duplicate_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise LoadError(f"duplicate key {key!r}")
        result[key] = value
    return result


def load_map(path):
    """Return the map in `path` as {code: frozenset of neighbouring codes}."""
    try:
        with open(path, encoding="utf-8") as file:
            data = json.load(file, object_pairs_hook=_reject_duplicate_keys)
    except (OSError, ValueError, RecursionError) as error:
        raise LoadError(f"cannot read {path}: {error}") from error

    states = data.get("states") if isinstance(data, dict) else None
    if not isinstance(states, dict):
        raise LoadError("expected an object with a 'states' object")

    graph = {}
    for code, region in states.items():
        if not isinstance(region, dict) or not isinstance(region.get("name"), str):
            raise LoadError(f"region {code!r} needs a string 'name'")
        borders = region.get("borders")
        if not isinstance(borders, list) or not all(isinstance(b, str) for b in borders):
            raise LoadError(f"region {code!r} needs a list of codes as 'borders'")
        for other in borders:
            if other == code:
                raise LoadError(f"region {code!r} borders itself")
            if other not in states:
                raise LoadError(f"region {code!r} borders unknown region {other!r}")
        graph[code] = frozenset(borders)

    for code, borders in graph.items():
        for other in borders:
            if code not in graph[other]:
                raise LoadError(f"border {code!r}-{other!r} is not mutual")
    return graph
