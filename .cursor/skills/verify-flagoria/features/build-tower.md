# Build tower

Drive: drives/admin_grant_resources.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/build_placement.gd

Tests:
- `test_build_picker_buttons`
- `test_build_tower_drag_places_and_demolish_taps`
- `test_build_tower_out_of_reach`
- `test_build_tower_preview_matches_commit`
- `test_building_seam_placement`
- `test_building_seam_refund`
- `test_construction_tower_cached`
- `test_tower_gun_two_players`
- `test_tower_range_preview`
