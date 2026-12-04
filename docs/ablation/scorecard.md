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
