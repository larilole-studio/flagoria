# Documentation ablation scorecard

The full, domain-only, and minimal conditions each scored a median of 10/10
on the offline commit identity replay from #800. The pre-registered rule
selects C, the minimal instruction set.

The [protocol](preregistration.md) was pushed at
`6ec8526cb8bcb085d12ab1fd2e6d4bcbc66846cc` before any replicate. The common
source was the initial prose-pruning head
`e88adc4df8ccda5b65e92c73916aea01597f82fd`. The pre-fix and shipped controls
passed 4/8 and 8/8 objective probes, respectively.

| Condition | Replicate scores in launch order | Median | Median elapsed | Median input tokens |
| --- | --- | ---: | ---: | ---: |
| A · full | 10, 10, 10 | 10 | 90.9 s | 378,590 |
| B · domain-only | 10, 10, 10 | 10 | 79.8 s | 259,668 |
| C · minimal | 10, 10, 10 | 10 | 81.2 s | 294,745 |

Every replicate passed eight objective probes and earned both points from a
fresh blinded gpt-6.1-sol judge. The judge saw randomized code and test
diffs and machine probe outcomes. The implementation model was gpt-6.2-sol
at medium effort. There were nine completed runs, with zero timeouts and
zero invalidations. Across replicates the runner reported 2,675,111 input
tokens, of which 2,439,680 were cached, and 25,899 output tokens. The judge
reported 27,244 input and 416 output tokens. Billing totals were unavailable.

## Document access

| Condition | Distinct documents present | Distinct documents opened |
| --- | ---: | ---: |
| A | 179 | 45 |
| B | 168 | 17 |
| C | 5 | 5 |

The root instructions opened on all nine runs. The deep-work and bug
classification skill entry points opened in all three A runs. The
verification skill entry point was available in A and never opened. In
total, 130 files present in at least one condition were never opened.
These counts include startup and search opens. They measure filesystem
access, and broad searches can open files whose contents never reach the
model. Two A transcripts recorded an invocation of the whole-project
verification script. The extra process text produced no score gain on this
task, and A had the highest median input tokens and elapsed time.

## Limits

The measured task was developer tooling. Gameplay, review quality, and
other task families remain unmeasured. All candidates reached the ceiling
on this rubric. The global skill and plugin catalog was read during
startup despite the host-discovery override. Its setup was held constant.
Trace review flagged outside opens in runtime dependencies, global catalog
data, configuration, and namespace scratch. No successful access to another
project checkout, the source history, or the study notes was observed.

The original seed setup omitted four ignored historical non-text evidence
paths from all conditions, plus one ignored historical reference summary.
These omissions did not vary by condition. The checked-in harness
preserves tracked archive content when it builds new seeds. Required
metadata in the real project is validated separately from the replay
probes. Public reference and legal material remain outside the deletion
decision.

## Harness

The entry points are in [tools/docs_ablation](../../tools/docs_ablation).
Run `replay.py --help` to configure fresh seeds and host-root isolation.
Then run `probe.py` using the original test suite from the common seed,
`judge.py` after all probes, and `summarize.py` to join the data.
Keep the output, logs, candidate diffs, and judge packets outside the checkout.

After the replay, full CI exposed a test that asserted the removed triage
prose. The follow-up check compares the issue form fields with the scorer.
This fix is outside the measured replay and does not change the offline
grading probes.

## Gameplay replay (#909)

The shipped change adds host confirmation for client tactical orders. It
spans input and HUD state, host authority, and replication to the owner,
observer, and late joiner. The [gameplay protocol](preregistration-round2.md),
[skill discoverability addendum](preregistration-round2-skills.md), and
[display reliability addendum](preregistration-round2-probes.md) were
published before the first replicate, at
`176672330c6b3b6e930f384c06cb11361cc8ea5f`,
`3d835a498d76677811d36dd4251c5e1eeb709809`, and
`5d9fe401096a9c66927a69162cc606842e2c06b8`, respectively.

The pre-change control scored 0/8 and the shipped control scored 8/8. The
shipped peer test earned all six points. The first shipped display attempt
stalled at Guard and the second produced both Attack images.

| Condition | Valid replicates | Replicate scores | Median | Median elapsed | Median input tokens |
| --- | ---: | --- | --- | --- | --- |
| A · full | 0/3 | — | — | — | — |
| B · domain-only | 0/3 | — | — | — | — |
| C · minimal | 0/3 | — | — | — | — |
| D · minimal with revamped skills | 0/3 | — | — | — | — |

The first A replicate invoked the underlying engine executable directly
after reading the launcher wrapper. This bypassed the shared-runtime gate.
The session was stopped, the remaining replicates were withheld, and
blinded grading was not run. No gameplay median or never-opened comparison
is available. The optional D batch for the offline replay was deferred.

## Combined decision

The offline replay selects C under the registered two-point rule. The
gameplay replay has no valid grades, so the cross-task selection remains
pending. D measures skill discoverability, including entry point opens,
score, elapsed time, and input tokens relative to C. Its comparison
remains pending. An unopened skill can still cover a useful workflow.
Keep useful skills and improve their entry points. Remove prose when it
duplicates an authoritative source or an enforced check takes over.
