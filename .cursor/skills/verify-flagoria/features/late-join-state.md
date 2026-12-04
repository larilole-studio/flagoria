# Late-join world state

Drive: not player-facing

A seeded listen host waits for an initial client, stages shared world changes,
then admits a third peer. The scenario reads the host after that join and
reads the late peer after the join clock and a reliable round trip. This
orders the comparison after the reliable join messages and the player health
requests. Stable feature rows must match exactly. The day/night elapsed
time can differ by up to two seconds because both clocks run.

## Automated proof

- `test_late_join_state` compares named structures, generated building pieces,
  active mine and sawmill production, placed planks, damaged walls and solved
  junctions, tower placement, damaged building and player HP, a trained soldier
  on hold, flag capture progress, aged tree and bush cuts, night state and
  tuning overrides. Host production must
  deliver both resources before the late peer joins. Production payout
  timers and inventories are host or owner state. The replica check covers
  the visible producing state.
- Run `python3 tools/stress_netcode.py --only test_late_join_state --runs 4`.
  A mismatch prints the feature name and both sets of rows. A successful
  comparison prints the SHA-256 digest for each feature.
- Time cost: about 7 seconds in `tools/verify.sh` and per stress repetition.

## Joining after a host restart

`test_multiplayer_world_save_restart` uses the same seeded construction fixtures and
reliable round trip. The host saves with one client online, exits, and reloads in a
new process. The returning client rejoins from its main menu, then a fresh peer
joins. Both replicas must match the corresponding host snapshot for placements,
damaged building and wall health, bridges, mine and sawmill elapsed phase, and a
trained soldier on hold. The fresh peer starts with zero wood and stone.

The returning client starts at a new spawn and loses its 17 wood and 9 stone.
The save has a single host player record and the returning client connects with
a new ENet peer ID. Its old starting castle is restored under the previous ID.
The test reports differences in returning-client state as `GAP` lines so the
shared-state checks remain enforced while player persistence is tracked separately.

Run `python3 tools/stress_netcode.py --only test_multiplayer_world_save_restart --runs 4`.
