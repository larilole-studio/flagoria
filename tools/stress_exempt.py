#!/usr/bin/env python3
"""When may Netcode stress accept #1039 known-flaky failures as warnings?

A pull request may accept those failures as warnings when all of these hold:

- the GitHub event is pull_request (not a push to main)
- the pull request carries the gameplay-netcode-exempt label
- the change does not touch netcode or multiplayer paths

Any other failing scenario still fails the job. Unlabeled pull requests,
changes that touch netcode paths, and pushes to main stay fully gated.

The path list is the repo NETCODE and STRESS_MATRIX patterns, every file
under Scripts/net/ and Scripts/saves/, this helper, the known-flaky list,
and (with a diff) NETCODE_MIXED files whose changed lines match NET_LINE.
Without a diff, any changed NETCODE_MIXED file blocks the exemption.

Usage:
  python3 tools/stress_exempt.py --event pull_request --labeled --files paths.txt
  python3 tools/stress_exempt.py --decide --accept --failed test_late_join_state
  python3 tools/stress_exempt.py --self-test

Exit 0 from --decide when every failed name is in the known-flaky list and
acceptance is allowed; otherwise exit 1.
"""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = Path(__file__).resolve().parent
FLAKY_FILE = ROOT / "tests" / "netcode" / "known_flaky_1039.txt"
LABEL = "gameplay-netcode-exempt"
ISSUE_MARK = "#1039"

# Paths that block the exemption even when they are not already in NETCODE.
# Changing these must keep the full Netcode stress gate.
EXEMPT_BLOCK = [
    "Scripts/net/*",
    "Scripts/saves/*",
    "tools/stress_exempt.py",
    "tests/netcode/*",
]

if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))
import play_review_paths as paths_mod  # noqa: E402


def load_known_flaky(path: Path | None = None) -> dict[str, str]:
    """Scenario name -> issue reference. Every data line must cite #1039."""
    text = (path or FLAKY_FILE).read_text(encoding="utf-8")
    found: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if ISSUE_MARK not in line:
            raise ValueError("known-flaky line must cite %s: %s" % (ISSUE_MARK, raw))
        name = line.split()[0]
        if not name.startswith("test_"):
            raise ValueError("known-flaky name must start with test_: %s" % raw)
        found[name] = ISSUE_MARK
    if not found:
        raise ValueError("known-flaky file has no scenarios: %s" % (path or FLAKY_FILE))
    return found


def netcode_touch_paths(changed: list[str], diff: str | None) -> list[str]:
    """Changed paths that block the exemption."""
    hits: list[str] = []
    seen: set[str] = set()

    def add(label: str) -> None:
        if label not in seen:
            seen.add(label)
            hits.append(label)

    for path in changed:
        if paths_mod._match(path, paths_mod.NETCODE) or paths_mod._match(path, EXEMPT_BLOCK):
            add(path)
    if diff is None:
        for path in changed:
            if path in paths_mod.NETCODE_MIXED:
                add(path)
    else:
        for path, count in paths_mod.net_lines(diff).items():
            add("%s (%d netcode lines)" % (path, count))
    return hits


def accept_allowed(event: str, labeled: bool, changed: list[str], diff: str | None) -> tuple[bool, str]:
    """(allowed, reason)."""
    if event != "pull_request":
        return False, "event is %s, not pull_request" % event
    if not labeled:
        return False, "pull request is not labeled %s" % LABEL
    hits = netcode_touch_paths(changed, diff)
    if hits:
        return False, "netcode paths changed: " + ", ".join(hits)
    return True, "labeled gameplay pull request without netcode paths"


def accept_from_env() -> bool:
    return os.environ.get("STRESS_ACCEPT_KNOWN_FLAKY", "").lower() in {"1", "true", "yes"}


def hard_failures(failed: list[str], known: dict[str, str], accept: bool) -> list[str]:
    """Failed scenario names that must still fail the job."""
    if not accept:
        return list(failed)
    return [name for name in failed if name not in known]


def write_output(accept: bool, reason: str) -> None:
    target = os.environ.get("GITHUB_OUTPUT")
    if not target:
        return
    with open(target, "a", encoding="utf-8") as fh:
        fh.write("accept=%s\nreason=%s\n" % ("true" if accept else "false", reason))


def self_test() -> int:
    fail = 0

    def check(cond: bool, detail: str) -> None:
        nonlocal fail
        if not cond:
            fail += 1
            print("FAIL " + detail, file=sys.stderr)

    known = load_known_flaky()
    expected = {
        "test_late_join_state",
        "test_multiplayer_world_save_restart",
        "test_dedicated_play_round",
        "test_void_placement_two_players",
        "test_client_combat_two_players",
        "test_two_player_smoke",
        "test_mob_chase_two_players",
    }
    check(set(known) == expected, "known-flaky names: %s" % sorted(known))
    check(all(v == ISSUE_MARK for v in known.values()), "issue refs: %s" % known)
    import stress_netcode
    real = set(stress_netcode.net_scenarios(stress_netcode.test_sources()))
    missing = set(known) - real
    check(not missing, "known-flaky names missing from the stress matrix: %s" % missing)

    hud = ["Scripts/ui/hearts_hud.gd"]
    cases = [
        ("push", True, hud, "", False, "event is push"),
        ("pull_request", False, hud, "", False, "not labeled"),
        ("pull_request", True, hud, "", True, "without netcode"),
        ("pull_request", True, ["Scripts/net/player_sessions.gd"], "", False, "Scripts/net"),
        ("pull_request", True, ["Scripts/saves/world_save.gd"], "", False, "Scripts/saves"),
        ("pull_request", True, ["tools/stress_netcode.py"], "", False, "stress_netcode.py"),
        ("pull_request", True, ["tools/stress_exempt.py"], "", False, "stress_exempt.py"),
        ("pull_request", True, ["tests/netcode/known_flaky_1039.txt"], "", False, "known_flaky_1039.txt"),
        ("pull_request", True, ["tests/net/test_late_join_state.gd"], "", False, "tests/net"),
        ("pull_request", True, ["tests/late_join_state_probe.gd"], "", False, "late_join_state_probe.gd"),
    ]
    for event, labeled, changed, diff, want, note in cases:
        got, reason = accept_allowed(event, labeled, changed, diff)
        check(got is want and note in reason,
              "accept %s %s %s: got %s (%s), want %s" % (event, labeled, changed, got, reason, want))

    play = (
        "diff --git a/Scripts/player/player.gd b/Scripts/player/player.gd\n"
        "--- a/Scripts/player/player.gd\n"
        "+++ b/Scripts/player/player.gd\n"
        "@@ -1 +1 @@\n"
        "-\tvar speed = 1\n"
        "+\tvar speed = 2\n"
    )
    play_net = (
        "diff --git a/Scripts/player/player.gd b/Scripts/player/player.gd\n"
        "--- a/Scripts/player/player.gd\n"
        "+++ b/Scripts/player/player.gd\n"
        "@@ -1 +1 @@\n"
        "+@rpc(\"any_peer\")\n"
        "+func hit():\n"
    )
    mixed = ["Scripts/player/player.gd"]
    got, reason = accept_allowed("pull_request", True, mixed, play)
    check(got and "without netcode" in reason, "mixed gameplay diff should accept: %s %s" % (got, reason))
    got, reason = accept_allowed("pull_request", True, mixed, play_net)
    check((not got) and "player.gd" in reason, "mixed netcode diff should block: %s %s" % (got, reason))
    got, reason = accept_allowed("pull_request", True, mixed, None)
    check((not got) and "player.gd" in reason, "mixed without diff should block: %s %s" % (got, reason))

    flaky = ["test_late_join_state", "test_dedicated_play_round"]
    other = flaky + ["test_soldier_train_two_players"]
    check(hard_failures(flaky, known, True) == [], "accept only known-flaky")
    check(hard_failures(other, known, True) == ["test_soldier_train_two_players"], "other still hard")
    check(hard_failures(flaky, known, False) == flaky, "no accept keeps all hard")

    print("stress_exempt self-test: %s" % ("ok" if fail == 0 else "%d failed" % fail))
    return 1 if fail else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    ap.add_argument("--files", help="changed paths, one per line")
    ap.add_argument("--diff", help="`git diff -U0` of the change, for NETCODE_MIXED files")
    ap.add_argument("--event", default="pull_request", choices=["pull_request", "push"])
    ap.add_argument("--labeled", action="store_true", help="has %s" % LABEL)
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--decide", action="store_true",
                    help="exit 0 only if failed scenarios are all known-flaky and accepted")
    ap.add_argument("--accept", action="store_true", help="with --decide, treat acceptance as allowed")
    ap.add_argument("--failed", default="", help="with --decide, comma-separated failed scenario names")
    args = ap.parse_args()
    if args.self_test:
        return self_test()
    if args.decide:
        failed = [n.strip() for n in args.failed.split(",") if n.strip()]
        leftover = hard_failures(failed, load_known_flaky(), args.accept)
        if leftover:
            print("hard failures: %s" % ", ".join(leftover))
            return 1
        if failed:
            print("accepted known-flaky failures: %s" % ", ".join(failed))
        else:
            print("no failures")
        return 0
    text = Path(args.files).read_text(encoding="utf-8") if args.files else sys.stdin.read()
    changed = [p.strip() for p in text.splitlines() if p.strip()]
    diff = Path(args.diff).read_text(encoding="utf-8") if args.diff else None
    # A missing --diff is conservative: NETCODE_MIXED files block acceptance.
    if args.diff is None:
        diff = None
    allowed, reason = accept_allowed(args.event, args.labeled, changed, diff)
    print("accept=%s (%s)" % (str(allowed).lower(), reason))
    write_output(allowed, reason)
    return 0


if __name__ == "__main__":
    sys.exit(main())
