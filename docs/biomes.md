# Biome renders

Biome regions are large: at `biome_frequency = 0.003` one region spans a few
hundred tiles. A 256-tile render usually sits inside one biome and says
nothing about the biome mix. `tools/render_biomes.gd` renders a wide area
instead and checks that every biome appears.

## Usage

```sh
godot --headless --path . --script res://tools/render_biomes.gd -- --seed=42
```

Options (all optional):

| Option   | Default                      | Meaning                                     |
|----------|------------------------------|---------------------------------------------|
| `--seed` | `42`                         | Base seed; other seeds derive from it       |
| `--preset` | `sample`                   | Sample archipelago, new-world `home`, or legacy `medium` |
| `--boundary-falloff` | `0`              | Inner edge band width in tiles for `home` or `medium` |
| `--freq` | From preset                 | `biome_frequency`; must be above 0          |
| `--size` | `4096`                       | Side of the square area, in tiles           |
| `--step` | `8`                          | Tiles per pixel                             |
| `--out`  | `res://artifacts/out/biomes` | Output prefix (`artifacts/` is git-ignored) |

`MapGenParams.biome_frequency` defaults to 0.003, so new worlds have
biomes. The tool uses the same 0.003 unless `--freq` is given. Setting
Biome frequency to 0 in Map Settings turns biomes off. Map saves written
before biomes existed have no `biome_frequency` and load with biomes off,
so they regenerate unchanged.

## New-world island preset

New worlds use Home Island. Its home radius is 40 tiles, with a narrow
water channel where a neighbouring shoreline would otherwise meet it.
Outer islands use Medium's radius of 52 tiles, spacing of 112 tiles, and
world half-extent of 768 tiles. Biome size stays Medium (frequency 0.003).
With Spawn biome set to Any, the first spawn search starts at the home
island's centre. Small, Medium, and Big retain their original settings.
Saves without a home radius load with a value of zero and regenerate their
original terrain.

Use `--preset=home --size=4096 --step=8` to render the new-world settings.
The biome map samples noise across the full area, including beyond the
playable land extent. The terrain and plant panels show the world boundary.

| Seed | OCEANIC | TEMPERATE | CONTINENTAL | ARCHIPELAGO_DENSE |
|-----:|--------:|----------:|------------:|------------------:|
| 11   | 22.76 % | 27.46 %   | 27.36 %     | 22.42 %           |
| 42   | 22.34 % | 27.59 %   | 27.60 %     | 22.47 %           |
| 99   | 22.92 % | 26.60 %   | 27.17 %     | 23.31 %           |

### Inner edge band prototype

The serialized map parameter `boundary_falloff_tiles` defaults to zero,
including when an older save omits it. With a positive extent and band
width, the outermost ring is water. Within the band, a smooth curve lowers
the shaped altitude toward water. Altitude at and inward of the inner
limit stays as generated. The effective width is capped at the extent.
Biome IDs still come from biome noise across the full area.

To compare the prototype on seeds 11, 42, and 99, render each with
`--preset=home --size=4096 --step=8 --boundary-falloff=64`. In the terrain
panel, yellow marks the outer edge and white marks the inner limit at the
nearest sampled pixel. The tool draws these guides after measuring terrain
and biome coverage.

## Biome mix

`BiomeCatalog.from_noise` turns the biome noise into a biome id: below
`-biome_edge` is OCEANIC, up to 0 TEMPERATE, up to `biome_edge` CONTINENTAL,
and the rest ARCHIPELAGO_DENSE. `biome_edge` is a Map Settings field
(`MapGenParams.biome_edge`, default 0.2). The default fractal noise stays
within about +/-0.33 for 80 % of the world, so the old fixed cut-off of 0.5
left OCEANIC and ARCHIPELAGO_DENSE under 2 % each. At 0.2 (seeds 11, 42, 99,
wide render):

| Biome             | Coverage at 0.5 (before) | Coverage at 0.2 |
|-------------------|--------------------------|-----------------|
| OCEANIC           | 1.4-1.9 %                | 21.7-23.2 %     |
| TEMPERATE         | 47.9-48.5 %              | 26.5-28.1 %     |
| CONTINENTAL       | 48.3-48.7 %              | 26.8-28.3 %     |
| ARCHIPELAGO_DENSE | 1.4-2.0 %                | 21.9-23.5 %     |

Map saves written before `biome_edge` load with 0.5, so their biome regions
regenerate where they were.

## Per-biome land amount

Two Map Settings fields per biome set how much land it holds (#510):

| Biome             | Altitude bias (default) | Island density (default) |
|-------------------|-------------------------|--------------------------|
| OCEANIC           | `oceanic_altitude_bias` -0.15 | `oceanic_island_density` 0.2 |
| TEMPERATE         | `temperate_altitude_bias` 0   | `temperate_island_density` 1.0 |
| CONTINENTAL       | `continental_altitude_bias` 0.1 | `continental_island_density` 1.0 |
| ARCHIPELAGO_DENSE | `archipelago_dense_altitude_bias` 0.05 | `archipelago_dense_island_density` 1.0 |

The altitude bias is added to every cell's altitude in that biome, so a
higher value means more land; it is the knob on the default continuous map.
The island density is the share of archipelago squares that keep an island
and applies only with `archipelago_spacing` above 0. The defaults are the
values that were fixed in `BiomeCatalog` before these fields existed, so the
map is unchanged and map saves without the fields regenerate as they were.
Random specs leaves them alone. With `biome_frequency = 0` neither applies.

## Output

- `<out>_seed_<seed>.png`: biome map on the left, terrain in the middle
  (water, sand, swamp, grass, hills), plants next to it (trees dark green,
  pines cyan, bushes amber, flowers pink, stones slate grey, bare land light grey), legend swatches at the
  far right in the order OCEANIC, TEMPERATE, CONTINENTAL, ARCHIPELAGO_DENSE.
  Below them, one 256-tile close-up per biome at 1 tile per pixel, in the same
  order, centred where that biome has the most land, with plants drawn over
  the terrain; cells of other biomes are dimmed. At
  the wide panel's 8 tiles per pixel islands are only a few pixels across, so
  the close-ups are where per-biome terrain is visible.
- `<out>_seed_<seed>_legend.txt`: seed, settings, colors, coverage, each
  biome's land mix (share of its land samples that are sand, swamp, grass)
  and plant mix (share of its land samples with a tree, pine, bush, flower
  or stones), plus
  each biome's tree + pine + bush count on its wide land samples and on its
  close-up land cells.
- stdout: the same legend.

The tool exits 1 and prints `FAIL: biomes with 0% coverage` when any biome
is missing from the area. Widen `--size` or raise `--freq` in that case.
It also exits 1 and prints `FAIL: biomes with land but no trees or bushes`
when a biome's land grows no trees or bushes in either the wide samples or
its full-resolution close-up (for example, an emptied `BiomeCatalog.PLANTS`
row). The close-up is counted because sparse biomes can have only a handful
of plants on the wide grid.
`tools/verify.sh` runs it on one seed, so a change that removes a biome, or
leaves one bare, fails verification.

## Per-biome terrain

With biomes on, `BiomeCatalog.TERRAIN` changes the ground mix per biome
(TEMPERATE is the identity row, i.e. the terrain with biomes off):

| Biome             | Beach (`sand_band`) | Swamp below moisture | Flowers (`flower_chance`) |
|-------------------|---------------------|----------------------|---------------------------|
| OCEANIC           | +0.08 (wide cays)   | -0.25 (rare)         | +0.3 (sparse)             |
| TEMPERATE         | 0                   | 0                    | 0                         |
| CONTINENTAL       | -0.02 (narrow)      | -0.25 (dry, grassy)  | -0.2 (meadows)            |
| ARCHIPELAGO_DENSE | +0.04 (broad)       | +0.2 (wet, swampy)   | 0                         |

`sand_band` is added to `sand_max_alt` and `swamp_special_alt`;
`flower_chance` is added to `flower_min_chance`. With biomes on, sand tiles
get no bushes or flowers, because wider beaches reach into those bands.
With `biome_frequency = 0` none of this applies and the map is unchanged.

Both swamp ground IDs use the Reed Marsh layer wherever their ground tile is
visible. The atlas has 47 grass-neighbor masks and four variants per mask.
Coordinates determine where the two sparse rush variants appear. The logical
terrain, swamp layout and coverage calculations use the original ground IDs.

## Per-biome plants

With biomes on, `BiomeCatalog.PLANTS` changes tree and bush density per
biome (TEMPERATE is the identity row). Values are added to `tree_min_chance`
and `bush_min_chance`, so higher means fewer plants:

| Biome             | Trees (`tree_chance`) | Bushes (`bush_chance`) |
|-------------------|-----------------------|------------------------|
| OCEANIC           | +0.3 (+0.05 with cay trees, see below) | +0.2 (sparse) |
| TEMPERATE         | 0                     | 0                      |
| CONTINENTAL       | -0.25 (forests)       | 0                      |
| ARCHIPELAGO_DENSE | +0.15 (few trees)     | -0.25 (scrub)          |

`TileMap.plant_tile` picks the bush, tree or flower for a cell; generation
and the render tool share it. With `biome_frequency = 0` none of this
applies and the plants are unchanged.

### Target tree share

`BiomeCatalog.TREE_SHARE` is the share of each biome's land that holds a
tree, bushy tree or pine. Where trees are lost for good, trees sprout back up
to it (#361, `docs/interactables.md`, Sprouting), never past what the map
generates in the 3x3 chunks around a player. The defaults are what
generation produces on the `render_biomes` wide grid, pooled over seeds 11,
42 and 99, rounded; they are a taste call to tune:

| Biome             | `TREE_SHARE` | Generated (11 / 42 / 99)      |
|-------------------|--------------|-------------------------------|
| OCEANIC           | 0.025        | 0.0239 / 0.0241 / 0.0287 (with cay trees; 0.0005 / 0.0008 / 0 before) |
| TEMPERATE         | 0.04         | 0.0391 / 0.0393 / 0.0407      |
| CONTINENTAL       | 0.27         | 0.2704 / 0.2700 / 0.2707      |
| ARCHIPELAGO_DENSE | 0.03         | 0.0293 / 0.0289 / 0.0278 (with swamp trees) |

Before cay trees, OCEANIC's value (0.0005) rounded to 0 trees in a
3x3-chunk area, so it never sprouted.

### Pines

With biomes on, `TileMap.plant_tile` also grows small pines
(`TileCatalog.PINE`, blocking like trees) on dry high ground: altitude above
`pine_min_alt`, moisture at or below 0 and above `pine_min_moist`. Broadleaf
trees need moisture above 0, so pines fill land that was bare before. The
moisture floor never goes below the biome's swamp threshold, so pines never
grow on swamp. A cell gets a pine when its plant chance is above
`pine_min_chance` plus the biome's `pine_chance`:

| Biome             | Pines (`pine_chance`) | Share of land (seeds 11, 42, 99) |
|-------------------|-----------------------|----------------------------------|
| OCEANIC           | +0.3 (a few)          | about 0-0.1 %                    |
| TEMPERATE         | 2.0 (none)            | 0 %                              |
| CONTINENTAL       | -0.25 (conifer stands)| about 10 %                       |
| ARCHIPELAGO_DENSE | 2.0 (none)            | 0 %                              |

TEMPERATE and ARCHIPELAGO_DENSE dry land is swamp, so they get none, and
TEMPERATE with biomes on still matches the map with biomes off. Saves from
before pines load with `pine_min_chance = 2.0` (no pines), so they regenerate
unchanged.

### Bushy trees

With biomes on, a cell that would grow a broadleaf tree grows the bushy
variant (`TileCatalog.TREE_BUSHY`, same collision as TREE, chopped as the
tree type for 3 wood) when its moisture is above `bushy_tree_min_moist`
(Map Settings, default 0.3) plus the biome's `bushy_moist`. Oaks keep the
moderately moist land and bushy trees take the wettest tree land:

| Biome             | `bushy_moist`        | Share of land (seeds 11, 42, 99) |
|-------------------|----------------------|----------------------------------|
| OCEANIC           | 0.0                  | about 0.6 % (cay trees on its wettest land) |
| TEMPERATE         | 2.0 (none)           | 0 %                              |
| CONTINENTAL       | +0.15 (wettest only) | about 1.0-1.2 %                  |
| ARCHIPELAGO_DENSE | -0.2 (most trees)    | about 2.6 % with swamp trees (see below) |

TEMPERATE with biomes on still matches the map with biomes off. Saves from
before bushy trees load with `bushy_tree_min_moist = 2.0` (none), so they
regenerate unchanged.

### Swamp scrub

With biomes on, swamp land (moisture below the biome's `swamp_moisture`) can
grow bushes (`TileCatalog.BUSH`, chopped like any bush) at any altitude. A
swamp cell gets a bush when its plant chance is above `swamp_bush_min_chance`
(Map Settings, default 0.3) plus the biome's `swamp_bush_chance`. Trees,
bushy trees, pines and the normal bush band win where they apply. Only
ARCHIPELAGO_DENSE has any, so its swampy islands read as scrubland instead of
bare mud:

| Biome             | `swamp_bush_chance` | Bush share of land (seeds 11, 42, 99) |
|-------------------|---------------------|---------------------------------------|
| OCEANIC           | 2.0 (none)          | about 0.6-0.7 % (unchanged)           |
| TEMPERATE         | 2.0 (none)          | about 1.6-2.0 % (unchanged)           |
| CONTINENTAL       | 2.0 (none)          | about 1.6-1.8 % (unchanged)           |
| ARCHIPELAGO_DENSE | 0.0                 | about 7.2-7.4 % (9.1-9.3 % before swamp trees) |

TEMPERATE with biomes on still matches the map with biomes off. Saves from
before swamp scrub load with `swamp_bush_min_chance = 2.0` (none), so they
regenerate unchanged.

### Swamp trees

With biomes on, the highest-chance swamp cells grow a bushy tree
(`TileCatalog.TREE_BUSHY`, chopped as the tree type) instead of scrub: a
swamp cell's plant chance must be above `swamp_bush_min_chance` plus the
biome's `swamp_tree_chance` (`BiomeCatalog.PLANTS`). There is no Map Settings
row for it. Only ARCHIPELAGO_DENSE has any, so its swamp islands, about 71 %
of its land, hold trees and wood instead of scrub alone:

| Biome             | `swamp_tree_chance` | Swamp tree share of land (seeds 11, 42, 99) |
|-------------------|---------------------|---------------------------------------------|
| OCEANIC           | 2.0 (none)          | 0 %                                         |
| TEMPERATE         | 2.0 (none)          | 0 %                                         |
| CONTINENTAL       | 2.0 (none)          | 0 %                                         |
| ARCHIPELAGO_DENSE | 0.1                 | about 2 % (bushy trees 0.6-0.8 % -> 2.6 %)  |

The swamp trees take cells that grew scrub before, so ARCHIPELAGO_DENSE
bushes drop from about 9.2 % to 7.3 % of its land and its tree share rises
from about 0.009 to 0.029 (`TREE_SHARE` is now 0.03). TEMPERATE with biomes
on still matches the map with biomes off. Saves from before swamp trees have
no `swamp_trees` field and load with none (`MapGenParams.swamp_trees`
false), so they regenerate unchanged.

### Cay trees

OCEANIC's `tree_chance` (+0.3) put its tree threshold above almost every
cell's plant chance, so its islands grew about 0.05 % trees: grass, stones
and the odd bush, with no wood unless the spawn fallback planted some. With
biomes on and `MapGenParams.cay_trees` on, the tree threshold is
`tree_min_chance` plus the lower of the biome's `tree_chance` and
`cay_tree_chance` (`BiomeCatalog.PLANTS`, `PlantPicker.tree_chance_shift`).
The usual tree rules still apply (moisture above 0, altitude above
`tree_min_alt`), and wet cells become bushy trees as before. There is no Map
Settings row for it. Only OCEANIC has a value:

| Biome             | `cay_tree_chance` | Tree share of land (seeds 11, 42, 99) |
|-------------------|-------------------|---------------------------------------|
| OCEANIC           | 0.05              | 0.0239 / 0.0241 / 0.0287 (0.0005 / 0.0008 / 0 before) |
| TEMPERATE         | 2.0 (none)        | unchanged                             |
| CONTINENTAL       | 2.0 (none)        | unchanged                             |
| ARCHIPELAGO_DENSE | 2.0 (none)        | unchanged                             |

OCEANIC stays the sparsest biome (TEMPERATE is about 0.04), but each of its
islands now holds a few choppable trees. The trees take some cells that held
stones, so OCEANIC stones drop from about 9.0-9.3 % to 6.1-7.0 % of its land,
and `TREE_SHARE` for OCEANIC is now 0.025. TEMPERATE with biomes on still
matches the map with biomes off. Saves from before cay trees have no
`cay_trees` field and load with it off, so they regenerate unchanged.

### Birches

With biomes on, a CONTINENTAL cell that would grow a plain broadleaf tree
(`TileCatalog.TREE`, not the bushy variant) becomes a two-cell birch
(`TileCatalog.TREE_BIRCH_BOTTOM` on layer 1, `TileCatalog.TREE_BIRCH_TOP` on
the cell north with no collision) when its plant chance is above
`birch_min_chance` plus the biome's `birch_chance`. The bottom blocks like a
tree, is chopped as the tree type, and clears the top. Birches are not placed
when the top cell would be water or would hold another layer-1 plant. Only
CONTINENTAL has any:

| Biome             | `birch_chance` | Share of land (seeds 11, 42, 99) |
|-------------------|----------------|----------------------------------|
| OCEANIC           | 2.0 (none)     | 0 %                              |
| TEMPERATE         | 2.0 (none)     | 0 %                              |
| CONTINENTAL       | -0.25          | about 4.8-5.0 %                |
| ARCHIPELAGO_DENSE  | 2.0 (none)     | 0 %                              |

TEMPERATE with biomes on still matches the map with biomes off. Saves from
before birches load with `birch_min_chance = 2.0` (none), so they regenerate
unchanged.

## Per-biome structures

With biomes on, `BiomeCatalog.STRUCTURES` scatters walkable stones
(`TileCatalog.STONES`) on `GROUND_DECOR_LAYER`, like flowers. A walkable land
cell gets stones when it has no plant (pines win over stones; beaches included, since they get no
plants with biomes on) and its items chance is above the biome's
`stone_chance`. Values above 1 mean no stones:

| Biome             | Stones (`stone_chance`) | Share of land (seeds 11, 42, 99) |
|-------------------|-------------------------|----------------------------------|
| OCEANIC           | 0.3 (rocky cays)        | about 6.1-7.0 % (9.0-9.3 % before cay trees) |
| TEMPERATE         | 2.0 (none)              | 0 %                              |
| CONTINENTAL       | 0.35 (dry, stony)       | about 1.6-1.7 %                  |
| ARCHIPELAGO_DENSE | 2.0 (none)              | 0 %                              |

TEMPERATE has none, so with biomes on it still matches the map with biomes
off. `TileMap.structure_tile` picks the stones; generation and the render
tool share it. With `biome_frequency = 0` there are no stones and the map
is unchanged.

## Biome PR renders

A PR that changes biomes attaches this render for at least three seeds,
with the coverage lines, so every biome is visible. Close-up renders of a
small area can come in addition, never instead.
