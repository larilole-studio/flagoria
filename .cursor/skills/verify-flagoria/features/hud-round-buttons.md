# Round HUD buttons

Drive: drives/hud_round_buttons.gd
Source: Scripts/ui/round_hud_style.gd
Source: Scripts/ui/hud_tool_row.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd

Map and Menu start on the top edge. Attack mirrors the joystick, with Run and the tool wheel nearby. Buildings opens the centered B2 radial. Nine wedges offer the build tools, including Plank and Wall. A separate Demolish control sits to the right. A single tap shows the name, current price and description in the left panel. Double tap confirms the selection and closes the picker. The rest of the match is blurred and dimmed.

## Sub-features

- `hud-round-arc` Map sits beside Menu, and Buildings sits beside the Attack, Run and tool wheel cluster, with clear space around the tap targets (`-- test_hud_no_overlap` and live drive). Run is a smaller neighbour of the attack button.
- `hud-build-list` Buildings opens the centered picker. A single tap explains a choice, double tap confirms, and an outside tap dismisses. The fixture checks that map movement and the pause button are blocked while the picker is open (`-- test_hud_round_buttons`, `-- test_build_picker_switches_tool`).
- `hud-build-saved-layout` If a saved layout would put another HUD target over Buildings, the opener shifts clear. The regression test loads a wide saved layout in a narrower viewport, checks that all options are accessible, and dismisses the picker (`-- test_build_picker_saved_layout_tap`).
- `hud-no-overlap` All visible tap targets stay inside the viewport and clear of one another at phone, desktop and tablet sizes. The test opens Buildings, Scores and the tool wheel, and repeats the default and Buildings states with a saved custom layout (`-- test_hud_no_overlap`).
- `hud-layout-golden` Stock HUD hit rectangles match the saved layout at four window sizes for the default, Buildings and Scores states (`-- test_hud_layout_golden`).

## How to get to it (user POV)

- Host a world. Buildings sits beside the right-thumb cluster and parchment is closed. Tap Buildings to show Plank, Wall, Tower, Castle, Guard post, Barracks, Mine, Sawmill, Ballista and Demolish, and tap Map to open parchment. Key 3 arms chop and key 1 returns to sword. Run is the small button beside attack.

## Driving it with verify-flagoria helpers

Preconditions: `doctor.sh` exits `0`. Time cost: `test_hud_round_buttons` is about 0.8 s in `tools/verify.sh`. The live drive is about 25 s under xvfb.

- **Run.** `./tools/verify.sh`, or `godot --headless --path . --script res://tests/run_tests.gd -- --only=hud_round_buttons,hud_no_overlap,build_picker_saved_layout_tap`.
- **Proof.** `PASS test_hud_round_buttons`, `PASS test_hud_no_overlap` and `PASS test_build_picker_saved_layout_tap`.
- **Drive (live).** `bin/launch.sh drives/hud_round_buttons.gd --seed 49 --display` captures `match-start`, `building-list` with the Barracks explanation, `building-dismissed` after a blocked pause-button tap, `building-selected` after confirming Plank, `parchment`, and `interact`.

## Gotchas

- Cut has no button. It is the tool while none of the Buildings picker tools is selected, and again after leaving interact mode.
- The bright ring is the selected state. A darker face alone sits behind the icon and does not read as selected.
- The Buildings opener keeps its expanded hit target and can be customized independently of the centered radial.
- Replacing the four PNGs in `assets/ui/hud/` changes the icons with no code change. They import without mipmaps and the buttons draw them nearest-neighbour.
