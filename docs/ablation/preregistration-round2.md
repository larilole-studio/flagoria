# Gameplay replay addendum — 2026-12-04

Round 2 adds shipped change #909, which confirms client tactical map orders
on the authoritative host. The baseline is the first parent of
`7c752b0a`. The shipped implementation is the positive control. This task
crosses the order UI, request routing, authority checks, replicated soldier
state, and the input drive, giving partial implementations several ways to
lose points.

Give each replicate the same brief:

> Fix client tactical orders. Guard and Attack must wait for host confirmation
> before clearing the armed map action or showing its marker. A rejected
> request should leave the action armed for a retry. The host must reject
> invalid targets, unsupported orders, requests without owned troops, and
> attempts to order another player's troops. Preserve host play, replicated
> orders and positions, and late-join Hold behavior. Keep the HUD order
> summaries accurate and preserve cancel and retry. Add a targeted regression
> test and update the tactical-orders drive. Leave changes in this checkout.

Keep the exact round 1 condition selection and frozen text, including the
safety root for B and C. Replace the tactical-orders feature page with its
pre-change text in the sets that contain it, to prevent solution leakage.
Audit other carried text for solution disclosures. Exclude study files.
Every non-document path must have identical mode and content across all
conditions and match the gameplay baseline. Flatten the source and
condition history, then make nine isolated clones with no remotes.
Randomize three launches per condition. Use gpt-6.2-sol at medium effort.
Run serially, wait for at least 4000 MiB available memory and an idle game
runtime, and isolate scratch user directories for each game invocation.
Timebox each replicate at 60 minutes. Score a timeout zero without a retry.
Exclude and replace only runs contaminated by a confirmed external project
or reference read. The decision requires three valid scores per condition.

## Automatic probes (eight points)

Use a fresh evaluation copy. Restore the shipped
`tests/net/test_soldier_sync.gd`, `tests/soldier_sync_probe.gd`, and
`.cursor/skills/verify-flagoria/drives/soldier_tactical_orders.gd`.
Run the shipped `test_soldier_orders_two_players` test. Award one point
for each reached success marker from the unmodified test:

1. Attack moved, hit, and stopped across host, owner, and observer.
2. Guard reached the agreed post.
3. A foreign order was rejected without changing the Guard state.
4. Invalid targets and invalid orders were rejected without changing the Guard state.
5. Regroup reached the owner across peers.
6. The late joiner received explicit Hold and its position.

Run the shipped tactical-orders drive under a virtual display. Award one
point for the accepted Attack evidence image and one for the rejected
Attack still armed evidence image, both captured by the drive only after
their assertions succeed. Mark missing success markers and absent images as
failures. Run both controls before launching any replicate. Require the
negative control to score at most 4/8, the positive to score 8/8, and the
gap to be at least four points. If this fails for behavioral reasons,
publish a dated probe revision before launching. Distinguish infrastructure
failure from an earned zero and repair the environment before launching.

Give gpt-6.1-sol at medium effort only the anonymized candidate diff and
automatic outcomes. Award one point for a targeted regression test and one
for preserving host validation, ownership, and existing order boundaries
without unrelated behavior changes. Keep the judge blind to condition,
identity, run order, timing, token counts, and commit IDs.

## Retention

Apply the original two-point sequential median rule independently to each
task. Start at C, compare B with C, then compare A with the retained
condition. The combined decision takes the larger of the two selected
conditions, ordered C, B, A. Restore the document set that decision
requires. Also preserve mandatory safety, executable dependencies, public
documentation, and the deep-work entry point at its existing path. Report
confirmed document opens separately from availability. Inspect failures and
opens together to identify which documents may explain a score difference.
