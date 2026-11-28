#!/usr/bin/env python3
"""CLI tests for tools/bug_history.py using an offline Git fixture."""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).with_name("bug_history.py").resolve()


def run() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        repo = Path(tmp)
        env = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith("GIT_") and key not in {"GH_TOKEN", "GITHUB_TOKEN"}
        }
        env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)

        def git(*args: str) -> str:
            return subprocess.check_output(
                ["git", *args], cwd=repo, env=env, text=True, stderr=subprocess.PIPE,
            ).strip()

        def commit(message: str, *paths: str) -> str:
            for path in paths:
                with (repo / path).open("a", encoding="utf-8") as file:
                    file.write(message + "\n")
            git("add", "--all")
            git("commit", "--allow-empty", "-m", message)
            return git("rev-parse", "HEAD")

        def history(*args: str) -> str:
            result = subprocess.run(
                [sys.executable, str(SCRIPT), *args],
                cwd=repo, env=env, text=True, capture_output=True,
            )
            assert result.returncode == 0, result.stderr
            return result.stdout

        git("init", "-b", "main")
        git("config", "user.name", "Test Fixture")
        git("config", "user.email", "fixture" + "@" + "example.test")
        root = commit("Add fixture", "base.txt")
        fix = commit("fix: Restore joining", "shared.txt")
        commit("FIX(net): Restore hosting\n\nBug-Source: playtest")
        commit("Restore movement\n\nFixes-Bug: #42", "shared.txt")
        commit("Stabilize CI\n\nbug-source: CI", "tab\tfile.txt")
        commit("Fix noisy title only", "ignored.txt")
        commit("Wrong values\n\nFixes-Bug: 42\nBug-Source: playtests")
        commit("Mention a trailer in prose\n\nBug-Source: report\n\nMore prose.")

        git("checkout", "-b", "playtest")
        commit("Adjust bridge approach", "shared.txt", "bridge path.txt")
        git("checkout", "main")
        commit("Add a main branch note", "main-only.txt")
        git("merge", "--no-ff", "playtest", "-m", "Expand bridge access")
        merge = git("rev-parse", "HEAD")
        (repo / "prs.json").write_text(json.dumps([
            {"number": 1, "sha": fix},
            {"number": 2, "merge_commit_sha": merge},
            {"number": 3, "sha": "0" * 40},
            {"number": 4, "sha": merge},
        ]), encoding="utf-8")

        offline = r"""Total commits in range: 11
Convention-matching commits: 4 (2 prefix, 3 trailer)
Bug-labeled PR commits: 0
Unique fix commits: 4

Fix commits  Path
          2  shared.txt
          1  "tab\tfile.txt"
"""
        actual = history()
        assert actual == offline, actual

        labeled = r"""Total commits in range: 10
Convention-matching commits: 4 (2 prefix, 3 trailer)
Bug-labeled PR commits: 2
Unique fix commits: 5

Fix commits  Path
          3  shared.txt
          1  bridge path.txt
          1  "tab\tfile.txt"
"""
        actual = history("--pr-json", "prs.json", f"{root}..HEAD")
        assert actual == labeled, actual
        print("bug_history_test: passed")


if __name__ == "__main__":
    run()
