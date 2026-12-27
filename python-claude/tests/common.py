import itertools
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MAP = os.path.join(ROOT, "states.json")


def check_route(test, graph, start, route):
    """Assert that ``route`` satisfies all four conditions of the task."""
    test.assertIsNotNone(route)
    test.assertEqual(route[0], start)
    test.assertEqual(sorted(route), sorted(graph))
    for here, there in zip(route, route[1:]):
        test.assertIn(there, graph[here], f"{here} does not border {there}")


def random_graph(rng, size, density):
    graph = {f"r{i}": [] for i in range(size)}
    for a, b in itertools.combinations(graph, 2):
        if rng.random() < density:
            graph[a].append(b)
            graph[b].append(a)
    return graph


def brute_force(graph, start):
    """Whether a route exists, by trying everything."""
    def walk(head, seen):
        if len(seen) == len(graph):
            return True
        return any(walk(n, seen | {n}) for n in graph[head] if n not in seen)
    return walk(start, {start})


def random_cases(count, seed):
    rng = random.Random(seed)
    for _ in range(count):
        graph = random_graph(rng, rng.randint(1, 9), rng.uniform(0.1, 0.8))
        yield graph, rng.choice(list(graph))
