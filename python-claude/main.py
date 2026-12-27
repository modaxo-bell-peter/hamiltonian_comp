"""Print a route through every region, and how long it takes to find."""

import argparse
import contextlib
import os
import statistics
import sys
import time

from finder import find_route
from loader import MapError, load_map, restrict

RUNS = 10
DEFAULT_MAP = os.path.join(os.path.dirname(os.path.abspath(__file__)), "states.json")


def positive(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be at least 1")
    return value


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--threads", type=positive, default=1,
                        help="cores to use (default: 1)")
    parser.add_argument("--start", default="wdc",
                        help="code of the first region (default: wdc)")
    parser.add_argument("--regions",
                        help="comma-separated codes to visit (default: all in the map)")
    parser.add_argument("--map", default=DEFAULT_MAP,
                        help="map file (default: states.json beside this program)")
    return parser.parse_args(argv)


@contextlib.contextmanager
def route_finder(threads):
    """Yield a ``find_route(graph, start)`` function using ``threads`` cores."""
    if threads == 1:
        yield find_route
    else:
        from parallel import ParallelFinder
        with ParallelFinder(threads) as parallel:
            yield parallel.find_route


def main(argv=None):
    args = parse_args(argv)
    try:
        graph = load_map(args.map)
        if args.regions is not None:
            names = [name.strip() for name in args.regions.split(",")]
            graph = restrict(graph, [name for name in names if name])
        if args.start not in graph:
            raise MapError(f"start region {args.start!r} is not among the regions")
    except MapError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2

    times = []
    with route_finder(args.threads) as find:
        for _ in range(RUNS):
            begin = time.perf_counter()
            route = find(graph, args.start)
            times.append(time.perf_counter() - begin)

    print("No route exists" if route is None else "->".join(route))
    print(f"Median time: {statistics.median(times) * 1000:.2f} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main())
