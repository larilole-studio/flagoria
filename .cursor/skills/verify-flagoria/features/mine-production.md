# Produce stone at placed mines

Drive: drives/mine_production.gd
Source: Scripts/mechanics/structures/mine_production.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/world_chunks.gd

Also driven by: `drives/mine_cart.gd`

Tests:
- `test_client_production_chains_late_join`
- `test_mine_production_save`
- `test_mine_production_sync`
