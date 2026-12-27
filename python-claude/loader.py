"""Read and validate a map of regions from a JSON file."""

import json


class MapError(ValueError):
    """The map file, or a request made of it, is not usable."""


def _unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise MapError(f"duplicate key {key!r}")
        result[key] = value
    return result


def parse_map(text):
    """Return ``{code: (neighbour codes, ...)}`` for the JSON document ``text``."""
    try:
        document = json.loads(text, object_pairs_hook=_unique_keys)
    except json.JSONDecodeError as error:
        raise MapError(f"invalid JSON: {error}") from error
    except RecursionError as error:
        raise MapError("invalid JSON: nested too deeply") from error

    states = document.get("states") if isinstance(document, dict) else None
    if not isinstance(states, dict):
        raise MapError('expected an object with a "states" object')

    graph = {}
    for code, region in states.items():
        if not isinstance(region, dict):
            raise MapError(f"region {code!r} is not an object")
        if not isinstance(region.get("name"), str):
            raise MapError(f'region {code!r} needs a "name" string')
        borders = region.get("borders")
        if not isinstance(borders, list) or not all(isinstance(b, str) for b in borders):
            raise MapError(f'region {code!r} needs a "borders" list of codes')
        if len(set(borders)) != len(borders):
            raise MapError(f"region {code!r} lists a border twice")
        if code in borders:
            raise MapError(f"region {code!r} borders itself")
        graph[code] = tuple(borders)

    for code, borders in graph.items():
        for other in borders:
            if other not in graph:
                raise MapError(f"region {code!r} borders unknown region {other!r}")
            if code not in graph[other]:
                raise MapError(f"border {code!r}-{other!r} is not mutual")
    return graph


def restrict(graph, regions):
    """Return the part of ``graph`` made up of ``regions`` and the borders among them."""
    wanted = dict.fromkeys(regions)
    unknown = [code for code in wanted if code not in graph]
    if unknown:
        raise MapError(f"unknown region(s): {', '.join(map(repr, unknown))}")
    return {code: tuple(b for b in graph[code] if b in wanted) for code in wanted}


def load_map(path):
    """Read and validate the map stored at ``path``."""
    try:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
    except (OSError, UnicodeDecodeError) as error:
        raise MapError(f"cannot read {path}: {error}") from error
    return parse_map(text)
