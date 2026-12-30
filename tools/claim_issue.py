#!/usr/bin/env python3
"""Claim an open issue on origin before starting work."""

from __future__ import annotations

import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from uuid import uuid4

STALE_SECONDS = 12 * 60 * 60
ISSUE_QUERY = """
query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $name) {
    issue(number: $number) {
      closed
      closedByPullRequestsReferences(first: 100, after: $endCursor) {
        nodes { number url headRefName }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""
PR_QUERY = """
query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      closed
      closedAt
      headRefName
      headRepository { nameWithOwner }
      closingIssuesReferences(first: 100, after: $endCursor) {
        nodes { number repository { nameWithOwner } }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""


def run(*args, **kwargs):
    return subprocess.run(
        args, check=True, text=True, capture_output=True, timeout=60, **kwargs
    ).stdout.strip()


def origin_repo():
    # Use origin even in checkouts where gh defaults to another remote.
    push_urls = subprocess.run(
        ["git", "config", "--get-all", "remote.origin.pushurl"],
        check=False, text=True, capture_output=True, timeout=60,
    )
    urls = run("git", "config", "--get-all", "remote.origin.url").splitlines()
    if push_urls.returncode != 1 and push_urls.stdout.strip().splitlines() != urls:
        raise ValueError("Use the same GitHub URL for fetching and pushing origin.")
    if len(urls) == 1:
        match = re.fullmatch(
            r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)"
            r"([\w.-]+/[\w.-]+?)(?:\.git)?/?", urls[0], re.IGNORECASE,
        )
        if match:
            return match.group(1)
    raise ValueError("Configure a single GitHub URL for origin.")


def query_pages(query, number, item, connection):
    pages = json.loads(run(
        "gh", "api", "graphql", "--hostname", "github.com", "--paginate", "--slurp",
        "-F", "owner={owner}", "-F", "name={repo}", "-F", f"number={number}",
        "-f", f"query={query}",
    ))
    entries = [page["data"]["repository"][item] for page in pages]
    return entries[0], [node for entry in entries for node in entry[connection]["nodes"]]


def issue_state(number):
    issue, prs = query_pages(ISSUE_QUERY, number, "issue", "closedByPullRequestsReferences")
    return issue["closed"], prs


def linked_issues(number, repo):
    pr, issues = query_pages(PR_QUERY, number, "pullRequest", "closingIssuesReferences")
    return pr, [issue["number"] for issue in issues
                if issue["repository"]["nameWithOwner"].lower() == repo.lower()]


def pr_holder(pr):
    return f'PR #{pr["number"]} ({pr["headRefName"]}, {pr["url"]})'


def ref_for(number):
    return f"refs/heads/claim/issue-{number}"


def remote_claim(ref):
    result = run("git", "ls-remote", "--refs", "origin", ref)
    return result.split()[0] if result else ""


def claim_info(oid):
    run("git", "fetch", "--no-tags", "--no-write-fetch-head", "origin", oid)
    timestamp, subject = run("git", "show", "-s", "--format=%ct%n%s", oid).split("\n", 1)
    return int(timestamp), subject


def push_claim(ref, old, new):
    # Explicit leases compare against the remote ref, independent of fetches.
    run("git", "push", "--porcelain", f"--force-with-lease={ref}:{old}", "origin", f"{new}:{ref}")


def require_available(number):
    closed, prs = issue_state(number)
    if closed:
        raise ValueError(f"Issue #{number} is closed.")
    if prs:
        raise ValueError(f"Issue #{number} is held by {pr_holder(prs[0])}.")


def acquire(number):
    ref = ref_for(number)
    current = remote_claim(ref)
    if current:
        _, holder = claim_info(current)
        raise ValueError(f"Issue #{number} is already claimed by {holder} ({current}).")
    require_available(number)

    identity = {key: run("git", "config", "--local", "--get", f"user.{key}")
                for key in ("name", "email")}
    if not all(identity.values()):
        raise ValueError("Configure the trusted repository-local Git identity.")
    branch = run("git", "rev-parse", "--abbrev-ref", "HEAD")
    git_env = dict(os.environ)
    for role in ("AUTHOR", "COMMITTER"):
        git_env.pop(f"GIT_{role}_DATE", None)
        git_env[f"GIT_{role}_NAME"] = identity["name"]
        git_env[f"GIT_{role}_EMAIL"] = identity["email"]
    tree = run("git", "mktree", input="")
    # Even claims from the same branch and second must push distinct objects.
    oid = run("git", "commit-tree", tree, "-m", branch, "-m", uuid4().hex, env=git_env)
    try:
        push_claim(ref, "", oid)
    except subprocess.CalledProcessError:
        current = remote_claim(ref)
        if current:
            _, holder = claim_info(current)
            raise ValueError(f"Issue #{number} is already claimed by {holder} ({current}).") from None
        raise

    try:
        require_available(number)
    except Exception:
        push_claim(ref, oid, "")
        raise
    print(f"Claimed issue #{number} for {branch}. Release with --release {oid}.")


def remove_claim(number, oid, proof):
    ref = ref_for(number)
    if remote_claim(ref) != oid:
        raise ValueError(f"Issue #{number} does not have claim {oid}.")
    if proof:
        timestamp, _ = claim_info(oid)
        if time.time() - timestamp < STALE_SECONDS:
            raise ValueError("The claim must be at least 12 hours old.")
        _, prs = issue_state(number)
        if prs:
            raise ValueError(f"Issue #{number} is held by {pr_holder(prs[0])}.")
    push_claim(ref, oid, "")
    print(f"Released claim {oid} for issue #{number}.")


def check_pr(number, repo):
    pr, issues = linked_issues(number, repo)
    if pr["closed"]:
        return
    conflicts = []
    for issue in issues:
        _, prs = issue_state(issue)
        conflicts.extend(f"Issue #{issue} is also linked to {pr_holder(other)}."
                         for other in prs if other["number"] != number)
    if conflicts:
        raise ValueError("\n".join(conflicts))


def cleanup_closed(number, cutoff, branch=None):
    ref = ref_for(number)
    oid = remote_claim(ref)
    if not oid:
        return
    timestamp, holder = claim_info(oid)
    if timestamp >= cutoff or (branch is not None and holder != branch):
        return
    if branch is None:
        closed, _ = issue_state(number)
        if not closed:
            return
    push_claim(ref, oid, "")
    print(f"Cleaned up claim {oid} for issue #{number}.")


def cleanup_event(path):
    event = json.loads(path.read_text(encoding="utf-8"))
    if event["action"] != "closed":
        return
    if "issue" in event:
        issue = event["issue"]
        cutoff = datetime.fromisoformat(issue["closed_at"]).timestamp()
        cleanup_closed(issue["number"], cutoff)
        return
    repo = event["repository"]["full_name"]
    pr, issues = linked_issues(event["number"], repo)
    head = pr["headRepository"] or {}
    if pr["closed"] and head.get("nameWithOwner", "").lower() == repo.lower():
        cutoff = datetime.fromisoformat(pr["closedAt"]).timestamp()
        for issue in issues:
            cleanup_closed(issue, cutoff, branch=pr["headRefName"])


def main():
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Expire a claim only after an operator verifies that the worker stopped and "
               "its work was abandoned. Supply the observed claim SHA and the evidence "
               "with --expire SHA --proof TEXT. Age alone is insufficient.",
    )
    parser.add_argument("number", nargs="?", type=int)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--release", metavar="SHA")
    mode.add_argument("--expire", metavar="SHA")
    mode.add_argument("--check-pr", type=int, metavar="PR")
    mode.add_argument("--cleanup-event", type=Path, metavar="JSON")
    parser.add_argument("--proof")
    args = parser.parse_args()
    oid = args.release if args.release is not None else args.expire
    if oid is not None and not re.fullmatch(r"[a-f0-9]{40}|[a-f0-9]{64}", oid):
        parser.error("Pass the full claim SHA.")
    if args.expire is not None and not (args.proof or "").strip():
        parser.error("--expire requires --proof from an operator who verified abandonment.")
    if args.proof is not None and args.expire is None:
        parser.error("--proof is only valid with --expire.")
    try:
        if args.check_pr is not None:
            check_pr(args.check_pr, os.environ["GITHUB_REPOSITORY"])
        elif args.cleanup_event is not None:
            cleanup_event(args.cleanup_event)
        elif args.number is None or args.number < 1:
            parser.error("Pass a positive issue number.")
        else:
            os.environ["GH_REPO"] = origin_repo()
            if oid:
                remove_claim(args.number, oid, args.proof)
            else:
                acquire(args.number)
    except subprocess.CalledProcessError as error:
        print(f"claim_issue: {error.cmd[0]} failed: {error.stderr.strip()}", file=sys.stderr)
        return 1
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.TimeoutExpired) as error:
        print(f"claim_issue: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
