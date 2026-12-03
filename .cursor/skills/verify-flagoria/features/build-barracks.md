# Build barracks

Drive: drives/build_barracks.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/construction_placer.gd

Tests:
- `test_barracks_build_two_players`
- `test_barracks_not_a_tower`
- `test_barracks_save_round_trip`
- `test_build_picker_buttons`
- `test_building_seam_placement`
