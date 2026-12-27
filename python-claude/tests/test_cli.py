import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.support import ROOT, STATES

from loader import load_map


class CommandLine(unittest.TestCase):
    def run_program(self, *args, cwd=ROOT):
        return subprocess.run(
            [ROOT / "run.sh", *args], cwd=cwd, capture_output=True, text=True, timeout=60
        )

    def output(self, *args, **kwargs):
        result = self.run_program(*args, **kwargs)
        self.assertEqual(result.returncode, 0, result.stderr)
        route, timing = result.stdout.splitlines()
        self.assertRegex(timing, r"^Median time: \d+\.\d\d ms$")
        return route

    def test_default_run_from_another_directory(self):
        with tempfile.TemporaryDirectory() as directory:
            route = self.output(cwd=directory).split("->")
        graph = load_map(STATES)
        self.assertEqual(route[0], "wdc")
        self.assertCountEqual(route, graph)
        for a, b in zip(route, route[1:]):
            self.assertIn(b, graph[a])

    def test_start_and_regions(self):
        self.assertEqual(
            self.output("--start", "me", "--regions", "me,nh,vt"), "me->nh->vt"
        )

    def test_no_route(self):
        self.assertEqual(self.output("--regions", "wdc,me"), "No route exists")

    def test_other_map_file(self):
        states = {
            "a": {"name": "A", "borders": ["b"]},
            "b": {"name": "B", "borders": ["a"]},
        }
        with tempfile.TemporaryDirectory() as directory:
            Path(directory, "map.json").write_text(json.dumps({"states": states}))
            route = self.output("--states", "map.json", "--start", "b", cwd=directory)
        self.assertEqual(route, "b->a")

    def test_errors(self):
        for args in (
            ["--start", "xx"],
            ["--regions", "wdc,xx"],
            ["--regions", "md,va"],
            ["--states", "no-such-file.json"],
        ):
            with self.subTest(args=args):
                result = self.run_program(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
                self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
