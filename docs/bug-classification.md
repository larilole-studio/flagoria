# Bug classification

A **fix** restores intended behavior. Examples include restoring bridge access when
a player gets stuck, making a core action work again, or fixing a failing CI check
or flaky test.

A **feature or enhancement** adds a capability or changes the intended behavior.
A new bridge type is a feature even if it came up in playtest feedback. A **chore**
maintains the project without changing behavior, such as reorganizing documentation
or refactoring while preserving behavior.

## Playtest and CI

Playtest feedback counts as a bug report when a released or test build behaves worse
than intended. This includes feedback that a build is unplayable, broken, or stuck,
or that a player cannot do a core action. Every PR in the iteration that follows
such feedback counts as a fix, even when its title reads like a feature. A request
for a new capability is an enhancement. Work that fixes failing CI or flakes also
counts as a fix.

## Decision checklist

1. Does the change restore intended behavior, address a broken-build playtest
   iteration, or fix failing CI or a flake? Classify it as a fix.
2. Does it add a capability or revise intended behavior? Classify it as a feature
   or enhancement.
3. Does it maintain code or docs while preserving behavior? Classify it as a chore.

## Mark a fix

- Start the commit subject with `fix:` or `fix(<scope>):`, or use the commit
  trailers below to keep an imperative sentence subject. Trailers can also
  accompany a `fix:` subject. A bare leading `Fix ` does not count.
- Put the trailers in a block at the end of the commit message. Use
  `Fixes-Bug: #N` when a tracking issue exists, with its issue number in place
  of `N`. Use one `Bug-Source` value: `playtest` for feedback on a released or
  test build, `ci` for failing CI or a flake, or `report` for any other bug
  report.
- Apply the existing `bug` label to the PR and its tracking issue, if any.
  Triage and RICE labels are separate routing hints and do not substitute for `bug`.

Keep historical commits unchanged. Backfill classification by applying the
existing `bug` label to historical PRs and their tracking issues.

## Count fixes

Run `python3 tools/bug_history.py` to scan commits reachable from `HEAD` offline.
Pass a revision range such as `main..HEAD` to limit the scan. Pass
`--pr-json FILE` to include merged PRs labeled `bug`. The file is a JSON list of
objects with `number` and a full `merge_commit_sha` (or `sha`). Only SHAs in the
selected range count. A commit marked both ways counts once in the total and once
per path. For merge commits, the file counts use changes relative to the first parent.
