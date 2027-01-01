# Netcode stress

The required **Netcode stress** check runs `test_dedicated_session_smoke` (UDP), `test_dedicated_websocket_session_smoke`, and `test_dedicated_websocket_home_respawns` on each pull request and push to main. Each scenario has its own 90 s wall-clock budget. It also runs `test_websocket_map_join_budget` once and records the scenario time alongside the required job duration.

The [nightly workflow](../../../.github/workflows/netcode-nightly.yml) also runs on manual dispatch. The [stress runner](../../../tools/stress_netcode.py) discovers tests that start separate Godot processes. CI uses that same list to omit them from **Load project and parse scripts**. Nightly shards publish logs from failing runs as artifacts.

Use the [netcode test guidance](../../../tests/README.md#writing-netcode-stress-scenarios) for seeded, bounded scenarios.

## Dedicated home capacity

The required **Netcode stress** summary records the two-seat admission and refusal in the `test_dedicated_websocket_session_smoke` row. The summary for the **Nightly netcode shard** job in `netcode-nightly` records one eight-seat admission run per night in the `test_dedicated_home_capacity_wide` row. In each summary, **Worst (s)** measures the full scenario, including peer startup and cleanup.
