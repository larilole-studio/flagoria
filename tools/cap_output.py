#!/usr/bin/env python3
"""Summarize successful command output and replay failed output in full.

Examples:
  python3 tools/cap_output.py git status --short
  python3 tools/cap_output.py git --no-pager diff
  python3 tools/cap_output.py git --no-pager log --oneline
  python3 tools/cap_output.py env -u GH_TOKEN -u GITHUB_TOKEN -u XDG_CONFIG_HOME gh pr checks
  python3 tools/cap_output.py env -u GH_TOKEN -u GITHUB_TOKEN -u XDG_CONFIG_HOME gh run view "$RUN_ID" --log
  python3 tools/cap_output.py python3 -m unittest discover

The command runs without a shell. Output combines stdout and stderr and is
printed after the command exits. Use this for human-readable logs.
"""

import argparse
import shutil
import subprocess
import sys
import tempfile
from collections import deque


TAIL_LINES = 20


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("command", nargs=argparse.REMAINDER)
    command = parser.parse_args().command
    if command[:1] == ["--"]:
        command = command[1:]
    if not command:
        parser.error("a command is required")

    with tempfile.TemporaryFile() as log:
        try:
            result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
        except OSError as error:
            print(f"cap_output: {error}", file=sys.stderr)
            return 127 if isinstance(error, FileNotFoundError) else 126

        log.seek(0)
        if result.returncode:
            shutil.copyfileobj(log, sys.stdout.buffer)
            return result.returncode if result.returncode > 0 else 128 - result.returncode

        tail = deque(maxlen=TAIL_LINES)
        total = 0
        for total, line in enumerate(log, start=1):
            tail.append(line)
        if total > TAIL_LINES:
            summary = f"[cap_output: showing last {TAIL_LINES} of {total} lines]\n"
            sys.stdout.buffer.write(summary.encode())
        sys.stdout.buffer.writelines(tail)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
