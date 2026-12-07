# Documentation ablation scorecard

The full, domain-only, and minimal conditions each scored a median of 10/10
on the offline commit identity replay from #800. The pre-registered rule
selects C, the minimal instruction set. The gameplay replay also selects C
under the registered rule. Its low scores reflect a limit of the frozen
probes described below.

## Offline tooling replay (#800)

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
| D · minimal with revamped skills | Deferred | — | — | — |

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

This task measured developer tooling. All nine candidates reached the
ceiling on its rubric. The global skill and plugin catalog was read during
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

The replay covers host confirmation for client tactical orders, including
the HUD, authority checks, and replicated behavior. The [gameplay
protocol](preregistration-round2.md), [skill discoverability
addendum](preregistration-round2-skills.md), and [display reliability
addendum](preregistration-round2-probes.md) preceded the original candidate
batch.
The pre-change and shipped controls scored 0/8 and 8/8. The shipped control
passed all six peer probes and produced both Attack images on its second
display attempt.

The [runtime isolation](preregistration-round2-isolation.md),
[command sandbox](preregistration-round2-command-sandbox.md), and
[broker transport](preregistration-round2-broker-transport.md) amendments
preceded the corrected batch. The harness excluded three initial attempts
that were aborted during isolation work. Later, the shared engine lock
printed another lane's commands into three candidate transcripts. Those
attempts were excluded under the external-read rule. The lock diagnostics
were silenced and fresh clones filled the affected slots in their
registered order. The twelve final records passed the leak audit.

| Condition | Replicate scores in launch order | Median | Median elapsed | Median input tokens |
| --- | --- | ---: | ---: | ---: |
| A · full | 1, 1, 1 | 1 | 1329.2 s | 3,118,901 |
| B · domain-only | 1, 1, 0 | 1 | 1609.8 s | unavailable |
| C · minimal | 1, 1, 1 | 1 | 831.3 s | 3,676,347 |
| D · minimal with revamped skills | 1, 1, 8 | 1 | 1786.4 s | 4,323,150 |

Eleven sessions completed and received frozen probes and a separate
blinded gpt-6.1-sol grade. The remaining B session reached its
60-minute limit and scored zero. Its transcript has no completed-turn
input count, so the B median is unavailable. Elapsed time includes time
waiting for the shared engine.

Only one candidate, in D, earned objective points. It passed all six peer
probes. Both attempts at the display drive stopped at Guard before the
scored Attack images. The frozen probes required the shipped
`map_order_result` signal. The task brief described the behavior without
specifying that interface. Several probes therefore stopped at interface
errors before reaching their assertions. Candidate compilation errors
also prevented some assertions from running. The control gap establishes
that the rubric distinguishes the two registered controls. The candidate
scores measure compatibility with the shipped suite and provide limited
evidence about alternative implementations.

## Combined decision

The sequential two-point median rule selects C on each task. The combined
decision therefore selects C for prose. The replay produced no evidence
requiring additional prose restoration. Keep the three revamped skills,
their supporting guidance, and the established deep-work path. A file
open alone does not establish that its contents affected a result.

## Skill and document opens

| Skill | A opens | D opens |
| --- | ---: | ---: |
| deep-work | 3/3 | 3/3 |
| bug-classification | 2/3 | 3/3 |
| verify-flagoria | 3/3 | 3/3 |

The gameplay replay recorded at least one open for each of the 179
documents available in any condition. All 130 documents that were
unopened in the offline replay were available and opened at least once
in gameplay. Counts include startup and broad searches.

D tied C at a 1/10 median. D took 955.1 seconds longer and used 646,803
more input tokens at the median. The optional D batch on #800 was
deferred as registered.
