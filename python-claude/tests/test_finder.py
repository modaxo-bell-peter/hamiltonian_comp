import itertools
import random
import unittest

from tests.support import STATES, make_graph

from finder import find_route
from loader import load_map


def brute_force_exists(graph, start):
    others = [node for node in graph if node != start]
    return any(
        all(b in graph[a] for a, b in zip((start, *order), order))
        for order in itertools.permutations(others)
    )


class RouteAssertions(unittest.TestCase):
    def assert_valid(self, graph, start, route):
        self.assertIsNotNone(route)
        self.assertEqual(route[0], start)
        self.assertCountEqual(route, graph)  # every region exactly once
        for a, b in zip(route, route[1:]):
            self.assertIn(b, graph[a])


class SmallMaps(RouteAssertions):
    def test_single_region(self):
        self.assertEqual(find_route({"a": set()}, "a"), ["a"])

    def test_line(self):
        graph = make_graph([("a", "b"), ("b", "c")])
        self.assertEqual(find_route(graph, "a"), ["a", "b", "c"])
        self.assertIsNone(find_route(graph, "b"))

    def test_disconnected(self):
        self.assertIsNone(find_route(make_graph([("a", "b")], ["c"]), "a"))

    def test_star(self):
        graph = make_graph([("hub", leaf) for leaf in "abc"])
        self.assertIsNone(find_route(graph, "a"))

    def test_neighbours_outside_the_map_are_ignored(self):
        graph = {"a": {"b", "zz"}, "b": {"a"}}
        self.assertEqual(find_route(graph, "a"), ["a", "b"])

    def test_unknown_start(self):
        with self.assertRaises(ValueError):
            find_route({"a": set()}, "b")

    def test_agrees_with_brute_force_on_random_maps(self):
        # Guards the pruning and memoisation against rejecting real routes.
        rng = random.Random(2024)
        for trial in range(1500):
            nodes = [f"n{i}" for i in range(rng.randint(2, 8))]
            density = rng.uniform(0.15, 0.8)
            graph = make_graph(
                [e for e in itertools.combinations(nodes, 2) if rng.random() < density],
                nodes,
            )
            start = rng.choice(nodes)
            with self.subTest(trial=trial, graph=graph, start=start):
                route = find_route(graph, start)
                if brute_force_exists(graph, start):
                    self.assert_valid(graph, start, route)
                else:
                    self.assertIsNone(route)

    def test_long_line_does_not_hit_the_recursion_limit(self):
        nodes = [f"n{i:04}" for i in range(1500)]
        graph = make_graph(zip(nodes, nodes[1:]))
        self.assertEqual(find_route(graph, nodes[0]), nodes)


class UnitedStates(RouteAssertions):
    @classmethod
    def setUpClass(cls):
        cls.graph = load_map(STATES)

    def test_route_from_district_of_columbia(self):
        self.assertEqual(len(self.graph), 49)
        self.assert_valid(self.graph, "wdc", find_route(self.graph, "wdc"))

    def test_every_start_region(self):
        for start in self.graph:
            with self.subTest(start=start):
                route = find_route(self.graph, start)
                if route is not None:
                    self.assert_valid(self.graph, start, route)

    def test_maine_is_a_dead_end(self):
        # Maine borders only New Hampshire, so other routes must finish there.
        self.assertEqual(find_route(self.graph, "wdc")[-1], "me")

    def test_region_subset(self):
        wanted = {"wdc", "md", "va", "wv", "pa", "de", "nj", "ny"}
        subset = {code: self.graph[code] & wanted for code in wanted}
        self.assert_valid(subset, "wdc", find_route(subset, "wdc"))

    def test_subset_without_a_route(self):
        subset = {code: self.graph[code] for code in ("wdc", "md", "me")}
        self.assertIsNone(find_route(subset, "wdc"))


if __name__ == "__main__":
    unittest.main()
