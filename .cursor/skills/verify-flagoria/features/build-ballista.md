# Build a stone ballista

Drive: drives/build_ballista.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/building/build_tool_row.gd

The Ballista in Buildings costs 14 stone. It uses a cool-tinted bastion and the same 3×3 plot as the wooden tower. The preview and selected flag show its firing range. A placed ballista is saved, captured and demolished through the normal named-building paths. At the default refund rate, demolishing your ballista returns 7 stone.

The default ballista has 64 HP, a 128 px radius, 2 damage and a 2.4 s cooldown. Its shot reaches 48 px farther, does 1 more damage and waits 0.9 s longer than the wooden tower in the same match. Its bolt leaves the flag at 150 px/s and shows a spark when the host resolves the hit. The longer range produces a longer flight at the same speed as the wooden tower.

## Verification

- `test_ballista_firing_stats` checks a shot beyond the wooden tower's reach, damage on arrival and slower cooldown, and its default HP.
- `test_ballista_buy_save_refund` uses the placement seam to buy with stone, round-trip a save and demolish for the stone refund.
- `test_ballista_placement_two_players` checks that a client purchases the ballista through the live request, all three peers see the owner's placement, and the client and late joiner preview the host-based 136 px radius.
- The displayed drive selects Ballista through the Buildings picker. `ballista-preview.png` shows the tinted preview, the dithered stone range ring and the 14 stone price. `ballista-placed.png` shows the completed defense and the spent stone.

For peer screenshots, set `FLAGORIA_BALLISTA_SHOTS` to an existing output directory and run `LP_NUM_THREADS=2 xvfb-run -a godot --headless --max-fps 60 --path . --script res://tests/run_tests.gd -- --only=ballista_placement_two_players` with scratch XDG directories.
