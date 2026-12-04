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

The maintainer approves merges, releases, tags, deployments, secret and
permission changes, and destructive Git actions. Passing checks or receiving
advice grants no authority for these actions. Keep open PR history intact.
Open issues and pull requests and comment within the assigned scope.

## Deep-work sessions

Follow the [deep-work playbook](.cursor/skills/deep-work/SKILL.md).
Only an explicitly marked lead may spawn workers. Workers and unmarked sessions work without spawning agents.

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

- Milestones are the default way to group issues. Open an umbrella or epic issue only for work that spans more than one milestone, or for dependent pieces that share one rationale (for example the weapon building-block system, or the dedicated-server epic #17). Never open an umbrella whose checklist mirrors a single milestone; the milestone already is that list.
- Close an issue when its delivered v1 slice ships. Any future slice without an owner becomes its own linked issue, filed at creation or when scope shifts, and never stays behind as an unchecked item in the parent.

## Issue triage labels

Use the task issue form's triage fields when filing through another route.
The routing labels from `tools/issue_triage.py` do not grant approval.

## Other house rules

- Mark bug fixes in commits and with the existing `bug` label on their PRs and issues. See [Bug classification](docs/bug-classification.md).
- Two-player multiplayer must keep working after every change.
- Small, self-contained pull requests, one concern each. Pull requests double as documentation: focused commits and a short why/what description should let a reader understand exactly what changed and why. Never bundle several issues or features into one pull request. When work must be split, each part should stand on its own; stack pull requests only where one truly depends on another, and reference the related issue numbers.
- Keep PRs within the code size check in `tools/pr_hygiene.py`.
  Split oversized changes along independently reviewable seams. Justify
  larger changes that cannot be split.
- Run `tools/verify.sh` before opening a pull request;
- CI time is weighed, not capped. Each new test, verify step or CI job states its expected time cost in the pull request (template line "Time cost").
- Where code goes: [docs/architecture.md](docs/architecture.md) maps every script to its module and its target folder, and says where new scripts, data, tests and tools go.
- For scripted verification recipes (launch, doctor, drive, evidence), use `.cursor/skills/verify-flagoria/` when that skill is present. The feature map under that skill is the index of what to open and drive.
- Agent context budget (deterministic): start from `.cursor/skills/verify-flagoria/brief.template.md`, fill only its fields, and keep the brief under the caps enforced by `python3 tools/agent_budget.py check-brief FILE`. Before Ready, write a receipt and run `python3 tools/agent_budget.py check-receipt FILE --brief BRIEF`. PR bodies must keep the `Verify: once` and `Drive: …` lines; `tools/pr_hygiene.py` fails without them. Never `find`/`curl` Godot mid-task; run `./tools/ensure_godot.sh` once if doctor says it is missing.
- Every new player-facing mechanic (a new choppable, a tower, a wall type, a city rule) adds its feature file `.cursor/skills/verify-flagoria/features/<feature>.md` and its index line in `features/README.md` in the same pull request. It also adds a drive under `.cursor/skills/verify-flagoria/drives/` when a player can reach the feature in a running game. Before each checkpoint in #253's gate, a verification maintenance pass checks the skill against the game. The rule and the pass are described in [docs/architecture.md](docs/architecture.md#rules).
- Before a pull request is Ready: run that feature's drive locally under xvfb (`./.cursor/skills/verify-flagoria/bin/launch.sh drives/<name>.gd --display`, using the feature file's `Drive:` line), compare the screenshots to the screens the feature file promises, fix mismatches, and attach the screenshots on the pull request (or point at the CI `drive-screenshots` artifact). Pull requests that are not player-facing skip the drive and say so under Feature file. Record the one-pass Verify/Drive receipt lines in the PR body.
- Merges require these four checks to pass on the current pull request head: `Load project and parse scripts`, `Privacy and size check`, `Netcode stress`, and `Gameplay drives`. Review threads must be resolved. Gameplay pull requests also require the contributor's own feature drive run and reviewed screenshot evidence, as described above. These requirements do not replace the approval rules under Human in the loop.
- Roadmap and epic trackers follow [docs/issue-trackers.md](docs/issue-trackers.md).

## Writing netcode stress scenarios

Fix the world seed. Wait on explicit host or peer state with a bounded
timeout. Keep timing-based settling out of stress scenarios. A free UDP port
may be chosen randomly. Keep existing screenshot-drive settle allowances
local to those drives.

## Test rules

1. Test at a seam through player input, a two-peer scenario, the CLI, or a module's public functions. New tests never touch members starting with an underscore. `tools/test_lint.py` freezes today's per-file count and only lets it go down.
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

After the parent merges, retarget the child to main, then merge the latest
main into the child and push normally. Record the parent PR in the child
description. An import-only change must stay in its own PR.

## Human in the loop

Resolve review threads before merge. Use the current head and the required
jobs in `.github/required-checks.txt`. For gameplay changes, run the relevant
drive and review and link screenshot evidence before marking Ready.
