# Build sync (plank bridges, two-player)

Drive: not player-facing

In a two-player game a plank bridge placed by any player appears on every peer
(#297), is walkable on every peer, and spends wood only for the player who
placed it. The placer asks the host, the host decides and tells everyone, and
only the placer is charged. A player joining later gets the host's exact bridge
set with the map params. Offline and host-alone placement is unchanged
([Build placement](./build-placement.md), [Construction placement](./construction-placement.md)).
Walls and towers are requested from the host
([Walls and cities sync](./walls-cities-sync.md), [Conquest sync](./conquest-sync.md)).

## Sub-features

- `build-request` a client's Plank commit ends in `Interaction.place_planks`,
  which sends `request_place_planks(cells)` to the host
  (`Scripts/mechanics/interact/interaction.gd`).
- `build-decide` the host checks the placer is alive and within
  `REACH` + `REACH_SLACK` of every cell, writes through
  `ConstructionPlacer.write_plank` (geometry only; no floating planks), sends
  `apply_bridge(from, to)` to every other peer and `receive_spending_balance(balance)` to
  the placer. A host placing with peers connected spends through
  `ConstructionPlacer.place` then broadcasts `apply_bridge`.
- `build-apply` peers lay the same run with `TileMap.build_bridge`. Applying a
  run that is already there does nothing useful (writer returns false).
- `build-join` a joining peer gets the bridge list with the map params and
  replaces its bridges with it (`world.replace_bridges` /
  `BridgeBuilder.replace_from_host`). Live places after that arrive on the same
  reliable channel.
- `build-mode` interact mode shows the full build picker (Plank, Tower,
  Castle, Barracks and Wall) in multiplayer; nothing hides on
  connect (`BuildToolRow.MP_HIDDEN` is empty).

## How to get to it (user POV)

1. Host a game, join from a second peer.
2. Gather wood (cut trees/bushes).
3. Enter interact mode, pick Plank, drag a run on water that touches land or an
   existing plank; lift to place. Both peers see the bridge.

## Driving it with verify-flagoria helpers

Time cost:
`test_build_sync_two_players` about 8–15 s alone with `--only=` (three Godot
peers); in the Netcode stress job it is one scenario × 8 runs on the full tier.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=build_sync_two_players`, or the Netcode stress job / full `tools/verify.sh`.
- **Proof.** Header `-- test_build_sync_two_players` in the log with
  `PASS test_build_sync_two_players (...)` and no `FAIL` after it.


### Bridge and gate passage with a remote builder (#891)

Run `python3 tools/stress_netcode.py -n 4 --only=construction_passage_two_players`.
`test_construction_passage_two_players` compares tiles on both peers after every seed-11 placement and
removal. The client adds two plank runs and a branch, then removes the branch.
Both heroes walk the deck. The client places a wall run, converts the center
to its gate and walks through it. The host swings its sword at the end wall.
Both peers must show 11 HP after the first hit and the wall gone after the
fifth. A late joiner must replay the remaining deck, gate and wall tiles.

For player input and screenshots, pick an unused UDP port. From the
verification skill directory, launch the host first, wait for `VERIFY_READY`,
then launch the client using the same port:

```sh
FLAGORIA_CONSTRUCTION_PORT=24691 bin/launch.sh drives/two_player/construction_passage.gd --display
FLAGORIA_CONSTRUCTION_PORT=24691 FLAGORIA_CONSTRUCTION_ROLE=client bin/launch.sh drives/two_player/construction_passage.gd --display
```

The client screenshots show the open-water tip, joined deck, T-junction,
restored straight deck, wall, gate and hero on the far side of the gate.
The host screenshots show the same joined deck and gate from the other
peer. The host crosses the bridge before taking its gate screenshot.
Compare the tile shapes with the solo [bridge joins](./bridge-joins.md),
[bridge junctions](./bridge-junctions.md), [wall gates](./wall-gates.md)
and [gate passage](./gate-passage.md) drives.

## Gotchas

- The host debits the buyer’s ledger and sends the buyer’s resulting balance.
  `mine_production_sync` checks unfunded and funded placement, and
  `client_production_chains_late_join` checks the resulting balance on rejoin.
- Wall and tower peer sync live in [Walls and cities sync](./walls-cities-sync.md)
  and [Conquest sync](./conquest-sync.md); this file covers plank bridges only.
- Bridge join list is a flat `[x, y, atlas_x, atlas_y]` array, not the cut
  changes dictionary.
