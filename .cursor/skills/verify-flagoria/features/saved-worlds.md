# Saved worlds

Drive: drives/worlds_list_scroll.gd
Source: Scripts/ui/world_save_preview.gd
Source: Scripts/shell/menu_worlds.gd
Source: Scripts/shell/MainMenu.gd

The main menu Worlds screen lists every world save by name and the time the file was last written. Each row shows a small terrain preview from that save's generation inputs (`Scripts/ui/world_save_preview.gd`), cached under `user://saves/_previews/v2/` (whole-world fit, chart palette), with a plain placeholder when a preview is missing or broken. Load hosts that world with its saved host display name. Host, and New world, start a match that saves into a new file, so an existing save is not replaced. Save writes that match's file again. Delete asks first, then removes the file and its preview. Rename opens an inline name field; confirm calls `MapSave.rename_save` and renames the cached preview too.

## Sub-features

- `worlds-list` `CanvasLayer2/WorldsPanel` (`Scripts/shell/menu_worlds.gd`) lists `MapSave.list_saves()`, newest first, as the file name and `YYYY-MM-DD HH:MM`, with a 64×40 terrain thumbnail per row. The scroll viewport and the seven action buttons share top and bottom edges. The bottom inset mirrors the space above the list.
- `worlds-load` Load calls `MapGen.load_map_inputs` for the selected file and hosts it. Later saves of that match replace the same file.
- `worlds-new` Host and New world clear any loaded world and pick a new file name. Unset seed fields are randomized for each match. Explicit seeds in Map Settings are reused. The file is written on the first Save.
- `worlds-delete` Delete asks "Delete this world?" and Yes calls `MapSave.delete_save`.
- `worlds-rename` Rename shows a name field prefilled with the selected save; Confirm calls `MapSave.rename_save` and refreshes the list with the new name still selected.
- `worlds-legacy` a version 1 file already in `user://saves/` is listed and loads. Opening the list does not rewrite it. A file this build writes is format version 3 (gzip). The list still shows the file's modified time and does not open the file.

## How to get to it (user POV)

- On the main menu, tap Worlds. Tap a row, then Load, New world, Delete, or Rename.

## Driving it with verify-flagoria helpers

Time cost: the New World seed regression hosts four short local matches.

- **Run.** `godot --headless --path . --script res://tests/run_tests.gd -- --only=saved_world_round_trip,two_worlds_stay_separate,legacy_save_stays_in_the_list,saved_world_rename_panel,worlds_list_scroll,world_save_preview,new_world_seeds`.
- **Drive (live).** `VERIFY_WINDOW_SIZE=2400x1080 bin/launch.sh drives/worlds_list_scroll.gd --display --seed 49`. Open 16 saved worlds at 1920×1080, 2400×1080, and 960×540. Check the outer margins, the shared top and bottom edges of the buttons and scroll viewport, and at least 40 window pixels of tap height per button. Touch-scroll to and select the last save. The `*-top` and `*-last-save` captures show the list at its two ends. Then tap New world and check the supplied seed in the new match. The `new-world` capture shows the match after creation.
- **Related drives.** `drives/saved_worlds.gd` hosts and saves two worlds, then reloads them to check that only one holds the cut plant and that the first restores its saved host name. `drives/worlds_rename.gd` covers rename. `drives/worlds_list_previews.gd` captures three terrain previews in an 854×480 window.
- **Proof.** `-- test_new_world_seeds` creates two default worlds through the Worlds menu and checks that their seeds and terrain differ. It then repeats the action with explicit seeds and checks that the terrain matches. `-- test_saved_world_round_trip` hosts the save that was chosen. `-- test_two_worlds_stay_separate` rewrites one file and leaves the other, then deletes one. `-- test_legacy_save_stays_in_the_list` loads `tests/fixtures/world_save_v1.json` without changing the file. `-- test_saved_world_rename_panel` renames through the panel, rejects a duplicate, and cancel leaves the file. `-- test_worlds_list_scroll` checks overflow scrolling by wheel and touch drag, and row tap selection without hosting, at 1280x720 and 2400x1080. `-- test_world_save_preview` builds a stable preview from params, lists a save with no cache and loads it.

## Gotchas

- Files live under `user://`. A verify run uses its own user dir. Do not assert on a real saves folder.
- A save also keeps that peer's position, health, wood, score and charted ground (see [Player save](./player-save.md)). Two worlds of the same seed still differ where the world itself changed.
