"""Find a Hamiltonian path: a route from a start region through every region once.

A set of regions is held as the bits of a Python int, so set operations are
single interpreter instructions.  The search is a depth-first search with:

* block-cut tree pruning: the unvisited regions plus the current one must form
  a chain of biconnected blocks with the current region at one end, or no path
  can cover them all;
* the fewest-onward-moves-first (Warnsdorff) ordering;
* a memo of positions already known to be dead ends.
"""

MEMO_LIMIT = 1_000_000
STOP_CHECK_INTERVAL = 256


class Interrupted(Exception):
    """The search gave up before reaching an answer."""


def _bits(mask):
    while mask:
        low = mask & -mask
        yield low.bit_length() - 1
        mask ^= low


def build(graph):
    """Turn ``{code: neighbours}`` into a list of codes and a list of bit masks."""
    codes = list(graph)
    index = {code: i for i, code in enumerate(codes)}
    adjacency = [sum(1 << index[other] for other in graph[code]) for code in codes]
    return codes, adjacency


def moves(adjacency, head, unvisited):
    """Return the regions worth visiting after ``head``, best first.

    An empty list means the position is a dead end.  ``unvisited`` must not be
    empty and must not contain ``head``.

    This is Tarjan's biconnected components algorithm, rooted at ``head``,
    stopping as soon as the blocks can no longer form a chain.
    """
    alive = unvisited | (1 << head)
    size = len(adjacency)
    order = [0] * size  # discovery number, 0 while undiscovered
    low = [0] * size
    order[head] = low[head] = count = 1
    path = [head]  # the depth-first search stack
    pending = [adjacency[head] & alive]  # neighbours still to examine
    members = [head]  # vertices not yet assigned to a block
    cut = 0  # vertices already known to separate one block from another
    root_block = 0
    blocks = []

    while path:
        vertex = path[-1]
        rest = pending[-1]
        if rest:
            bit = rest & -rest
            pending[-1] = rest ^ bit
            other = bit.bit_length() - 1
            if not order[other]:
                count += 1
                order[other] = low[other] = count
                path.append(other)
                pending.append(adjacency[other] & alive & ~(1 << vertex))
                members.append(other)
            elif order[other] < low[vertex]:
                low[vertex] = order[other]
            continue

        path.pop()
        pending.pop()
        if not path:
            break
        parent = path[-1]
        if low[vertex] < low[parent]:
            low[parent] = low[vertex]
        if low[vertex] < order[parent]:
            continue

        # ``parent`` closes off a block containing ``vertex``.
        block = 1 << parent
        while True:
            member = members.pop()
            block |= 1 << member
            if member == vertex:
                break
        if parent == head:
            if root_block:
                return []  # head separates two parts: only one can be visited
            root_block = block
        else:
            if cut >> parent & 1:
                return []  # parent splits the map into three or more parts
            cut |= 1 << parent
        blocks.append(block)

    if count != alive.bit_count():
        return []  # some region cannot be reached

    # A chain has at most two junctions per block; head counts as one.
    junctions = cut | (1 << head)
    for block in blocks:
        if (block & junctions).bit_count() > 2:
            return []

    candidates = adjacency[head] & root_block & unvisited
    # The whole of head's block must be covered before leaving it for good.
    if root_block.bit_count() > 2:
        candidates &= ~cut

    return sorted(_bits(candidates), key=lambda v: (adjacency[v] & unvisited).bit_count())


def search(adjacency, head, unvisited, node_limit=None, should_stop=None):
    """Extend a route ending at ``head`` through all of ``unvisited``.

    Returns the list of further region numbers, or None if there is no way.
    Raises Interrupted after ``node_limit`` positions, or when ``should_stop()``
    becomes true.
    """
    if not unvisited:
        return []
    dead = set()
    route = []
    # An explicit stack, so that large maps cannot exhaust Python's recursion limit.
    stack = [(head, unvisited, iter(moves(adjacency, head, unvisited)))]
    nodes = 1
    while stack:
        head, unvisited, options = stack[-1]
        for nxt in options:
            rest = unvisited & ~(1 << nxt)
            if not rest:
                route.append(nxt)
                return route
            if (nxt, rest) in dead:
                continue
            nodes += 1
            if node_limit is not None and nodes > node_limit:
                raise Interrupted
            if should_stop and not nodes % STOP_CHECK_INTERVAL and should_stop():
                raise Interrupted
            route.append(nxt)
            stack.append((nxt, rest, iter(moves(adjacency, nxt, rest))))
            break
        else:
            stack.pop()
            if route:
                route.pop()
            if len(dead) < MEMO_LIMIT:
                dead.add((head, unvisited))
    return None


def find_route(graph, start):
    """Return a route as a list of codes, or None if no route exists."""
    codes, adjacency = build(graph)
    head = codes.index(start)
    unvisited = ((1 << len(codes)) - 1) & ~(1 << head)
    tail = search(adjacency, head, unvisited)
    return None if tail is None else [codes[i] for i in [head, *tail]]
