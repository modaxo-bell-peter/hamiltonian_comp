import json
import os
import re
import subprocess
import tempfile
import unittest

from loader import load_map
from tests.common import MAP, ROOT, check_route

RUN = os.path.join(ROOT, "run.sh")


def run(*args):
    return subprocess.run([RUN, *args], capture_output=True, text=True, timeout=60,
                          cwd=tempfile.gettempdir())


class CliTest(unittest.TestCase):
    def assert_report(self, result):
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 2, result.stdout)
        self.assertRegex(lines[1], re.compile(r"^Median time: \d+\.\d\d ms$"))
        return lines[0]

    def test_threads(self):
        for args in [(), ("--threads", "1"), ("--threads", "4")]:
            with self.subTest(args=args):
                route = self.assert_report(run(*args)).split("->")
                check_route(self, load_map(MAP), "wdc", route)

    def test_start_and_regions(self):
        line = self.assert_report(run("--start", "va", "--regions", "wdc,md,va"))
        self.assertEqual(line, "va->wdc->md")

    def test_no_route(self):
        self.assertEqual(self.assert_report(run("--regions", "wdc,me")), "No route exists")

    def test_other_map(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "map.json")
            with open(path, "w") as handle:
                json.dump({"states": {"x": {"name": "X", "borders": ["y"]},
                                      "y": {"name": "Y", "borders": ["x"]}}}, handle)
            self.assertEqual(self.assert_report(run("--map", path, "--start", "y")), "y->x")

    def test_errors(self):
        for args in [("--threads", "0"), ("--start", "zz"), ("--regions", "md,va"),
                     ("--regions", "wdc,zz"), ("--map", "nowhere.json")]:
            with self.subTest(args=args):
                result = run(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
