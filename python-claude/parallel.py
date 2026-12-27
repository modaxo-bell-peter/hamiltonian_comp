"""Spread the search over several processes.

CPython's global interpreter lock stops threads from searching at the same time,
so each extra core is a separate process.  Sending work to another process costs
milliseconds, so the search first runs here for a limited number of positions;
only a search that outlasts that budget is split into subtrees for the workers.
"""

import multiprocessing
from concurrent.futures import ProcessPoolExecutor, as_completed

from finder import Interrupted, build, moves, search

PROBE_NODES = 2_000
TASKS_PER_WORKER = 16

_stop = None  # set in each worker: "somebody has found a route"


def _init_worker(stop):
    global _stop
    _stop = stop


def _ready(_):
    return None


def _solve(adjacency, prefix, unvisited):
    if _stop.is_set():
        return None
    try:
        tail = search(adjacency, prefix[-1], unvisited, should_stop=_stop.is_set)
    except Interrupted:
        return None
    return None if tail is None else prefix + tail


def split(adjacency, head, unvisited, wanted):
    """Cut the search tree into at least ``wanted`` subtrees, breadth first.

    Returns ``(route, None)`` if a complete route turns up on the way, otherwise
    ``(None, subtrees)``.  An empty list of subtrees means there is no route.
    """
    frontier = [([head], unvisited)]
    while frontier and len(frontier) < wanted:
        deeper = []
        for prefix, remaining in frontier:
            if not remaining:
                return prefix, None
            for nxt in moves(adjacency, prefix[-1], remaining):
                deeper.append((prefix + [nxt], remaining & ~(1 << nxt)))
        frontier = deeper
    return None, frontier


class ParallelFinder:
    """A pool of worker processes, started once and reused between searches."""

    def __init__(self, workers, probe_nodes=PROBE_NODES):
        self.workers = workers
        self.probe_nodes = probe_nodes

    def __enter__(self):
        context = multiprocessing.get_context()
        self._stop = context.Event()
        self._pool = ProcessPoolExecutor(
            self.workers, mp_context=context,
            initializer=_init_worker, initargs=(self._stop,))
        # Start the processes now so that their start-up is not part of a search.
        list(self._pool.map(_ready, range(self.workers)))
        return self

    def __exit__(self, *exc_info):
        self._stop.set()
        self._pool.shutdown(cancel_futures=True)

    def find_route(self, graph, start):
        """Like finder.find_route, though it may return a different valid route."""
        codes, adjacency = build(graph)
        head = codes.index(start)
        unvisited = ((1 << len(codes)) - 1) & ~(1 << head)
        try:
            tail = search(adjacency, head, unvisited, node_limit=self.probe_nodes)
            route = None if tail is None else [head, *tail]
        except Interrupted:
            route = self._fan_out(adjacency, head, unvisited)
        return None if route is None else [codes[i] for i in route]

    def _fan_out(self, adjacency, head, unvisited):
        route, subtrees = split(adjacency, head, unvisited,
                                self.workers * TASKS_PER_WORKER)
        if route is not None:
            return route
        self._stop.clear()
        futures = [self._pool.submit(_solve, adjacency, prefix, remaining)
                   for prefix, remaining in subtrees]
        # Wait for every task, even after success, so none runs into the next search.
        for future in as_completed(futures):
            result = future.result()
            if result is not None and route is None:
                route = result
                self._stop.set()
        return route
