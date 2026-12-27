"""Command line entry point."""

import argparse
import statistics
import sys
import time
from pathlib import Path

from finder import find_route
from loader import LoadError, load_map

RUNS = 10


def main(argv=None):
    parser = argparse.ArgumentParser(
        prog="run.sh", description="Find a route visiting every region exactly once."
    )
    parser.add_argument("--start", default="wdc", help="start region (default: wdc)")
    parser.add_argument(
        "--regions",
        help="comma-separated codes of the regions to visit (default: all)",
    )
    parser.add_argument(
        "--states",
        default=Path(__file__).with_name("states.json"),
        help="map file (default: states.json beside the program)",
    )
    args = parser.parse_args(argv)

    try:
        graph = load_map(args.states)
    except LoadError as error:
        parser.error(str(error))

    if args.regions is not None:
        wanted = {code.strip() for code in args.regions.split(",") if code.strip()}
        unknown = sorted(wanted - graph.keys())
        if unknown:
            parser.error(f"unknown regions: {', '.join(unknown)}")
        graph = {code: graph[code] & wanted for code in wanted}
    if args.start not in graph:
        parser.error(f"start region {args.start!r} is not among the regions to visit")

    times = []
    for _ in range(RUNS):
        began = time.perf_counter_ns()
        route = find_route(graph, args.start)
        times.append(time.perf_counter_ns() - began)

    print("No route exists" if route is None else "->".join(route))
    print(f"Median time: {statistics.median(times) / 1e6:.2f} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main())
