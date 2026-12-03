# Map save files

Drive: drives/structure_save.gd
Source: Scripts/world/map_gen.gd
Source: Scripts/saves/map_save.gd
Source: Scripts/saves/world_save.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/saves/player_save.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/menu_worlds.gd

Also driven by: `drives/castle_save_tint.gd`, `drives/chop_trees.gd`

Tests:
- `test_bridge_save_round_trip`
- `test_castle_wall_tint_save_reload`
- `test_cut_save_in_game`
- `test_cut_save_late_join`
- `test_cut_save_round_trip`
- `test_ingame_menu_save`
- `test_map_save_needs_every_seed`
- `test_map_save_rejects_bad_files`
- `test_map_save_round_trip`
- `test_player_save_legacy_defaults`
- `test_player_save_round_trip`
- `test_saved_maps_list_rename_delete`
- `test_structure_save_round_trip`
- `test_world_save_keeps_previous_on_failed_write`
- `test_world_save_migrates_v1`
- `test_world_save_round_trip`
- `test_world_save_section_round_trips`
- `test_world_save_size_budget`
- `test_world_save_version_check`
