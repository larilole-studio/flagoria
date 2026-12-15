#!/usr/bin/env python3
"""Offline CLI fixtures. Run with python3 tools/cap_output_test.py."""

import subprocess
import sys
import unittest
from pathlib import Path


WRAPPER = Path(__file__).with_name("cap_output.py")
FLOOD = "for line in range(2000): print(f'fixture line {line:04d}')"
DIAGNOSTIC = "fixture diagnostic from stderr"


def run_fixture(script: str, *prefix: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(WRAPPER), *prefix, sys.executable, "-u", "-c", script],
        capture_output=True,
        text=True,
        timeout=10,
    )


class CapOutputTest(unittest.TestCase):
    def test_success_keeps_only_the_tail_through_env(self):
        result = run_fixture(
            FLOOD, "env", "-u", "GH_TOKEN", "-u", "GITHUB_TOKEN", "-u", "XDG_CONFIG_HOME"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 21)
        self.assertEqual(lines[0], "[cap_output: showing last 20 of 2000 lines]")
        self.assertEqual(lines[1], "fixture line 1980")
        self.assertEqual(lines[-1], "fixture line 1999")
        self.assertNotIn("fixture line 0000", lines)

    def test_failure_replays_the_entire_log_and_exit_code(self):
        result = run_fixture(
            f"import sys\nprint({DIAGNOSTIC!r}, file=sys.stderr)\n{FLOOD}\n"
            "raise SystemExit(3)"
        )
        self.assertEqual(result.returncode, 3, result.stderr)
        expected = [DIAGNOSTIC, *(f"fixture line {line:04d}" for line in range(2000))]
        self.assertEqual(result.stdout.splitlines(), expected)

    def test_short_output_is_unchanged(self):
        result = run_fixture("print('short output', end='')", "--")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "short output")


if __name__ == "__main__":
    unittest.main()
