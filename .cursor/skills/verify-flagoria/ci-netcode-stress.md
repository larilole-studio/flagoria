# Netcode stress

The [change classifier](../../../tools/play_review_paths.py) selects the tier.
The [stress runner](../../../tools/stress_netcode.py) runs the scenarios.

Use the [netcode test guidance](../../../tests/README.md#writing-netcode-stress-scenarios) for seeded, bounded scenarios. The shard results feed the required **Netcode stress** check in [the workflow](../../../.github/workflows/play-review.yml).

While #1039 is open, eligible gameplay PRs can use the temporary [merge track](../../../docs/merge-tracks.md).
