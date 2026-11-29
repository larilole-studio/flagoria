#!/usr/bin/env python3
"""Count bug-fix commits and the files they touched."""
from __future__ import annotations

import argparse
import json
import re
import subprocess
from collections import Counter
from pathlib import Path

FIX_PREFIX = re.compile(r"^fix(?:\([^)]+\))?:", re.IGNORECASE | re.ASCII)
ISSUE = re.compile(r"#[0-9]+")
SOURCES = {"playtest", "ci", "report"}
SHA = re.compile(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", re.IGNORECASE | re.ASCII)


def git(*args: str, message: str | None = None) -> str:
    return subprocess.run(
        ["env", "-u", "GH_TOKEN", "-u", "GITHUB_TOKEN", "git", *args],
        input=message, capture_output=True, check=True,
        encoding="utf-8", errors="surrogateescape",
    ).stdout


def has_fix_trailer(message: str) -> bool:
    lowered = message.lower()
    if "fixes-bug:" not in lowered and "bug-source:" not in lowered:
        return False

    trailers = git("-c", "trailer.separators=:", "interpret-trailers", "--parse", message=message)
    for line in trailers.splitlines():
        key, _, value = line.partition(":")
        key, value = key.lower(), value.strip()
        if key == "fixes-bug" and ISSUE.fullmatch(value):
            return True
        if key == "bug-source" and value.lower() in SOURCES:
            return True
    return False


def labeled_pr_shas(path: Path) -> set[str]:
    try:
        rows = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, ValueError):
        raise ValueError("could not read the bug-labeled PR JSON") from None
    if not isinstance(rows, list):
        raise ValueError("expected a JSON list of bug-labeled PRs")

    shas = set()
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError("expected a JSON object for each bug-labeled PR")
        sha = row.get("merge_commit_sha") or row.get("sha")
        if not isinstance(sha, str) or not SHA.fullmatch(sha):
            raise ValueError("expected a full merge_commit_sha or sha for each bug-labeled PR")
        shas.add(sha.lower())
    return shas


def print_history(revision: str, labeled: set[str]) -> None:
    prefix_fixes = set()
    trailer_fixes = set()
    labeled_fixes = set()
    fields = git(
        "log", "--no-notes", "--no-show-signature", "--format=%H%x00%B", "-z",
        "--end-of-options", revision, "--",
    ).split("\0")
    commits = list(zip(fields[0::2], fields[1::2]))
    for sha, message in commits:
        subject, _, _ = message.partition("\n")
        if FIX_PREFIX.match(subject):
            prefix_fixes.add(sha)
        if has_fix_trailer(message):
            trailer_fixes.add(sha)
        if sha in labeled:
            labeled_fixes.add(sha)

    convention_fixes = prefix_fixes | trailer_fixes
    fixes = convention_fixes | labeled_fixes
    counts = Counter()
    for sha in fixes:
        # A merge contributes the changes it brought into its first parent.
        paths = git(
            "diff-tree", "--root", "--diff-merges=first-parent", "--no-commit-id",
            "--name-only", "--no-renames", "--no-relative", "-r", "-z", sha, "--",
        )
        counts.update(set(paths.rstrip("\0").split("\0")) - {""})

    print(f"Total commits in range: {len(commits)}")
    print(
        f"Convention-matching commits: {len(convention_fixes)} "
        f"({len(prefix_fixes)} prefix, {len(trailer_fixes)} trailer)"
    )
    print(f"Bug-labeled PR commits: {len(labeled_fixes)}")
    print(f"Unique fix commits: {len(fixes)}")
    print("\nFix commits  Path")
    for path, count in sorted(counts.items(), key=lambda item: (-item[1], item[0])):
        display = path if path.isprintable() else json.dumps(path)
        print(f"{count:>11}  {display}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, prog="bug_history.py")
    parser.add_argument("range", nargs="?", default="HEAD", help="Git revision or range (default: HEAD)")
    parser.add_argument("--pr-json", type=Path, help="JSON list of merged, bug-labeled PRs")
    args = parser.parse_args()
    try:
        labeled = labeled_pr_shas(args.pr_json) if args.pr_json else set()
        print_history(args.range, labeled)
    except ValueError as error:
        parser.error(str(error))
    except (OSError, subprocess.CalledProcessError):
        parser.error("Git could not read the requested history")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
