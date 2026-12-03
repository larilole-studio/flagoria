# Home island

Drive: drives/home_island.gd
Source: Scripts/world/TileMap.gd
Source: Scripts/world/terrain_shape.gd
Source: Scripts/world/world_map_params.gd
Source: Scripts/world/spawn_finder.gd

Worlds → Host on fresh settings starts you beside a castle on Home Island.
The island is about 60 to 80 tiles across. Nearby natural wood or a
starter grove supplies the first build. The outer islands keep Medium's
radius and spacing. To expand, pick Plank and join the shore to a nearby
island. A run of up to ten planks can continue from the previous run.

Map Settings → Island size still offers Small, Medium, and Big. The
default Spawn biome of Any starts its search at the home island centre.
An explicit biome preference still searches for suitable land in that
biome. See [Map Settings](./map-settings-panel.md).

## Verification

- `test_home_island_width` measures the connected landmass at the default
  spawn on seeds 11, 42, and 99.
- `test_legacy_island_preset_saves` loads Small, Medium, and Big saves
  without a home radius and checks generated tiles against the old map.
- Run `bin/launch.sh drives/home_island.gd --display`. It hosts on seed 11
  with minimum mob density, captures the castle, walks to the home shore, buys and lays planks with
  the build picker, and walks onto the neighbouring island.
- Run `bin/launch.sh drives/generated_building.gd --display` to place two
  buildings through the player controls on a fresh map.
