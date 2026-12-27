import unittest

from finder import Interrupted, build, find_route, search
from loader import load_map, restrict
from parallel import ParallelFinder, split
from tests.common import MAP, brute_force, check_route, random_cases

NORTH_EAST = ["me", "nh", "vt", "ma", "ri", "ct", "ny", "nj", "pa"]


class FinderTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.graph = load_map(MAP)

    def test_task(self):
        check_route(self, self.graph, "wdc", find_route(self.graph, "wdc"))

    def test_every_start(self):
        # Maine has one neighbour, so it can only be an end; some starts may
        # have no route, but every route found must be valid.
        found = 0
        for start in self.graph:
            route = find_route(self.graph, start)
            if route is not None:
                check_route(self, self.graph, start, route)
                found += 1
        self.assertGreater(found, 1)

    def test_subset_of_regions(self):
        graph = restrict(self.graph, NORTH_EAST)
        check_route(self, graph, "me", find_route(graph, "me"))

    def test_no_route(self):
        self.assertIsNone(find_route(restrict(self.graph, ["wdc", "me"]), "wdc"))
        # Two dead ends besides the start.
        graph = restrict(self.graph, ["ga", "fl", "sc", "nc", "me", "nh", "wdc"])
        self.assertIsNone(find_route(graph, "wdc"))

    def test_single_region(self):
        self.assertEqual(find_route({"a": ()}, "a"), ["a"])

    def test_long_chain_does_not_recurse(self):
        size = 1500
        graph = {i: tuple(j for j in (i - 1, i + 1) if 0 <= j < size) for i in range(size)}
        self.assertEqual(find_route(graph, 0), list(range(size)))

    def test_agrees_with_brute_force(self):
        for graph, start in random_cases(3000, seed=1):
            with self.subTest(graph=graph, start=start):
                route = find_route(graph, start)
                self.assertEqual(route is not None, brute_force(graph, start))
                if route is not None:
                    check_route(self, graph, start, route)

    def test_node_limit_and_stop(self):
        codes, adjacency = build(self.graph)
        head = codes.index("wdc")
        rest = ((1 << len(codes)) - 1) & ~(1 << head)
        with self.assertRaises(Interrupted):
            search(adjacency, head, rest, node_limit=3)


class ParallelTest(unittest.TestCase):
    """probe_nodes=0 forces the work out to the worker processes."""

    @classmethod
    def setUpClass(cls):
        cls.graph = load_map(MAP)
        cls.finder = ParallelFinder(3, probe_nodes=0)
        cls.finder.__enter__()

    @classmethod
    def tearDownClass(cls):
        cls.finder.__exit__(None, None, None)

    def test_repeated_searches(self):
        for start in ["wdc", "me", "wdc", "ca"]:
            route = self.finder.find_route(self.graph, start)
            self.assertEqual(route is None, find_route(self.graph, start) is None)
            if route is not None:
                check_route(self, self.graph, start, route)

    def test_agrees_with_brute_force(self):
        for graph, start in random_cases(100, seed=2):
            with self.subTest(graph=graph, start=start):
                route = self.finder.find_route(graph, start)
                self.assertEqual(route is not None, brute_force(graph, start))
                if route is not None:
                    check_route(self, graph, start, route)

    def test_split_of_impossible_search_is_empty(self):
        self.assertEqual(split([0, 0], 0, 0b10, 8), (None, []))
