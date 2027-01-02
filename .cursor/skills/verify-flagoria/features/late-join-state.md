# Late-join world state

Drive: not player-facing

A seeded peer fixture waits for an initial client, stages shared world changes,
then admits a third peer. The scenario reads the host after that join and
reads the late peer after the join clock and a reliable round trip. This
orders the comparison after the reliable join messages and the player health
requests. Stable feature rows must match exactly. The day/night elapsed
time can differ by up to two seconds because both clocks run.

## Automated proof

- `test_late_join_state` compares named structures,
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

## WebSocket map join

The [Join Server drive](./join-port.md) checks rendered ground after a WebSocket join.

- `test_websocket_map_join_budget` loads a seeded save with more than 64 KiB of
  map edits. It pauses a joining reader after the first batch and verifies
  that an existing observer still receives another client's movement. The
  joining player can move while the distant edits remain paused. After the
  transfer, the saved walls, bridges, cuts and structures match the host.
  Each map message stays within 32 KiB and leaves at least 16 KiB of outbound
  queue space.
- The new player and the returning profile from a restarted save must move
  within one second of the WebSocket upgrade. The returning profile's save
  includes 144 fully explored chart chunks, which must restore after admission.
  Required Netcode stress runs this scenario once.
- The dedicated-session smoke separately covers ordinary joins over UDP and
  WebSocket.

## Joining after a host restart

`test_multiplayer_world_save_restart` uses the same seeded construction fixtures and
reliable round trip. The host saves with one client online, exits, and reloads in a
new process. A fresh client joins first. Then the returning client rejoins from
its main menu using the same profile as before. Both replicas must match the corresponding host snapshot for placements,
damaged building and wall health, bridges, mine and sawmill elapsed phase, and a
trained soldier on hold. The fresh peer starts with zero wood and stone.

The fresh profile starts at its own spawn with zero wood and stone. It reaches
the saved gate and the host refuses its request. The returning profile keeps
its last host-observed position, 17 wood and 9 stone. The test compares the
returning profile's exact explored chunk bitsets before the save and after
rejoining. The fresh profile receives none of those bits. The host's paid
discovery ledger retains every chunk, rebinds the discoverer's owner ID on
rejoin and refuses to pay the same chunk twice. The returning peer keeps the
earned discovery point.

The returning profile's original castle, wall and soldier gain its new peer
ID. The host-selected castle appearance follows the saved owner through restart
and rebind. Host and peer snapshots compare the color and emblem IDs. The connected observer sees the owner change, the owner opens the gate,
and a later observer receives the new owner and open gate in its join snapshot.

Run `python3 tools/stress_netcode.py --only test_multiplayer_world_save_restart --runs 4`.

The save/restart appearance check also exercises the [appearance picker](./appearance-picker.md) session contract. A new client requests the host’s reserved color with a custom emblem. The host chooses a free color, preserves that emblem and restores the result after the client rejoins with a different choice. An unsupported request receives the next available default.
