# Abandoned citadels

Drive: drives/abandoned_citadels.gd
Source: flagoria_main.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/MapGenParams.gd
Source: Scripts/world/ruined_kingdom_planner.gd
Source: Scripts/world/ruined_sites.gd
Source: Scripts/world/world_opening.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/conquest/cities.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/saves/world_save.gd
Source: Scripts/saves/world_persistence.gd

A new World can contain an abandoned castle inside a stone perimeter with two towers. Early ruins can also have a tower and fragments of stone wall. A living player can walk through a neutral citadel’s registered perimeter gate. Enter the courtyard and hold the castle’s gate for the normal capture timer. Opposing living players contest that timer.

The first claimant takes the castle and its surviving registered neutral pieces together. The stone and gates keep their condition. Future captures change ownership of the contested building while the perimeter keeps its owners. Saved worlds preserve pending members, and joining players receive the host’s live geometry and ownership.

Fresh dedicated seeds can request up to 24 sites across both ruin tiers. The host considers more plots for a requested count and keeps the existing requirements for buildable terrain, spacing, and access.

## Verification

- **Player path.** `drives/abandoned_citadels.gd` hosts the seeded wide island and walks through the neutral gate. Review `neutral-citadel-gate`, `inside-neutral-citadel`, and `claimed-citadel` for the stone entrance, courtyard, and claimed castle.
- **Enclosure and scoped claim.** `-- test_citadel_scoped_claim` checks an interior tower’s courtyard, opens the ring, rebuilds a neutral wall in the breach, and checks the first and later capture boundaries.
- **Save.** `-- test_citadel_pending_save` rehosts a pending settlement and compares its stable live membership.
- **Requested quota.** `-- test_ruin_count_override` boots the seeded opening with eight homes and checks 21 registered sites, including seven citadels, through the shared restore path.
- **Two peers and late join.** `-- test_citadel_claim_late_join` checks the contested flag, shared first claim, and the late joiner’s wall HP, gate, and owners.
