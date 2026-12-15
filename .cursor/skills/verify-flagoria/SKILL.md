---
name: verify-flagoria
description: "Use for Flagoria gameplay, UI, and netcode changes and before marking a PR Ready. Locate the feature contract, run its input drive, and collect evidence."
---

# Verify Flagoria

## Plan

Open the [feature map](features/README.md) and select the feature page matching the change. Fill [the brief](brief.template.md), run `python3 tools/agent_budget.py check-brief FILE`, and keep discovery within the brief limit. Use the selected page's proof seam, drive, and expected screens. For netcode, preserve the host/client invariant and check bounded, deterministic scenarios. See [stress check routing](ci-netcode-stress.md) when changing the CI tiers.

## Launch

- From the repository root, run `./.cursor/skills/verify-flagoria/bin/doctor.sh`. If Godot is missing, run `./tools/ensure_godot.sh` once and rerun doctor. Fresh checkouts need an import before a standalone drive.
- Run `./tools/verify.sh` once before Ready. For a player-facing change, also run the feature's `./.cursor/skills/verify-flagoria/bin/launch.sh drives/<feature>.gd --display` once and review its expected screenshots. The launcher creates scratch XDG directories. Use fresh XDG directories for direct engine runs.
- Extend a player-path drive through input actions or pointer clicks, and observe public game state. Use a `## fixture` drive for direct scenario setup and label the resulting evidence accordingly. For a new feature, add its feature page and index entry, include a `Drive:` line, and add a screenshot-producing drive when players can reach it. Keep one `Source: <path>` line per tracked production script for [CI drive selection](../../../tools/verify_drive_picks.py). Use `bin/check-map.sh` for a quick validation.

## Evidence

Use `step()` before the action and `snapshot()` to record the resulting state. Read `VERIFY_DONE` and the drive exit status. Review evidence under `artifacts/out/runs/<run-id>/` and link the screenshots or the CI artifact in the PR. Record `Verify: once` and `Drive: …` in the PR, then validate the receipt with `python3 tools/agent_budget.py check-receipt FILE --brief BRIEF`. Keep committed verification evidence on the `pr-evidence` orphan branch.

## Cleanup

After each launch, run `./.cursor/skills/verify-flagoria/bin/cleanup.sh` in the assigned checkout. It checks recorded processes by PID and collects evidence before removing the run directories. For direct runs, stop only exact PIDs you started. Retain the collected evidence.
