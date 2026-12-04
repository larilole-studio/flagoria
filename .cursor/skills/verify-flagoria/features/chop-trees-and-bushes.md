# Chopping trees and bushes

Drive: drives/chop_tree_variants.gd
Source: Scripts/mechanics/interactables/chop_sprites.gd
Source: Scripts/mechanics/interactables/interactable_catalog.gd
Source: Scripts/mechanics/interactables/interactable_type.gd

Resources: `data/interactables/tree.tres`, `data/interactables/pine.tres`, `data/interactables/bush.tres`

Tests:
- `test_catalog_resolves_cells`
- `test_checklist_fixtures_fail`
- `test_checklist_types_on_main`
- `test_chop_birch_clears_both_cells`
- `test_chop_bush`
- `test_chop_cancel_on_death`
- `test_chop_sheet_on_single_cut`
- `test_chop_sprites_unknown_atlas`
- `test_chop_tree_frames`
- `test_chop_tree_sounds`
- `test_chop_tree_two_hits`
- `test_cut_bush_stays_stump_and_regrows`
- `test_cut_tree_stays_stump`
- `test_hit_sheets_match_golden`
- `test_interact_cut_trees`
- `test_regrow_delay_per_type`
- `test_resource_hud_in_scene`
- `test_tree_regrows`
- `test_tree_regrows_under_mob`
- `test_tree_variant_sprites`
