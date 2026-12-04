#!/usr/bin/env python3
"""CLI tests for tools/file_map.py. Run with python3 tools/file_map_test.py."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


CLI = Path(__file__).with_name("file_map.py").resolve()


class FileMapTest(unittest.TestCase):
    def test_first_repeat_and_changed_reads(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch).resolve() / "source.txt"
            map_path = Path(scratch) / "session.json"
            body = b"fixture\n" * 1024
            path.write_bytes(body)

            def read(*options, env=None):
                result = subprocess.run(
                    [sys.executable, str(CLI), *options, str(path)],
                    capture_output=True,
                    env=env,
                )
                self.assertEqual(result.returncode, 0, result.stderr.decode())
                return result.stdout

            options = ("--map", str(map_path))
            self.assertEqual(read(*options), body)
            entry = json.loads(map_path.read_text(encoding="utf-8"))[str(path)]
            self.assertIs(entry["read"], True)
            self.assertEqual(entry["size"], 8192)
            summary = f"Already read (unchanged, 8192 bytes): {path}\n".encode()
            self.assertEqual(read(*options), summary)
            env = {**os.environ, "FLAGORIA_FILE_MAP": str(Path(scratch) / "other-session.json")}
            self.assertEqual(read(env=env), body)
            self.assertEqual(read(env=env), summary)
            env.pop("FLAGORIA_FILE_MAP")
            env["TMPDIR"] = scratch
            self.assertEqual(read(env=env), body)
            self.assertEqual(read(env=env), summary)

            before = path.stat()
            os.utime(path, ns=(before.st_atime_ns, before.st_mtime_ns - 2_000_000_000))
            self.assertEqual(read(*options), body)
            self.assertEqual(read(*options), summary)

            before = path.stat()
            changed = b"updated\n" * 1024
            path.write_bytes(changed)
            os.utime(path, ns=(before.st_atime_ns, before.st_mtime_ns))
            self.assertEqual(read(*options), changed)
            self.assertEqual(read(*options), summary)


if __name__ == "__main__":
    unittest.main()
