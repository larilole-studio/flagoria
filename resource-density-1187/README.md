# Resource density

The Home Island preset uses seed offsets 0 through 4 for altitude, moisture, temperature, items and biome. Each render samples a 4,096 × 4,096 tile area at eight tiles per pixel and includes full-resolution biome close-ups. The exact resource counts use every land cell inside the playable bounds from −768 through 768 on both axes before starter resources, castle placement or harvesting.

Wood tiles include oak, bushy trees, pines, birch bases and choppable bushes. The tree column excludes bushes and counts each birch once. Each stone deposit counts as one tile.

The original counts use the legacy placement rule. Seed 11 was also counted on the baseline revision before the placement change. [PR #1186](https://github.com/larilole-studio/flagoria/pull/1186) picks a rock atlas variant after placing a logical stone tile, so it leaves those counts unchanged.

## Wide-area renders and coverage

| Seed | Oceanic | Temperate | Continental | Archipelago Dense | Before and after |
|---:|---:|---:|---:|---:|---|
| 11 | 22.76% | 27.46% | 27.36% | 22.42% | [Before](before/biomes_seed_11.png) · [After](after/biomes_seed_11.png) |
| 42 | 22.34% | 27.59% | 27.60% | 22.47% | [Before](before/biomes_seed_42.png) · [After](after/biomes_seed_42.png) |
| 99 | 22.92% | 26.60% | 27.17% | 23.31% | [Before](before/biomes_seed_99.png) · [After](after/biomes_seed_99.png) |

## Resource tiles by biome

Tree and bush counts are identical between the two placement rules.

| Seed | Biome | Trees | Wood tiles | Stone before | Stone after | Wood/stone before | Wood/stone after |
|---:|---|---:|---:|---:|---:|---:|---:|
| 11 | Oceanic | 2,255 | 3,341 | 8,510 | 2,570 | 0.4× | 1.3× |
| 11 | Temperate | 8,938 | 16,913 | 0 | 0 | — | — |
| 11 | Continental | 76,365 | 85,175 | 5,895 | 754 | 14.4× | 113.0× |
| 11 | Archipelago Dense | 10,131 | 39,470 | 0 | 0 | — | — |
| 11 | **Total** | **97,689** | **144,899** | **14,405** | **3,324** | **10.1×** | **43.6×** |
| 42 | Oceanic | 2,378 | 3,741 | 7,065 | 2,095 | 0.5× | 1.8× |
| 42 | Temperate | 13,556 | 23,707 | 0 | 0 | — | — |
| 42 | Continental | 106,391 | 117,477 | 8,202 | 903 | 14.3× | 130.1× |
| 42 | Archipelago Dense | 7,244 | 29,480 | 0 | 0 | — | — |
| 42 | **Total** | **129,569** | **174,405** | **15,267** | **2,998** | **11.4×** | **58.2×** |
| 99 | Oceanic | 2,036 | 3,188 | 6,057 | 1,808 | 0.5× | 1.8× |
| 99 | Temperate | 9,045 | 16,997 | 0 | 0 | — | — |
| 99 | Continental | 94,820 | 104,832 | 6,572 | 762 | 16.0× | 137.6× |
| 99 | Archipelago Dense | 8,683 | 34,655 | 0 | 0 | — | — |
| 99 | **Total** | **114,584** | **159,672** | **12,629** | **2,570** | **12.6×** | **62.1×** |

## Stone tiles by terrain

Highlands are grass at or above the map’s tree altitude threshold.

| Seed | Low grass before → after | Highlands before → after | Sand before → after | Swamp before → after |
|---:|---:|---:|---:|---:|
| 11 | 1,934 → 1 | 4,519 → 3,323 | 2,948 → 0 | 5,004 → 0 |
| 42 | 2,044 → 0 | 4,339 → 2,998 | 2,815 → 0 | 6,069 → 0 |
| 99 | 1,772 → 1 | 3,613 → 2,569 | 2,490 → 0 | 4,754 → 0 |

## Gameplay

- Seed 11 shows natural Oceanic deposits among the trees on higher ground. [At spawn](gameplay/seed11-home-island.png) · [Zoomed out](gameplay/seed11-island-terrain.png)
- Seed 42 shows the Dense Archipelago starting area with wood and the starter stone. [At spawn](gameplay/seed42-home-island.png) · [Zoomed out](gameplay/seed42-island-terrain.png)

The complete per-terrain totals are in [counts.csv](counts.csv). The [counting script](count.gd) accepts the seed as its first user argument. It uses the legacy rule by default and the new rule when `DENSITY_AFTER=1`.
