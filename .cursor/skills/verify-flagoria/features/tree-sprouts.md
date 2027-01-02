# Tree sprouts

Drive: not player-facing

Where a biome holds fewer trees than its target share, a tree sprouts on a free cell of that biome (#361). `TreeSprouts` (`Scripts/mechanics/trees/tree_sprouts.gd`) runs a pass every 5 s on the host, or alone, over the 3x3 chunks around each player. Per biome in that area the target is the smaller of `BiomeCatalog.TREE_SHARE` times its land cells and the trees the untouched map grows there; a stump counts as a tree. So only trees lost for good (a structure on their stumps) are made up, and an untouched map never sprouts. Each missing tree sprouts with chance 5 s / `regrow_delay` per pass; a regrow delay of 0 turns sprouting off. A cell is skipped under a player or a mob, on the spawn, the start castle's gate or the cell outside it, on a structure, a bridge, a plant or stump, water, or beach sand with biomes on. A pass does not visit every cell: `deficits` reads the untouched map's land and tree counts from summed-area tables per 8x8 square (built once per square, dropped when the map params change) and recounts only cells a cut, sprout, structure or bridge changed, found through an index of those cells per 8x8 square (`touch`), so a window only reads its own squares however many cuts the map holds; each square also lists its sprout spots per biome (cells where the untouched map could grow a tree), so when a tree is missing, `sprout_pass` decides how many sprout per biome, then looks only at those spots, squares in a random order, until they are placed. `due()` is called every third of a second by default and hands off to `SproutScheduler` (`Scripts/mechanics/trees/sprout_scheduler.gd`), which caps each call at 32 work units and checks the 2 ms soft budget after the first unit: it counts squares not yet counted around the players, starts a pass only on a call that finds every square of its areas counted (never on the call that counted the last one), and then carries the pass on over the next calls, square by square: for each player's area in turn, count its squares, roll the sprouts per biome, then look for spots square by square. So a fresh map, a new area or hundreds of missing trees spread over a few calls instead of costing one frame 10-40 ms. The blocked cells are gathered once per call. The host sends `apply_sprout_cells(cells)` once per call that sprouted (a small pass fits in one call), at most 500 cells each (`Interaction.SPROUTS_PER_MESSAGE`; a bigger pass goes in several) (applied only from peer 1); sprouts are `"sprout"` entries in the cut list, so saves and joining peers get them. Shares and their derivation: [biomes.md](../../../../docs/biomes.md), Target tree share.

With biomes enabled, sprout selection uses `BirchTrees` (`Scripts/world/birch_trees.gd`) and the `birch_min_chance` parameter. An eligible CONTINENTAL birch counts at its trunk cell only. The canopy is one cell north and has no collision. A birch sprouting in an already-drawn chunk paints its trunk and canopy immediately. The catalog uses the ordinary tree chop data for the trunk. See [Biomes](./biomes.md) for generation and [Chopping trees and bushes](./chop-trees-and-bushes.md) for chopping.

## Sub-features

- `sprout-target` a pass at chance 1 sprouts exactly the missing trees, more passes add none, an area still at its share after a loss sprouts none, and a chopped sprout regrows as itself.
- `sprout-seed` the host visits player windows in row order and rolls deficits in biome ID order. Each window uses the resolved altitude seed and its pass and window indices for its rolls and cell selection. The unit test `test_sprout_seeded_cells` compares exact cells across overlapping windows after extra global draws and reversed player insertion.
- `sprout-blocked` no candidate cell is under a player or mob, on the spawn cell, the start castle's gate or the cell outside it, on a structure, bridge, plant, stump, water, or beach sand.
- `sprout-cost` a cold seed-11 pass fills the three-tree deficit within a bounded number of `due()` calls, each within the scheduler's work quota. Units cover table builds, pass-window setup, square counts, and square picks.
- `sprout-sync` one `apply_sprout_cells` for a small pass (one per call that sprouted), a client applies it only from the host and then shows the host's map; a peer joining later gets the sprouts.
- `sprout-split` a pass of more than 500 cells goes out in several `apply_sprout_cells` of at most 500 (1201 cells: 500, 500, 201).

## How to get to it (user POV)

- Start a world, chop a few trees near the spawn, build a barracks on the stumps, and wait out about one regrow delay (300 s): new trees appear on free cells nearby, on every screen.

## Driving it with verify-flagoria helpers

The Netcode stress job runs `test_sprout_sync_two_players`.

- **Run.** `godot --headless --path . --script res://tests/run_tests.gd -- --only=sprouts_stop_at_target,sprouts_skip_blocked_cells,sprout_seeded_cells,sprout_pass_work,sprout_sync_two_players` with scratch `XDG_*` dirs. Two processes: `python3 tools/stress_netcode.py -n 10 --only sprout_sync_two_players`.
- **What the tests do.** `tests/mechanics/trees/test_tree_sprouts.gd` uses a fixed biome-off seed and test fort spot over chopped trees in an area short of its target, then drives `sprout_pass` directly in unit tests (`test_sprout_seeded_cells` checks repeatable cells across player order and global RNG changes, and `test_sprout_pass_work` checks the scheduler quota). `tests/net/test_sprout_sync.gd` uses `test_sprout_sync_two_players` to host a save with those trees cut through `tests/cut_sync_probe.gd` (`--place` builds the post, `PATH.regrow` turns sprouting on once a client has joined). The peer scenario compares each sprout’s saved entry and drawn cell state on the host, connected client and late joiner.
- **Proof.** `PASS test_sprouts_stop_at_target`, `PASS test_sprouts_skip_blocked_cells`, `PASS test_sprout_seeded_cells`, `PASS test_sprout_pass_work`, and `PASS test_sprout_sync_two_players (N sprouts on host, client and late joiner)`.

- **Benchmark.** After import, run `godot --headless --path . --script res://tools/bench_sprout_scheduler.gd` with scratch `XDG_*` dirs on a quiet runner. It reports slowest call times in milliseconds for the seed-11 fort fixture, crowded forts, and crowded forts with 12,000 cuts. Each workload includes a second player and a moving window after its first sprout.

- **Birch regression.** The map API test `test_birch_sprout_drawn_chunk` adds a sprout to an already-drawn chunk and checks both tiles immediately and the predicted canopy.

## Gotchas

- The tests read `BiomeCatalog.TREE_SHARE` and `TreeSprouts` through `load()`, so on a tree without them they fail with a message instead of a parse error that would hang the runner.
- The client draws all 3x3 chunks of the area before it applies the sprouts, or the cells it compares are not drawn yet.
- Counting a square costs about 0.25 ms in noise reads; a fresh 3x3 area takes about 20-24 calls (5-6 s), so the first pass after the map loads, a second player arriving or sprouting being turned on waits about that long. `sprout_pass` and `deficits` called directly still count missing squares and run the whole pass at once. A pass spread over calls counts each area once, at its start, so a cut or structure in the half second it runs is seen on the next pass.
- OCEANIC's share rounds down to 0 trees in any area, so it never sprouts.
