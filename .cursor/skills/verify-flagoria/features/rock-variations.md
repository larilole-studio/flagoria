# Seeded rock variants

Drive: drives/rock_variations.gd
Source: Scripts/world/rock_variants.gd
Source: Scripts/world/world_chunks.gd

- **Displayed fixture.** Host Home Island seed 11. Frame a naturally generated
  group with at least three distinct mineable rocks. Each cast matches its rock
  on the shared ground layer. `day` and `night` show the same framing at 1.0 and
  0.25 cast opacity. Time cost: about 10 s.
- **Save coverage.** The [object removals round trip](./object-removals-save.md)
  checks that a surviving rock keeps its appearance after reloading the seed.
- **Gameplay coverage.** [Mine walkable rocks](./hand-mine-stone.md) covers
  mining and depletion across two peers. [Biomes](./biomes.md) covers placement
  and walkable collision.
