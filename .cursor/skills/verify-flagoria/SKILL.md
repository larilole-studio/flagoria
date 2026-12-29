---
name: verify-flagoria
description: "Use for Flagoria gameplay, UI, and netcode changes and before marking a PR Ready. Locate the feature contract, run its input drive, and collect evidence."
---

# Verify Flagoria

## Plan

Open the [feature map](features/README.md) and select the feature page matching the change. Keep discovery to the paths, tests, and drive named on that page. Fill [the brief](brief.template.md), run `python3 tools/agent_budget.py check-brief FILE`, and keep discovery within the brief limit. Use the selected page's proof seam, drive, and expected screens. For netcode, preserve the host/client invariant and check bounded, deterministic scenarios. See [stress check routing](ci-netcode-stress.md) when changing the CI tiers.

## Launch

- From the repository root (`project.godot` present), run `./.cursor/skills/verify-flagoria/bin/doctor.sh`. If Godot is missing, run `./tools/ensure_godot.sh` once and rerun doctor. Require doctor to exit 0. Use the Godot version in `project.godot`. Set `GODOT` to the editor binary or let the helpers use `godot` on `PATH`. Fresh checkouts need an import before a standalone drive. Use a game instance started for this verification run.
- Run `./tools/verify.sh` once before Ready. For a player-facing change, also run the feature's `./.cursor/skills/verify-flagoria/bin/launch.sh drives/<feature>.gd --display` once and review its expected screenshots. The launcher creates scratch XDG directories. Use fresh XDG directories for direct engine runs.
- Extend a player-path drive through input actions or pointer clicks, and observe public game state. Use a `## fixture` drive for direct scenario setup and label the resulting evidence accordingly. For a new feature, add its feature page and one short index line under the matching system heading. Put `Drive: drives/<name>.gd` or `Drive: not player-facing` below the title. Use `Also driven by:` for supplemental drives. Primary drives capture each promised screen with `snapshot()`. Add a screenshot-producing drive when players can reach the feature. State the expected time cost for each page and any new test or drive. Keep one `Source: <path>` line per tracked production script for [CI drive selection](../../../tools/verify_drive_picks.py). Run `bin/check-map.sh` after adding or renaming a feature page or test. This subsecond check validates index coverage, links, drives, and test citations. For gameplay changes, pass `--gameplay --changed-files <paths>` to check the changed pages’ drive lines.

Run the automated suite through `bin/drive-verify.sh` when you need the saved verify log at `artifacts/verify.log` under this skill. Displayed proof uses Xvfb and OpenGL 3.

## Evidence

Use `step()` before the action and `snapshot()` to record the resulting state. Record skipped checks with their unmet preconditions. Read `VERIFY_DONE` and the drive exit status. Review evidence under `artifacts/out/runs/<run-id>/` and link the screenshots or the CI artifact in the PR. Record `Verify: once` and `Drive: …` in the PR, then validate the receipt with `python3 tools/agent_budget.py check-receipt FILE --brief BRIEF`. Keep committed verification evidence on the `pr-evidence` orphan branch.

## Cleanup

After each launch, run `./.cursor/skills/verify-flagoria/bin/cleanup.sh` in the assigned checkout. It checks recorded processes by PID and collects evidence before removing the run directories. For direct runs, stop only exact PIDs you started. Retain the collected evidence.
