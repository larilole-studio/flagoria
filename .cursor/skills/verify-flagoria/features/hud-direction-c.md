# Match HUD

Drive: drives/hud_direction_c.gd
Source: Scripts/ui/hud_tool_row.gd

In-match HUD uses `art/ui/hud_e4/` sage discs and Candy Glass stickers with linear filtering on the fractional 480×270 layout. `Scripts/ui/hud_tool_row.gd` positions the current controls against the visible viewport, with Attack mirrored across from the joystick.

## How to get to it (user POV)

- Host a match. The hearts and counters float on one top-left line, Map and Menu sit top-right, and the lower thumb controls use sage soft-shadow discs. Buildings opens a centered radial over the blurred and dimmed playfield.

## Driving it with verify-flagoria helpers

Preconditions: `doctor.sh` exits `0`. Time cost: about 25 s for this drive plus existing HUD drives in CI gameplay matrix.

- **Run (headless).** `tools/verify.sh` (`test_hud_round_buttons`, layout and bomb-slot tests).
- **Drive (live).** `bin/launch.sh drives/hud_direction_c.gd --display --seed 49`, and `hud_round_buttons`, `hud_customize`, `combat_hud`, `ranged_bow` for regression.
- **Proof.** Snapshots: `hud-1280`, `mode-interact`, `weapon-bomb-1280`, `hud-disabled-edit`, `hud-1920`.
