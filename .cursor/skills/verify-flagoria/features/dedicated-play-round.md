# Dedicated multiplayer round

Drive: drives/dedicated_play/play_client_a.gd
Source: flagoria_main.gd

Also driven by: `drives/dedicated_play/play_common.gd` (shared setup for the three launches below).

Two clients join a seeded world through the dedicated `-- --server` entry point used by the Docker image. The scripted round covers cutting, sword combat, bridge construction, mine production, barracks training, soldier orders, tower capture, demolition and a client reconnect.

This is not the listen Host/Join pair. That pair clicks Host and is [Two-player Host/Join](./two-player-host-join.md). These drives click Join against a dedicated server.

## Sub-features

- `ds-round-spawn` the dedicated host's player list has no `1`, and each client sees the other client's player.
- `ds-round-cut` A cuts one tree or bush through the normal chop. A's wood goes up by that plant's yield. B's wood stays 0, because inventory is not synced. Both clients' maps drop the plant and record the cut.
- `ds-round-hit` A swings at one mob the server spawned inside the spawn chunk. Both clients see that mob hurt and then dying.
- `ds-round-build` A places a plank bridge, a mine, a barracks, a tower and a wall. The server applies the placements, mine payout and training.
- `ds-round-orders` A orders the soldier to Hold, B captures the tower, and A demolishes the wall. Both clients observe each change.
- `ds-round-reconnect` A rejoins with a new peer ID and retains its position, inventory, structures and soldier. Both clients and the server compare their shared round digests.

## How to get to it (user POV)

- One process: `godot --headless --path . -- --server` (or the server drive below, seed 5).
- Two others: Enter `localhost` and press Join to connect on UDP `9786`. Chop a plant near spawn, then swing at the nearest mob.

## Driving it with verify-flagoria helpers

Preconditions: `doctor.sh` exits `0`. Nothing else is using UDP 9786. Time cost: 27.1 seconds worst across four concurrent runs, within the 60-second per-run stress budget. The three-launch drive keeps the server up for 110 s so both clients can finish.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=dedicated_play_round`. Three passes before Ready: `python3 tools/stress_netcode.py -n 3 --only=dedicated_play_round`.
- **Proof.** The runner reports each agreed action and ends with `PASS test_dedicated_play_round` after the reconnect. It checks the stump, resource payout, mob hurt and death, both bridge cells, all placements and production, soldier owner and Hold state, the captured tower, and the removed wall. It compares the final shared state with the state before the reconnect using the returning client's new peer ID.
- **Drive (three launches, not run in CI).** The drives live in `drives/dedicated_play/`, which `verify-drive.yml` does not start alone. Seed 5 puts a bush and a slime in the spawn chunk. Start the server, then B, then A, each with its own launch:
  ```bash
  bin/launch.sh drives/dedicated_play/play_server.gd --seed 5 &
  sleep 4
  bin/launch.sh drives/dedicated_play/play_client_b.gd --display &
  sleep 4
  bin/launch.sh drives/dedicated_play/play_client_a.gd --display
  wait
  ```
  Each client snapshots `joined`, `after-cut`, and `after-hit`.
- **Screens.** Both clients show two heroes and no server hero. After the cut, the plant near spawn is a stump and A's wood has increased. After the hit, the mob is hurt or gone on both clients.

## Gotchas

- The dedicated host decides the cut from the generated map, so it does not need a drawn chunk or a starting castle. Do not treat a listen-host smoke as this round.
- B does not see A's wood count. The yield is A's inventory. The shared observation is the plant leaving the map.
- A mob outside the spawn chunk is out of scope. Seed 5 keeps the target inside the chunk the clients generate around themselves.
