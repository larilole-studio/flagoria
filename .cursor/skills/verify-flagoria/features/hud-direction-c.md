# Match HUD

Drive: drives/hud_direction_c.gd
Source: Scripts/ui/hud_tool_row.gd

The match HUD positions its controls against the visible viewport using a fractional 480×270 layout. See [Round HUD buttons](./hud-round-buttons.md) for the default controls and Buildings picker, and [Sage HUD discs](./hud-button-styles.md) for shared styling.

## How to get to it (user POV)

- Host a match to see the viewport layout.

## Driving it with verify-flagoria helpers

Time cost: about 25 s for this drive plus existing HUD drives in CI gameplay matrix.

- **Run (headless).** `tools/verify.sh` (`test_hud_round_buttons`, layout and bomb-slot tests).
- **Drive (live).** `bin/launch.sh drives/hud_direction_c.gd --display --seed 49`, and `hud_round_buttons`, `hud_customize`, `combat_hud`, `ranged_bow` for regression.
- **Proof.** Snapshots: `hud-1280`, `mode-interact`, `weapon-bomb-1280`, `hud-disabled-edit`, `hud-1920`.
