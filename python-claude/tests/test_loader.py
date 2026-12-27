import json
import tempfile
import unittest
from pathlib import Path

from tests.support import STATES

from loader import LoadError, load_map


def region(*borders):
    return {"name": "Somewhere", "borders": list(borders)}


class Loader(unittest.TestCase):
    def load_text(self, text):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory, "map.json")
            path.write_text(text, encoding="utf-8")
            return load_map(path)

    def test_supplied_file(self):
        graph = load_map(STATES)
        self.assertEqual(graph["wdc"], {"md", "va"})

    def test_valid_map(self):
        text = json.dumps({"states": {"a": region("b"), "b": region("a")}})
        self.assertEqual(self.load_text(text), {"a": {"b"}, "b": {"a"}})

    def test_missing_file(self):
        with self.assertRaises(LoadError):
            load_map(STATES.with_name("no-such-file.json"))

    def test_invalid_maps(self):
        cases = {
            "not JSON": "{",
            "not an object": "[]",
            "no states": "{}",
            "region not an object": '{"states": {"a": 1}}',
            "no name": '{"states": {"a": {"borders": []}}}',
            "no borders": '{"states": {"a": {"name": "A"}}}',
            "border not a string": json.dumps({"states": {"a": region(1)}}),
            "unknown border": json.dumps({"states": {"a": region("b")}}),
            "own border": json.dumps({"states": {"a": region("a")}}),
            "one-way border": json.dumps({"states": {"a": region("b"), "b": region()}}),
            "duplicate region": '{"states": {"a": {"name": "A", "borders": []},'
                                ' "a": {"name": "A", "borders": []}}}',
        }
        for label, text in cases.items():
            with self.subTest(label), self.assertRaises(LoadError):
                self.load_text(text)


if __name__ == "__main__":
    unittest.main()
