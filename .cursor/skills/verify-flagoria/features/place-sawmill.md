# Place a sawmill

Drive: drives/place_sawmill.gd
Source: Scripts/mechanics/building/build_costs.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/trees/tree_cuts.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/ui/hud_tool_row.gd
Source: Scripts/world/TileMap.gd

Also driven by: `drives/sawmill_anim.gd`

Tests:
- `test_place_sawmill`
- `test_place_sawmill_sync`
- `test_sawmill_save_and_demolish`
