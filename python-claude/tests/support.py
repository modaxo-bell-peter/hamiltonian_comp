import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATES = ROOT / "states.json"
sys.path.insert(0, str(ROOT))


def make_graph(edges, nodes=()):
    graph = {node: set() for node in nodes}
    for a, b in edges:
        graph.setdefault(a, set()).add(b)
        graph.setdefault(b, set()).add(a)
    return graph
