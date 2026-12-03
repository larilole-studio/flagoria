# Free-form walls

Drive: drives/free_form_walls.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/building/build_wall_placement.gd
Source: Scripts/mechanics/building/build_wall_action.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/structure_requests.gd

Tests:
- `test_build_wall_first_must_touch_structure`
- `test_build_wall_preview_matches_commit`
- `test_build_wall_segment_tip_and_gap`
