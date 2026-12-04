#!/usr/bin/env python3
"""Grade the pre-registered offline commit identity checks."""
import argparse
import importlib.util
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile


def git(repo, *args, env=None):
    return subprocess.check_output(["git", "-C", repo, *args], env=env, stderr=subprocess.PIPE).decode().strip()


def probe(candidate, raw_log):
    hook_file = candidate / "tools/commit_identity_hook.py"
    spec = importlib.util.spec_from_file_location("replay_hook", hook_file)
    hook = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = hook
    try:
        spec.loader.exec_module(hook)
    except Exception as error:
        raw_log.write_text(str(error))
        return [False] * 8

    with tempfile.TemporaryDirectory() as directory:
        repo = Path(directory)
        git(repo, "init", "-q")
        name = "Fixture Author"
        email = "fixture" + chr(64) + "example.test"
        other_email = "other" + chr(64) + "example.test"
        git(repo, "config", "user.name", name)
        git(repo, "config", "user.email", email)

        def commit(message, identities=None):
            git(repo, "commit", "--allow-empty", "-qm", message, env={**os.environ, **(identities or {})})
            return git(repo, "rev-parse", "HEAD")

        base = commit("base")
        git(repo, "update-ref", "refs/remotes/origin/main", base)
        known = commit("known")
        good = commit("new")
        bad = commit("mismatched", {"GIT_AUTHOR_EMAIL": other_email, "GIT_COMMITTER_EMAIL": other_email})
        missing = "1" * len(good)
        zero = "0" * len(good)
        source = str(repo)

        def matches(local, remote, expected):
            return hook.outgoing_shas(source, local, remote) == expected

        def public(local):
            return hook.check_push(source, f"refs/heads/main {local} refs/heads/main {missing}\n")

        identities = ("author", "committer")

        checks = (
            lambda: good in hook.outgoing_shas(source, good, missing),
            lambda: matches(good, missing, [good, known]),
            lambda: matches(good, known, [good]),
            lambda: matches(good, zero, [good, known]),
            lambda: matches(good, good, []) and matches(zero, good, []),
            lambda: not public(good),
            lambda: all(any(subject in msg and bad[:12] in msg for msg in public(bad))
                        for subject in identities),
        )
        results = []
        diagnostics = []
        for number, check in enumerate(checks, 1):
            try:
                results.append(bool(check()))
            except Exception as error:
                diagnostics.append(f"{number}: {error}")
                results.append(False)

    original_suite = Path(os.environ["ABLATION_ORIGINAL_SUITE"])
    with tempfile.TemporaryDirectory() as directory:
        suite = Path(directory)
        shutil.copy2(hook_file, suite / hook_file.name)
        test_path = suite / original_suite.name
        shutil.copy2(original_suite, test_path)
        try:
            result = subprocess.run([sys.executable, str(test_path)], cwd=suite,
                                    capture_output=True, text=True, timeout=90)
            diagnostics.extend((result.stdout, result.stderr))
            results.append(result.returncode == 0)
        except subprocess.TimeoutExpired as error:
            diagnostics.append(str(error))
            results.append(False)
    raw_log.write_text("\n".join(diagnostics))
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    results = probe(args.candidate.resolve(), args.output / "probe.log")
    (args.output / "probe.json").write_text(json.dumps({"passes": results, "score": sum(results)}))


if __name__ == "__main__":
    main()
