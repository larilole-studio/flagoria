# Starting castle

Drive: drives/castle_siege.gd
Source: Scripts/world/start_castle.gd

The map node delegates `resolve_player_spawn` to `Scripts/world/world_cell_queries.gd`, which checks the gate front before searching.

Each player starts with one castle (#271): `structures/castle.txt`, a solid Compact Gatehouse with a raised plinth, three spires, and a four-step entrance. The main spire flies the team colours and the closed south gate is the capture point. `StartCastle` (`Scripts/world/start_castle.gd`, called through `Scripts/world/TileMap.gd` `place_start_castle`) places it with `StructurePlacer` next to the spawn. The land outside its gate becomes the player spawn. Singleplayer places its starting castle during world setup. A dedicated server has no local player and places no castle for it. A peer that joins gets existing castles with the map before its player is placed.

## Sub-features

- `castle-placed` starting worlds on seeds 11, 42 and 99 places one castle, owned by peer 1, with a solid footprint on land, a closed gate, and at least `SPAWN_MIN_REACHABLE` (200) clear cells reachable from outside the gate with the castle in the way.
- `castle-spawn` the player spawns and respawns on the gate-front cell with room for the full collision body.
- `castle-gate-fit` the player's collision body, moved with a physics move check, collides when moved from the gate front into the closed gate.
- `castle-search` the spot is the nearest gate front to the original spawn (ties by y, then x) within `SEARCH_RADIUS` (48) cells where `can_place_structure` gives no reason; when the nearest spot is taken it moves outward. With no spot the spawn is unchanged and there is no castle.
- `castle-default-seeds` every seed in 1..200 plus 256, 999, 3141592 and 8675309 places a castle at default Map Settings whose gate front reaches `SPAWN_MIN_REACHABLE` clear cells (#371).
- `castle-dedicated` a dedicated server places no castle.
- `castle-join-sync` a seeded peer fixture places a castle; a client that joins holds the same castle placement, every footprint cell predicts, draws and collides as on the host, and the joiner spawns next to the gate front (the host's player stands on it), on a clear cell outside the walls on both peers and where the host sees it.

## How to get to it (user POV)

- Main menu → Singleplayer → New world. The player starts just below the castle gate and can walk around the castle.

## Driving it with verify-flagoria helpers

Time cost: `test_start_castle` about 0.8 s in `tools/verify.sh` (~2.3 s alone with `--only=start_castle`, against ~1.5 s for runner start-up; the gate-fit check adds no measurable time). `test_start_castle_fits_default_seeds` about 25–35 s alone (~same in verify when that test runs); it is the #371 regression over 204 seeds. `test_castle_sync_join` (`tests/net/test_structure_sync.gd`, host and client as `tests/cut_sync_probe.gd` processes) takes about 2.8 s alone, so about 1.3 s in `tools/verify.sh`, and runs 20 times in the Netcode stress job.

- **Proof.** Headers `-- test_start_castle`, `-- test_start_castle_fits_default_seeds` and `-- test_castle_sync_join` with no `FAIL` after them.
- **Drive (fixture).** Launch `drives/castle_siege.gd --display`. Check `castle-blue` and `castle-red` for matching silhouettes, a visible main-spire flag, and coloured banner and shields. `castle-flag-dropped` shows the gate marker at zero HP. `castle-captured` shows the hero outside the gate after pressing into it and taking the flag.

## Gotchas

- The host's castle reaches a peer when it joins. The host also places a castle for that peer, outside the shared spawn, and sends it to peers already connected; a later peer receives every castle ([Castle sync](./castle-sync.md), #278). A saved world reuses an existing castle for its owner (#42).
