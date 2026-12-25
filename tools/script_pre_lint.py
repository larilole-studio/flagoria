#!/usr/bin/env python3
"""Check GDScript comments and unresolved merge markers under Scripts/."""
from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys

BASELINE = "tools/script_comment_baseline.txt"
TOKEN = re.compile(
    r'''"""(?:\\[\s\S]|"(?!"")|[^"\\])*"""'''
    r"|'''(?:\\[\s\S]|'(?!'')|[^'\\])*'''"
    r'|"(?:\\[\s\S]|[^"\\\n])*"'
    r"|'(?:\\[\s\S]|[^'\\\n])*'"
    r"|(?P<comment>#[^\n]*)"
    r"|(?P<marker>^(?:<{7} |\|{7} |={7}$|>{7} )[^\n]*)",
    re.MULTILINE,
)


def inspect(source: str) -> tuple[list[tuple[int, str]], list[int]]:
    comments = []
    markers = []
    line = 1
    offset = 0
    for match in TOKEN.finditer(source):
        if match.lastgroup is None:
            continue
        line += source.count("\n", offset, match.start())
        offset = match.start()
        if match.lastgroup == "comment":
            comments.append((line, match[0]))
        else:
            markers.append(line)
    return comments, markers


def fingerprint(comments: list[tuple[int, str]]) -> str:
    return hashlib.sha256("\n".join(comment for _, comment in comments).encode()).hexdigest()


def git(*args: str) -> str:
    return subprocess.check_output(["git", *args]).decode("utf-8")


def check(staged: bool) -> list[str]:
    if staged:
        changed = git("diff", "--cached", "--name-only", "--no-renames", "-z").split("\0")
        paths = git("ls-files", "-z").split("\0")
        if BASELINE not in changed:
            paths = set(paths).intersection(changed)
    else:
        paths = git("ls-files", "--cached", "--others", "--exclude-standard", "-z").split("\0")
    scripts = sorted({path for path in paths if path.startswith("Scripts/") and path.endswith(".gd")})
    if not scripts:
        return []

    def read(path: str) -> str:
        source = git("show", f":{path}") if staged else Path(path).read_text(encoding="utf-8")
        return source.replace("\r\n", "\n")

    baseline = {}
    for line in read(BASELINE).splitlines():
        if line and not line.startswith("#"):
            digest, path = line.split(" ", 1)
            baseline[path] = digest

    errors = []
    for path in scripts:
        if not staged and not Path(path).exists():
            continue
        comments, markers = inspect(read(path))
        errors.extend(f"{path}:{line}: unresolved merge marker" for line in markers)
        expected = baseline.get(path)
        if comments and fingerprint(comments) != expected:
            line, _ = comments[0]
            errors.append(f"{path}:{line}: comments are banned; remove new or edited comments")
        elif not comments and expected:
            errors.append(f"{path}: remove its obsolete entry from {BASELINE}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staged", action="store_true", help="check the Git index")
    args = parser.parse_args()
    os.chdir(Path(__file__).resolve().parents[1])
    try:
        errors = check(args.staged)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"script pre-lint: {error}", file=sys.stderr)
        return 1
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        return 1
    print("Script pre-lint: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
