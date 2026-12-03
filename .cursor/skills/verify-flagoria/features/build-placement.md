# Build placement

Drive: drives/center_build_preview.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/interact/interaction.gd

Tests:
- `test_build_cut_mode_unchanged`
- `test_build_picker_buttons`
- `test_build_picker_switches_tool`
- `test_build_placement_snap_run`
- `test_build_plank_drag_places`
- `test_build_plank_preview_tint_and_cost`
- `test_build_preview_cache_invalidates_on_wood`
- `test_build_preview_matches_commit_mid_invalid`
- `test_build_preview_matches_commit_short_wood`
- `test_build_preview_starts_centered_and_moves_relatively`
