"""CLI integration tests with an isolated bare origin."""
import json
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Barrier
import unittest

CLI = Path(__file__).resolve().with_name("claim_issue.py")
GH = """#!/usr/bin/env python3
import json
import os
import subprocess
import sys
args = sys.argv[1:]
assert args[:2] == ["api", "graphql"]
assert args[args.index("--hostname")+1] == "github.com"
assert "--paginate" in args and "--slurp" in args
fields = [v for k, v in zip(args, args[1:]) if k == "-F"]
assert {"owner={owner}", "name={repo}"} <= set(fields)
if "number=10" in fields:
    refs = {"nodes": [{"number": 7, "repository": {"nameWithOwner": "example/project"}}]}
    pr = {"closed": bool(os.getenv("CLOSED_PR")), "closingIssuesReferences": refs,
          "closedAt": "2100-01-01T00:00:00Z",
          "headRefName": "main", "headRepository": {"nameWithOwner": "example/project"}}
    print(json.dumps([{"data": {"repository": {"pullRequest": pr}}}]))
    sys.exit(0)
assert "number=7" in fields
assert any("closedByPullRequestsReferences" in a for a in args)
assert os.environ["GH_REPO"] == "example/project"
nodes = []
if os.getenv("OPEN_PR") or (os.getenv("LATE_PR") and subprocess.check_output(
        ["git", "ls-remote", "--refs", "origin", "refs/heads/claim/issue-7"])):
    nodes.append({"number": 42, "url": "https://github.com/example/project/pull/42",
                  "headRefName": "work-branch"})
refs = {"nodes": nodes, "pageInfo": {"hasNextPage": False, "endCursor": None}}
issue = {"closed": bool(os.getenv("CLOSED_ISSUE")), "closedByPullRequestsReferences": refs}
print(json.dumps([{"data": {"repository": {"issue": issue}}}]))
"""


class ClaimIssueTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        root = Path(scratch.name)
        self.cwd = root / "checkout"
        self.cwd.mkdir()
        self.env = dict(HOME=str(root), PATH=str(root) + os.pathsep + os.environ["PATH"],
                        GIT_CONFIG_NOSYSTEM="1", GIT_ALLOW_PROTOCOL="file",
                        GH_REPO="example/project", GITHUB_REPOSITORY="example/project")
        gh = root / "gh"
        gh.write_text(GH)
        gh.chmod(0o755)
        origin = str(root / "origin.git")
        self.git("init", "--bare", "-b", "main", origin)
        self.git("init", "-b", "main")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.com")
        self.git("commit", "--allow-empty", "-m", "Initial fixture")
        remote_url = "https://github.com/example/project.git"
        self.git("remote", "add", "origin", remote_url)
        self.git("config", f"url.{origin}.insteadOf", remote_url)
        self.git("push", "-u", "origin", "main")
        self.initial = self.refs()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.cwd, env=self.env, check=True,
                              capture_output=True, text=True, timeout=15).stdout.strip()

    def refs(self):
        lines = self.git("ls-remote", "--refs", "origin").splitlines()
        return {ref: sha for sha, ref in map(str.split, lines)}

    def cli(self, *args):
        return subprocess.run([sys.executable, CLI, *(args or ("7",))], cwd=self.cwd,
                              env=self.env, capture_output=True, text=True, timeout=20)

    def claim_sha(self):
        refs = self.refs()
        added = refs.keys() - self.initial.keys()
        self.assertEqual(added, {"refs/heads/claim/issue-7"}, refs)
        return refs[added.pop()]

    def test_concurrent_claims_have_one_winner(self):
        start = Barrier(2, timeout=5)

        def claim():
            start.wait()
            return self.cli()

        with ThreadPoolExecutor(max_workers=2) as pool:
            attempts = [pool.submit(claim) for _ in range(2)]
            results = [attempt.result() for attempt in attempts]
        self.assertEqual(sorted(result.returncode for result in results), [0, 1], results)
        self.assertIn("already claimed by main", next(r.stderr for r in results if r.returncode))
        self.claim_sha()

    def test_existing_pr_blocks_claim_without_leaving_a_ref(self):
        self.env["OPEN_PR"] = "1"
        result = self.cli()
        self.assertNotEqual(result.returncode, 0, result)
        self.assertIn("held by PR #42", result.stderr)
        self.assertEqual(self.refs(), self.initial)

    def test_pr_appearing_after_push_cleans_up_claim(self):
        self.env["LATE_PR"] = "1"
        result = self.cli()
        self.assertNotEqual(result.returncode, 0, result)
        self.assertIn("held by PR #42", result.stderr)
        self.assertEqual(self.refs(), self.initial)

    def test_duplicate_pr_check_detects_other_link(self):
        result = self.cli("--check-pr", "10")
        self.assertEqual(result.returncode, 0, result)
        self.env["OPEN_PR"] = "1"
        result = self.cli("--check-pr", "10")
        self.assertEqual(result.returncode, 1, result)
        self.assertIn("Issue #7 is also linked to PR #42", result.stderr)

    def test_delayed_close_preserves_newer_claim(self):
        result = self.cli()
        self.assertEqual(result.returncode, 0, result)
        sha = self.claim_sha()
        self.env["CLOSED_ISSUE"] = "1"
        event = self.cwd / "event.json"
        payload = {"action": "closed", "issue": {"number": 7, "closed_at": "2000-01-01T00:00:00Z"}}
        event.write_text(json.dumps(payload))
        result = self.cli("--cleanup-event", event)
        self.assertEqual(result.returncode, 0, result)
        self.assertEqual(self.claim_sha(), sha)

        payload["issue"]["closed_at"] = "2100-01-01T00:00:00Z"
        event.write_text(json.dumps(payload))
        result = self.cli("--cleanup-event", event)
        self.assertEqual(result.returncode, 0, result)
        self.assertEqual(self.refs(), self.initial)

    def test_closed_pr_releases_claim_for_its_branch(self):
        result = self.cli()
        self.assertEqual(result.returncode, 0, result)
        self.env["CLOSED_PR"] = "1"
        event = self.cwd / "event.json"
        event.write_text(json.dumps({
            "action": "closed", "number": 10, "repository": {"full_name": "example/project"},
        }))
        result = self.cli("--cleanup-event", event)
        self.assertEqual(result.returncode, 0, result)
        self.assertEqual(self.refs(), self.initial)

    def test_expire_requires_abandonment_attestation_and_age(self):
        result = self.cli()
        self.assertEqual(result.returncode, 0, result)
        sha = self.claim_sha()
        result = self.cli("7", "--expire", sha)
        self.assertIn("--expire requires --proof", result.stderr)
        result = self.cli("7", "--expire", sha, "--proof", "Worker run ended and work abandoned")
        self.assertIn("at least 12 hours old", result.stderr)
        self.assertEqual(self.claim_sha(), sha)

    def test_release_requires_exact_lease(self):
        result = self.cli()
        self.assertEqual(result.returncode, 0, result)
        sha = self.claim_sha()
        wrong = self.initial["refs/heads/main"]
        self.assertNotEqual(sha, wrong)
        result = self.cli("7", "--release", wrong)
        self.assertNotEqual(result.returncode, 0, result)
        self.assertEqual(self.claim_sha(), sha)
        result = self.cli("7", "--release", sha)
        self.assertEqual(result.returncode, 0, result)
        self.assertEqual(self.refs(), self.initial)


if __name__ == "__main__":
    unittest.main()
