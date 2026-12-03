# Place a mine

Drive: drives/place_mine.gd
Source: Scripts/mechanics/building/build_costs.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/ui/hud_tool_row.gd
Source: Scripts/world/TileMap.gd

Also driven by: `drives/mine_cart.gd`

Tests:
- `test_mine_save_and_demolish`
- `test_place_mine`
- `test_place_mine_sync`
