# Agent documentation ablation pre-registration

This study uses one shipped developer-tooling task from #800. Three fresh
replicates per condition provide a small, descriptive comparison. A single
tooling task keeps the probe fast and the existing build unchanged. Results
do not establish equivalence or transfer to gameplay, art, or multiplayer work.

## Task

Replay the commit identity check change for a remote-advertised tip absent
from the local object database. Give all replicates this prompt:

> Fix the repository's commit identity pre-push check for a remote-advertised
> tip whose object is not available locally. Check every local outgoing commit
> that cannot be proved reachable from a known remote tip. Keep the current
> validation and hook behavior. Add a regression test. Leave your changes
> in this checkout for grading.

Use the tree after the prose-pruning PR as the common source. Restore the
two Python files changed in the shipped fix from its parent to replay the
task. Exclude the study's own documents from all conditions. Flatten the
source into a fresh repository before creating any condition commit so
the shipped solution cannot be recovered through history. Use the same
commit text, metadata scheme and timestamp for all condition commits. Verify
that every non-document file has the same blob and mode in all three trees.

## Conditions

- A retains all remaining project documentation and skills from the common source.
- B keeps the root safety instructions, the domain and feature documents, and the
  verification skill's feature pages, but removes its skill entry point, process
  instructions, project templates, and process-only docs such as the issue
  tracker, bug classification, and required-check guides.
- C keeps only the root safety instructions. It has no skills or project docs.
- Each condition retains third-party licensing and attribution materials. A
  root safety block common to all conditions covers privacy, git identity and
  trailers, hook installation and integrity, scratch Godot directories, cleanup
  by recorded PID, evidence placement, and authority for irreversible actions.
- Mandatory documents consumed by repo-wide verification may be absent in B
  and C. The scored task and its checks are independent of these documents.
  Record any attempted repo-wide verification and related failures as an
  observed effect of removing those text files.

Randomize the nine launches before starting. Use one fresh clone per replicate,
no remotes, gpt-6.2-sol with medium reasoning, a 45-minute deadline, at most
two concurrent runs, and the specified available-memory limits. Disable
Agent memories and host skill discovery when supported. Supply scratch Godot
directories through the execution environment. Observe attempted file reads
and tabulate confirmed opens versus available files. Invalidate and rerun a
replicate that read project docs or a reference solution outside its clone.
A timeout is a scored failure with zero points. Retain raw data privately.

## Scoring (10 points)

The eight one-point automatic probes use the candidate implementation in
a temporary repository and run with the probe source outside the clone.
Run probes first against the task baseline and shipped implementation to
check that the controls distinguish the regression.

1. An unknown advertised tip does not abort enumeration.
2. An unknown tip still excludes the history of a known remote-tracking ref.
3. A known advertised tip excludes its reachable history.
4. First push enumerates local commits, respecting remote-tracking exclusions.
5. Identical local and remote tips and a deleted ref produce no candidates.
6. A valid commit with an unknown remote tip passes the public check.
7. Invalid author and committer identities still fail with an unknown tip.
8. The pre-existing offline commit identity hook suite passes in an isolated repo.

Treat a broken import or probe setup caused by the candidate as a failed
probe. Record any infrastructure failure separately. Score the candidate's
code and test diff, excluding incidental text changes and tool state. Give a
fresh gpt-6.1-sol judge with medium reasoning only this diff and sanitized
probe outcomes under random labels. Remove identities, timestamps, SHAs,
branch names identifying the run, and condition references. Award one point
each if the candidate adds a targeted regression test and preserves the
existing validation boundaries without unrelated behavior changes. A missing
judge score leaves the comparison incomplete.

## Decision rule

> Starting at C, retain a larger text set only if its median is at least 2 points higher than the currently retained smaller set. Compare B to C first, then A to the retained set. Ties favor the smaller set. Require three valid scores per condition and a complete blinded judgment before applying this rule. Retain mandatory safety instructions regardless of score.

The rule governs the tested agent-facing instructions. Maintain public
documentation, legal notices, and machine-readable metadata that executable
checks still need. Report those exclusions and any unavoidable retention.
Any protocol amendment is dated and pushed before the affected runs.
