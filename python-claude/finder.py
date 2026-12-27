"""Find a Hamiltonian path: a route visiting every region exactly once.

A set of regions is a Python integer with one bit per region, so set
operations are single arbitrary-precision integer instructions. The search is
an exhaustive depth-first search, so a None result is a proof that no route
exists. Three things keep it fast:

* pruning: the regions still to be visited, plus the current one, must have
  blocks (biconnected components) that form a chain starting at the current
  region, otherwise some region would have to be visited twice;
* ordering: try the neighbour with the fewest onward moves first (Warnsdorff);
* memoisation: a (current region, unvisited set) that failed is never retried.

The problem is NP-complete, so some large maps will still take a long time.
"""


def _bits(mask):
    """Yield the indices of the set bits of `mask`."""
    while mask:
        low = mask & -mask
        yield low.bit_length() - 1
        mask ^= low


def _can_complete(neighbours, current, unvisited):
    """Necessary condition for a path from `current` covering `unvisited`.

    Runs an iterative Tarjan block decomposition rooted at `current`.
    """
    root = 1 << current
    nodes = unvisited | root

    # Cheap test first: only the final region may be a dead end.
    dead_ends = 0
    for v in _bits(unvisited):
        if (neighbours[v] & nodes).bit_count() < 2:
            dead_ends += 1
            if dead_ends > 1:
                return False

    order = {current: 0}
    low = {current: 0}
    seen = root
    path = [current]                  # depth-first stack
    pending = [current]               # vertices not yet assigned to a block
    todo = {current: neighbours[current] & nodes}
    blocks = []
    cuts = 0
    while path:
        v = path[-1]
        remaining = todo[v]
        if remaining:
            bit = remaining & -remaining
            todo[v] = remaining ^ bit
            w = bit.bit_length() - 1
            if seen & bit:
                if order[w] < low[v]:
                    low[v] = order[w]
            else:
                seen |= bit
                order[w] = low[w] = len(order)
                todo[w] = neighbours[w] & nodes & ~(1 << v)
                path.append(w)
                pending.append(w)
            continue
        path.pop()
        if not path:
            break
        parent = path[-1]
        if low[v] < low[parent]:
            low[parent] = low[v]
        if low[v] >= order[parent]:   # `parent` separates the block under v
            block = 1 << parent
            while True:
                w = pending.pop()
                block |= 1 << w
                if w == v:
                    break
            blocks.append(block)
            # A second separation at one vertex means the blocks branch there.
            # The start may not separate anything, so it gets no allowance.
            if parent == current:
                if seen != nodes:
                    return False
            elif cuts >> parent & 1:
                return False
            else:
                cuts |= 1 << parent

    if seen != nodes:
        return False
    # A chain has at most two junctions per block; the start counts as one.
    ends = cuts | root
    return all((block & ends).bit_count() <= 2 for block in blocks)


def find_route(graph, start):
    """Return a route from `start` through every region of `graph`, or None.

    `graph` maps each region to its neighbours; borders must be mutual.
    Neighbours that are not keys of `graph` are ignored.
    """
    if start not in graph:
        raise ValueError(f"unknown start region {start!r}")
    codes = sorted(graph)
    index = {code: i for i, code in enumerate(codes)}
    neighbours = [
        sum(1 << index[other] for other in set(graph[code]) if other in index)
        for code in codes
    ]
    width = len(codes).bit_length()
    failed = set()

    def moves(current, unvisited):
        if not _can_complete(neighbours, current, unvisited):
            return []
        return sorted(
            _bits(neighbours[current] & unvisited),
            key=lambda v: (neighbours[v] & unvisited).bit_count(),
        )

    first = index[start]
    unvisited = (1 << len(codes)) - 1 ^ 1 << first
    route = [first]
    # An explicit stack, so that large maps do not hit the recursion limit.
    stack = [iter(moves(first, unvisited))]
    while unvisited:
        for v in stack[-1]:
            rest = unvisited ^ 1 << v
            if rest << width | v not in failed:
                route.append(v)
                unvisited = rest
                stack.append(iter(moves(v, rest)))
                break
        else:
            stack.pop()
            v = route.pop()
            if not route:
                return None
            failed.add(unvisited << width | v)
            unvisited |= 1 << v
    return [codes[v] for v in route]
