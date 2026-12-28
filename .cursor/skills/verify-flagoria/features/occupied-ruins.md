# Occupied ruins

Drive: drives/occupied_ruins.gd
Source: Scripts/world/ruined_kingdom_planner.gd
Source: Scripts/world/world_opening.gd
Source: Scripts/world/ruined_sites.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_saves.gd
Source: Scripts/ui/map_chart.gd

Some seeded stone citadels fly a hostile banner and appear as occupied castles on the world map. Soldiers guard the gate and courtyard. Approach the castle flag to see why the claim is blocked while any defender survives.

After defeating the defenders, hold the flag through the usual capture timer. The castle, surviving towers, perimeter walls, gate, and enclosed courtyard pass to the claimant. The world map switches to the claimant's castle marker.

## Verification

- **Player path.** Walk from home through the perimeter, approach the castle, defeat the soldiers with the sword, and hold the flag. Review `occupied-ruin-map`, `garrison-blocks-claim`, `conquered-ruin`, and `conquered-ruin-map`.
- **Generation.** `-- test_occupied_ruin_seed_matrix` checks seeded selection across seeds 11, 42, and 99.
- **Save and claim.** `-- test_occupied_ruin_save_and_claim` checks a partially defeated garrison survives a save and reload, a live defender blocks the claim, and the final defeat allows the full transfer.
- **Multiplayer.** `-- test_citadel_claim_late_join` checks defender replication at arrival, the authority's blocked claim, and shared ownership after the garrison is cleared.
