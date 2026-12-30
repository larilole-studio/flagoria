# AGENTS.md

Guidance for automated agents and contributors working in this repository.

## Project safety

Use neutral project language. Keep personal names, email addresses, local
paths, machine names, assistant credits, and other personal details out of
repository content, issue and pull request text, comments, and commit prose.
Preserve platform attribution trailers in commit messages.

Use the trusted repo-local identity for raw author and committer. Stop if it
is missing. Use that identity in every checkout. Install both hooks with
`python3 tools/commit_identity_hook.py install` and
`python3 tools/staged_import_hook.py install`. Never bypass hooks. Use the
configured account for Git and GitHub commands with token overrides unset.

Work in the assigned worktree. Start each Godot run with fresh scratch
`XDG_DATA_HOME`, `XDG_CONFIG_HOME`, and `XDG_CACHE_HOME` directories. Stop
only processes this run started using their recorded PIDs. Never use
`pkill` or `killall`. Store committed verification evidence only on the
orphan `pr-evidence` branch.

Follow the merge policy under Human in the loop. The maintainer approves
releases, tags, deployments, secret and permission changes, and destructive
Git actions. Keep open PR history intact.
Open issues and pull requests and comment within the assigned scope.
From your work branch, run `python3 tools/claim_issue.py N` before starting issue N. Stop if it fails.

## Working style (pstack)

Work in [pstack](https://github.com/cursor/plugins/tree/main/pstack) style by default. A thin in-repo copy lives at `.agents/skills/` (pstack 0.15.51, commit `aa9d1dfec8a1e0a24e6cd71fb4f85d8ce66e75cb`, MIT; see `.agents/skills/NOTICE.md`).

Load `poteto-mode` at the start of a task and the vendored principle skills as the work needs them.

- Codex reads `.agents/skills/` automatically.
- Cursor also reads `.agents/skills/` automatically. `/add-plugin pstack` remains available for the full plugin.
- Claude Code's documented project path is `.claude/skills/`. This repository keeps symlinks there to the same skill folders. `/plugin marketplace add cursor/plugins`, then `/plugin install pstack@cursor-plugins`, still installs the full plugin; commands are prefixed (for example `/pstack:poteto-mode`).

Steps that need a pstack skill or Cursor-only tool not present in this copy are optional. Skip them and continue with the playbook steps and the vendored principles.

Project safety, house rules, and human-in-the-loop requirements take precedence.

Core principles, each with a leaf under `.agents/skills/`, and the existing repo checks they already map to:

- **Subtract before you add.** Remove dead code, redundant paths, and stub references first, then build on the simpler base.
- **Guard the context window.** Keep briefs and discovery inside the caps enforced by `tools/agent_budget.py` (brief size, at most 10 discovery reads). Prefer the feature map and pinned paths over broad search.
- **Sequence verifiable units.** One concern per pull request; each unit ends in a checkable state. The small-PR rule and the one-verify, one-drive Ready path already require this.
- **Encode lessons in structure.** Prefer a lint, script, or check over repeating a rule in prose. Use the checks linked from the relevant rules.
- **Minimize reader load.** Do not restate rules that already live in this file or in those checks. Link, don't copy.
- **Build the lever.** Prefer a rerunnable tool or drive over a one-off hand procedure.
- **Prove it works.** Verify against the real artifact (`tools/verify.sh`, the feature drive, screenshots), not a proxy.
- **Fix root causes.** Trace each symptom to the first place the system went wrong and fix it there. A guard is a fix only when the state it handles is legitimate.
- **Smallest change, never a framework.** Bias toward deletion and the smallest script or edit that solves the problem. Stay within the 1,000-line pull request cap. This is the laziness-protocol leaf.

## Workflow entry points

- For milestone assignments and handoffs, follow [Deep work](.cursor/skills/deep-work/SKILL.md). Only an explicitly marked lead may spawn workers. Workers and unmarked sessions work without spawning agents.
- Before committing or opening a PR, read [Bug classification](.cursor/skills/bug-classification/SKILL.md).
- For gameplay, UI, netcode, or pre-PR checks, start with [Verify Flagoria](.cursor/skills/verify-flagoria/SKILL.md).

## New issue format

Every new issue has a concise native GitHub title and these three body sections, in this order:

### What it does

State the intended change or tracking purpose in one sentence.

### Scope

Describe one concern. State what is included and what is out of scope. Link related issues instead of copying their scope.

Keep each issue to one shippable vertical slice. When a spec has future slices with no immediate owner, file each of them as its own issue when the parent is created, and link them, instead of leaving them as unchecked items inside the parent. Never open an issue that bundles a slice about to be delivered with unowned future slices. This keeps milestones from accumulating open scope that nobody is working on.

### Done when

List executable completion checks. Each check identifies an actor, an action, and an observable pass condition. Avoid criteria such as "works correctly" without a defined result.

Use the task issue form when available. Issues created through the API, CLI, or any other route must use the same native title and body sections, plus the triage headings under Issue triage labels.

This format applies to all new issues, including roadmap and epic trackers. A new tracker links its tasks and defines completion as acceptance of the included tasks, with deferred scope stated explicitly.

Do not automatically rewrite historical issues to match this format.

## Roadmap and issues

- Assign only executable slice issues to milestones. Keep umbrella tracking issues outside milestones so the last completed slice can close the milestone and trigger its test APK.
- Milestones are the default way to group issues. Open an umbrella or epic issue only for work that spans more than one milestone, or for dependent pieces that share one rationale (for example the weapon building-block system, or the dedicated-server epic #17). Never open an umbrella whose checklist mirrors a single milestone; the milestone already is that list.
- Close an issue when its delivered v1 slice ships. Any future slice without an owner becomes its own linked issue, filed at creation or when scope shifts, and never stays behind as an unchecked item in the parent.

## Issue triage labels

Use the task issue form's triage fields when filing through another route.
The routing labels from `tools/issue_triage.py` identify work for the workflow
under Human in the loop.

## Other house rules

- Mark bug fixes in commits and with the existing `bug` label on their PRs and issues. See [Bug classification](docs/bug-classification.md).
- New passive resource producers grow output through shared building levels and must have a per-owner placement limit enforced on purchase. See [the producer rule](docs/architecture.md#rules).
- Two-player multiplayer must keep working after every change.
- Small, self-contained pull requests, one concern each. Pull requests double as documentation: focused commits and a short why/what description should let a reader understand exactly what changed and why. Never bundle several issues or features into one pull request. When work must be split, each part should stand on its own; stack pull requests only where one truly depends on another, and reference the related issue numbers.
- Keep PRs within the code size check in `tools/pr_hygiene.py`.
  Split oversized changes along independently reviewable seams. Justify
  larger changes that cannot be split.
- Run `tools/verify.sh` before opening a pull request.
- CI time is weighed, not capped. Each new test, verify step or CI job states its expected time cost in the pull request (template line "Time cost").
- Where code goes: [docs/architecture.md](docs/architecture.md) maps every script to its module and its target folder, and says where new scripts, data, tests and tools go.
- Agent context budget (deterministic): start from `.cursor/skills/verify-flagoria/brief.template.md`, fill only its fields, and keep the brief under the caps enforced by `python3 tools/agent_budget.py check-brief FILE`. Before Ready, write a receipt and run `python3 tools/agent_budget.py check-receipt FILE --brief BRIEF`. PR bodies must keep the `Verify: once` and `Drive: …` lines; `tools/pr_hygiene.py` fails without them. Never `find`/`curl` Godot mid-task; run `./tools/ensure_godot.sh` once if doctor says it is missing.
- Every new player-facing mechanic (a new choppable, a tower, a wall type, a city rule) adds its feature file `.cursor/skills/verify-flagoria/features/<feature>.md` and one short index line under the matching system heading in `features/README.md` in the same pull request. It also adds a drive under `.cursor/skills/verify-flagoria/drives/` when a player can reach the feature in a running game. Before each checkpoint in #253's gate, a verification maintenance pass checks the skill against the game. The rule and the pass are described in [docs/architecture.md](docs/architecture.md#rules).
- Before a pull request is Ready: run that feature's drive locally under xvfb (`./.cursor/skills/verify-flagoria/bin/launch.sh drives/<name>.gd --display`, using the feature file's `Drive:` line), compare the screenshots to the screens the feature file promises, fix mismatches, and attach the screenshots on the pull request (or point at the CI `drive-screenshots` artifact). For visual or gameplay issues labeled `needs-screenshot`, embed screenshot evidence in the PR body itself. Pull requests that are not player-facing skip the drive and say so under Feature file. Record the one-pass Verify/Drive receipt lines in the PR body.
- Require green checks on the current pull request head and resolve review threads before merging. The off-chat workflow requires `Load project and parse scripts`, `Privacy and size check`, `Netcode stress`, `Gameplay drives`, and `Screenshot evidence`. The Netcode stress check runs the dedicated session smoke. `Screenshot evidence` enforces the PR-body requirement for `needs-screenshot`. Gameplay pull requests also require a local feature drive and reviewed screenshots as described above.
- Resource amounts next to a player action are icon-first. Build and upgrade prices, production rates, trader offers, construction and demolish prompts, training costs, and the shortage or result lines beside those actions show the game's pixel-art resource icons (`RoundHudStyle.texture("log")` for wood and `RoundHudStyle.texture("stone")` for stone, the same stickers as the resource HUD) plus digits. Do not write resource words such as "wood" or "stone" in those labels, and do not use a system emoji font. Compact forms such as icon-plus-digits for a price and icon-plus-`+1/min` for a rate are the default. Accessibility names may still use words. Tuning field names, code identifiers, and flavor text that is not next to an action are out of scope.
- Only in-world popups anchored to game objects use the shared anchored tooltip (Style C): a bubble with inset padding, a tail aimed at the target, and viewport clamping that flips the side or tail near edges. Action buttons stay fully inside both the popup and the viewport at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920. Do not add new full-width flush panels for world-floating menus. Every object-anchored popup must be covered by the popup button-bounds check. Can't-afford actions stay visible and dimmed. Resource amounts on those popups follow the icon-first rule above. See [In-world popups](docs/world-popups.md). Game and system menus (Pause, Settings submenus, quit confirmation, main menu, Worlds, Admin panels, and Tuning) keep their pre-rollout styling and must never use the white Style C card. Map-targeting modes use screen-edge strips for instructions, costs and refusals, including long-press hints. Keep the map target clear and keep Cancel, Rotate, Place and Position reachable. HUD chrome and radials are out of scope.
- Roadmap and epic trackers follow [docs/issue-trackers.md](docs/issue-trackers.md).
- New map placeables, including buildings, walls and markers, start with their preview centered on screen. Dragging anywhere on the playfield moves the preview by the drag delta. The preview never snaps under the finger.
- Regenerate static sprite shadows with the [shadow asset workflow](docs/shadows.md).
- Ground shadows, casts, decals and similar per-structure overlays use shared static textures keyed by structure type and rotation. Per-instance texture generation is prohibited except for a small, cached set of edge or special-case variants. Explain the exception and cache key in the pull request.

## Writing netcode stress scenarios

Fix the world seed. Wait on explicit host or peer state with a bounded
timeout. Keep timing-based settling out of stress scenarios. A free UDP port
may be chosen randomly. Keep existing screenshot-drive settle allowances
local to those drives.

## Test rules

1. Test at a seam through player input, a two-peer scenario, the CLI, or a module's public functions. New tests never touch members starting with an underscore. `tools/test_lint.py` ratchets private access counts by file and member.
2. Take expected values from literals, fixtures, or goldens. Never re-run the production formula to get an expected value.
3. Delete lower-level tests superseded by a seam-level test in the same PR.
4. Assert each behavior at one layer (unit, peer scenario, or drive) and name that layer on its feature page.
5. Justify over 200 added test lines for one feature in one line in the PR. Stay within the file budget and keep the tests/game line ratio from rising.
6. Rewrite a test at a seam or delete it if it changed with its production file in three or more of the last 100 PRs.
7. Update goldens only through their generator command. A missing baseline fails.
8. Limit stress reruns to timing-sensitive peer paths with a written sync invariant, bounded waits, and no sleeps.
9. Show the new test failing on the old code before fixing a bug.
10. Update the verify-flagoria page and drive for gameplay PRs. Drives use real input only, with no teleporting or manual ticking.

## Stacked pull requests

Branch from and target main by default. Stack only when unavoidable and at
most two pull requests deep. Name the parent PR and explain why the child
cannot wait in its description. After the parent merges, retarget the child
to main, then merge the latest main into the child and push normally. An
import-only change must stay in its own PR.

## Human in the loop

Once native auto-merge is enabled and all five checks above are required in
branch protection, off-chat automation picks up small, focused `ready` issues
filed by the maintainer account configured in `tools/issue_triage.py`. Use a
same-repository branch targeting main and link the issue in the pull request.
Eligible pull requests land through native GitHub squash auto-merge after all
required checks pass on the current head and review threads are resolved.

Use the maintainer’s merge pipeline for other pull requests. Significant
decisions, architectural or design calls, and `needs-decision` items require
explicit maintainer review and sign-off before merge. If a task conflicts with
an earlier design decision or repository rule, name the conflict in a pull
request comment, apply `needs-decision`, and wait for explicit approval or a
waiver.
