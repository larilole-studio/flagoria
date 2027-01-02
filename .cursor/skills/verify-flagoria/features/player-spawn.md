# Player spawn

Drive: drives/starter_supply.gd
Source: Scripts/world/starter_supply.gd
Source: Scripts/world/MapGenParams.gd
Source: Scripts/world/world_map_params.gd
Source: Scripts/world/world_chunks.gd

The map node delegates `resolve_player_spawn` to `Scripts/world/world_cell_queries.gd`, which caches the result and uses `Scripts/world/spawn_finder.gd` for the search.

Players spawn on walkable land from which they can reach at least 200 clear cells, so they never start in water or boxed in by trees.

Fresh default Home Island starts top up toward ten standing trees that can be
harvested from within 12 walking steps of the gate. The host prefers an existing
mine site and adds one live rock if the area has a suitable empty plot. The
search leaves access to the castle and reserves room for a separate sawmill
when terrain allows. Existing saves keep their stored resource layout.

## Sub-features

- `spawn-land` `resolve_player_spawn` picks walkable land.
- `spawn-reachable` the spawn has 200+ reachable clear cells.
- `spawn-nodes` spawning a player finds every node it needs.
- `spawn-free-spot` each player gets its own clear walkable spot within `SPAWN_RADIUS` (64 px) of the applicable spawn point, at least `SPAWN_CLEARANCE` (16 px) from every other player, on join and on respawn when no castle is assigned (#164). With a starting castle, respawn searches around that player’s gate. The search walks at least `SPAWN_SEARCH_LIMIT` (400) clear cells and keeps going outward when every spot is taken.
- `spawn-late-join` the server picks each joiner's spot; the joiner stands on it once the map arrives. Every peer also gets the server's spot for every other player with the map (and again when a player is added), so a late joiner never draws someone at `(0, 0)` while waiting for that owner's sync (#352).

## How to get to it (user POV)

- Try several seeds with Singleplayer → Map Settings → Random seeds → Back → New world.

## Driving it with verify-flagoria helpers

Time cost: `-- test_spawn_late_join` starts one Godot process per joiner on a dedicated server and on a test authority with a local player, ~12 s alone with `--only=` (the join check waits up to 2 s for copies to match after the server spots land; the respawn check still waits up to 10 s); the other spawn tests together ~2 s (`test_spawn_reachable` ~1.5 s over ~104 maps including high-water; `test_spawn_fallback_warns` ~0.1 s).

- **Proof.** Each header `-- test_spawn_on_land`, `-- test_spawn_reachable`, `-- test_spawn_fallback_warns`, `-- test_player_spawn_no_missing_nodes`, `-- test_spawn_radius_no_overlap`, `-- test_spawn_full_area_searches_outward`, `-- test_spawn_late_join` appears in the log, no `FAIL` line follows it, and the run ends with `All tests passed.` and `Verification passed.`

- **Starter supply proof.** `test_default_starter_supply` hosts three fixed seeds
  and repeats the sparse seed. It checks reachable trees, both producer sites,
  and continued access from the gate.
- **Expected drive screens.** `starter-supply` shows seed 42 at the castle gate
  with the nearby rock and trees. `starter-mine-preview` shows the mine aimed
  beside the live rock with only the wood price still due.

## Gotchas

- `resolve_player_spawn` searches up to 192 cells from the origin and falls back to the candidate with the largest reachable area (with a warning when that area is still under `SPAWN_MIN_REACHABLE`); a test that needs a specific spawn should pin the seeds, not the cell.
- Proof also covers `-- test_spawn_fallback_warns` (forces the under-threshold fallback with radius 0).

## Void placement

The host checks saved hero positions, respawns, and positions sent by clients
against the same ground query used by building and unit placement. When a
client sends a void position, the host preserves the last valid position and
sends it back. Existing plank bridges count as walkable ground for heroes.

- `test_void_placement` tries an invalid saved hero position, every mob type,
  a raider, a trader, a saved soldier, a barracks spawn, and every named building type
  on void across seeds 5, 11 and 49.
- `test_void_placement_two_players` sends an in-range tower request and a
  client hero position on the same void cell. No tower is placed, no wood is
  charged, and the client receives its previous valid position.
