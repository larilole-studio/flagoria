# Build guard post

Drive: drives/build_guard_post.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/structures/structure_placer.gd

Tests:
- `test_build_picker_buttons`
- `test_building_seam_host_sync`
- `test_building_seam_placement`
- `test_guard_build_two_players`
- `test_guard_post_save_round_trip`
