# Biomes

Drive: drives/biomes.gd

Source: Scripts/world/plant_picker.gd
Source: Scripts/world/MapGenParams.gd
Source: Scripts/world/sky_islands.gd
Source: Scripts/world/reed_marsh.gd

The world is split into biomes (oceanic, temperate, continental, dense archipelago; ids in `Scripts/world/BiomeCatalog.gd`) that change island density, terrain, plants and structures.

## Sub-features

- `biome-map` per-biome altitude bias and island density, Map Settings fields such as `oceanic_altitude_bias` and `oceanic_island_density` (`Scripts/world/MapGenParams.gd`; defaults are the values fixed before them, `docs/biomes.md`).
- `biome-terrain` beaches, swamps and flowers per biome. Grass banks reach into swamp and sand, and marsh banks reach into sand. `-- test_sand_fringe` checks the painted sand overlays on generated terrain.
- `biome-plants` tree and bush density per biome, including swamp scrub (bushes on dense-archipelago swamp; a save from before it loads with none), swamp trees (bushy trees on the highest-chance dense-archipelago swamp cells; a save without `swamp_trees` loads with none), cay trees (a few trees and bushy trees on OCEANIC islands; a save without `cay_trees` loads with none) and CONTINENTAL birches (two-cell trees; a save from before `birch_min_chance` loads with none).
- `biome-structures` stones cluster on oceanic and continental highlands, with sparse lowland grass deposits. Worlds saved before terrain-based placement keep their original deposits.
- `world-shape` Map Settings shaping params (`tests/world/test_island_shape.gd`): `island_radius` raises the origin and sinks cells past 1.5 radii; `archipelago_spacing` raises a jittered centre per grid square and sinks the sea between; `archipelago_island_count` (with or without `archipelago_world_extent`) keeps N seed-stable squares, always the spawn square. 0 leaves altitude alone.
- `biome-default-on` a new world has biomes on; a save written before biomes existed (no `biome_frequency`) loads with them off and regenerates unchanged (#178).
- `biome-mix` Map Settings `biome_edge` (default 0.2) sets the noise cut-offs between biomes, so each covers about a fifth to a quarter of the world; `-- test_new_world_biomes_on` fails if any biome covers under 10 % of a 4096-tile area. A save written before `biome_edge` loads with 0.5, the old cut-off.
- `biome-render` wide render with coverage % per biome (`tools/render_biomes.gd`, see `docs/biomes.md`).

## How to get to it (user POV)

- Start a new world and explore. Map Settings sets the biome frequency (0 turns biomes off) and the island shape params.
- Headless: `godot --headless --path . --script res://tools/render_biomes.gd -- --seed=42` writes PNGs under `artifacts/out/`.

## Driving it with verify-flagoria helpers

The display drive hosts seed 42, then captures the island at spawn with the biome overlay open and after walking and zooming out. The two captures show the generated trees, grass and any nearby stone.

Time cost: the island shape tests and `-- test_new_world_biomes_on` ~1.9 s alone with `--only=`.

- **Proof.** Each header `-- test_biomes`, `-- test_biome_terrain`, `-- test_biome_plants`, `-- test_biome_structures`, `-- test_biome_seed_panel_round_trip`, `-- test_new_world_biomes_on`, `-- test_island_falloff`, `-- test_archipelago`, `-- test_archipelago_count`, `-- test_archipelago_count_land_masses` appears in the log, no `FAIL` line follows it, and the run ends with `All tests passed.` and `Verification passed.`

## Gotchas

- verify.sh runs a seed-42 render and requires `BIOME_COVERAGE_OK` (every biome present and growing plants).
- For visual review, render seeds 11, 42 and 99 wide and report each biome's coverage %. Inspect pixel-scale close-ups of grass–sand, sand–swamp and swamp–grass, since the wide panels show logical terrain only.
