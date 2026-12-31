# Netcode stress

The required **Netcode stress** check runs the short dedicated session smoke on each pull request and push to main. It checks connection, movement replication, and rejoin against a real dedicated server. It also runs `test_websocket_map_join_budget` once and records the scenario time alongside the required job duration.

The [nightly workflow](../../../.github/workflows/netcode-nightly.yml) also runs on manual dispatch. The [stress runner](../../../tools/stress_netcode.py) discovers tests that start separate Godot processes. CI uses that same list to omit them from **Load project and parse scripts**. Nightly shards publish logs from failing runs as artifacts.

Use the [netcode test guidance](../../../tests/README.md#writing-netcode-stress-scenarios) for seeded, bounded scenarios.
