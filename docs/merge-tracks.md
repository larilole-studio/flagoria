# Temporary merge tracks

While #1039 is open, Netcode stress can fail on unrelated gameplay pull
requests because a few scenarios flake on main. This track keeps the
required **Netcode stress** check, and lets a gameplay change that does not
touch netcode still merge when the only failures are those known flakes.

The main-branch play-review run stays fully gated. A red run on main is
still reported as red.

## Tracks

1. **Default (fully gated).** Unlabeled pull requests, any change that
   touches netcode or multiplayer paths, and every push to main. Every
   failing Netcode stress scenario fails the job.
2. **Gameplay, no netcode paths (`gameplay-netcode-exempt`).** A gameplay
   pull request may carry this label when it does not change netcode or
   multiplayer code. Failures limited to the scenarios in
   [`tests/netcode/known_flaky_1039.txt`](../tests/netcode/known_flaky_1039.txt)
   are reported as warnings and the job passes. Any other failing scenario
   still fails the job. Applying the label to a netcode change does not
   lift the gate: the path check still runs the job as fully gated.

## Who may use the label

Use `gameplay-netcode-exempt` on a gameplay pull request that does not
touch netcode or multiplayer paths. Do not use it on netcode work, on a
change to the stress runner or probes, or to pass a failure that is not
in the known-flaky list. The label is opt-in and is not applied
automatically. Adding or removing it retriggers Netcode stress.

The path check treats these as netcode, so the exemption stays off:
`NETCODE` and `STRESS_MATRIX` in `tools/play_review_paths.py` (including
`tests/net/`, probes, and the stress tools), every file under
`Scripts/net/` and `Scripts/saves/`, the known-flaky list, and
`NETCODE_MIXED` files whose changed lines match `NET_LINE` (or any
`NETCODE_MIXED` file when no diff is available).

## Removal

The pull request that fixes #1039 deletes
`tests/netcode/known_flaky_1039.txt`, removes the exemption from the
stress runner and the play-review workflow, drops this document, and
removes the short rule in [AGENTS.md](../AGENTS.md). The label can then
be deleted from the repository.
