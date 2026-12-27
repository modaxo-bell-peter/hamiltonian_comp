import json
import unittest

from loader import MapError, load_map, parse_map, restrict
from tests.common import MAP


def document(**borders):
    return json.dumps({"states": {
        code: {"name": code.upper(), "borders": others} for code, others in borders.items()}})


class LoaderTest(unittest.TestCase):
    def test_supplied_map(self):
        graph = load_map(MAP)
        self.assertEqual(len(graph), 49)
        self.assertEqual(set(graph["wdc"]), {"md", "va"})

    def test_rejects_bad_documents(self):
        bad = [
            "", "[", "[]", "{}", '{"states": []}', '{"states": {"a": 1}}',
            '{"states": {"a": {"borders": []}}}',
            '{"states": {"a": {"name": "A", "borders": "b"}}}',
            '{"states": {"a": {"name": "A", "borders": [1]}}}',
            '{"states": {"a": {"name": "A", "borders": []}, "a": {"name": "A", "borders": []}}}',
            document(a=["a"]), document(a=["z"]),
            document(a=["b"], b=[]), document(a=["b", "b"], b=["a"]),
            "[" * 100_000,
        ]
        for text in bad:
            with self.subTest(text=text[:80]), self.assertRaises(MapError):
                parse_map(text)

    def test_missing_file(self):
        with self.assertRaises(MapError):
            load_map(MAP + ".missing")

    def test_restrict(self):
        graph = parse_map(document(a=["b"], b=["a", "c"], c=["b"]))
        self.assertEqual(restrict(graph, ["a", "b", "a"]), {"a": ("b",), "b": ("a",)})
        with self.assertRaises(MapError):
            restrict(graph, ["a", "z"])
