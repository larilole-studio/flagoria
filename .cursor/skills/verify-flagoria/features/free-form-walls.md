# Free-form walls

Drive: drives/free_form_walls.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/building/build_wall_placement.gd
Source: Scripts/mechanics/building/build_wall_action.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/interact/interaction.gd

Free-form wooden palisades cost 2 wood per block. On touch, Position opens
with a one-tile preview at the snapped screen center. Drag from open playfield
to move it by the finger's travel. Lifting holds the new aim for another drag.
With a mouse, Position follows the pointer while held. A bottom strip shows the icon-first quote and refusals. The disc below it shows
the current action. **Place** confirms a
reachable starter that shares a side with a structure or wall. In multiplayer,
the host validates the starter and replies before **Extend** becomes available.
A refusal keeps Position mode active and shows the host's reason.

**Extend** enables relative drags that lay straight H/V runs from the tip's
neighbour. The green cells and wood quote reflect the reachable part of the run.
**Position** starts a fresh wall placement at the snapped center. Switching
tools or leaving interact mode cancels placement.
Palisades remain subject to land, occupancy and adjacency rules. Stone contact
adds collars ([Wall and tower junctions](./wall-junctions.md)).

## Sub-features

- `build-wall-picker` Wall appears in the Buildings picker, stays visible while multiplayer is on (#498), and switches
  `BuildPlacement.tool` to Wall.
- `build-wall-tip` Place confirms a single supported starter. Extend keeps
  the tip between gestures. Gaps and unsupported starters spend nothing.
- `build-wall-preview` Green shows valid placements and the wood quote.
  Red cells show a refusal or an unreachable part of the run.
- `construction-wall` a clear land cell or straight H/V run places palisade
  pieces for 2 wood each through ConstructionPlacer; water, occupied, bent
  and short wood are refused and spend nothing. A connecting client does not
  get `multiplayer on` (#498). Redraw keeps collision.
- `construction-wall-atomic` spend-fail stub leaves no wall; writer refusal
  after a real spend refunds the wood (#380).

## How to get to it (user POV)

1. Start a local game (Host alone or offline) with wood.
2. Open Buildings to show the picker.
3. Select Wall and drag the starter ghost next to the castle, a tower or a wall.
4. Press **Place**, then **Extend** once the starter is confirmed.
5. Drag on the playfield to preview a run from the tip. Release to place it.
   Press **Position** to aim another starter.

## Driving it with verify-flagoria helpers

Placement and charge use the shared
[construction seam](./construction-placement.md).
`test_build_wall_segment_tip_and_gap` under 0.05 s (~1.8 s alone);
`test_build_wall_preview_matches_commit` about 0.6 s (~2.3 s alone);
`test_build_wall_first_must_touch_structure` about 0.5 s (~2.2 s alone).
`test_wall_touch_drag_moves_from_preview` adds one scene boot and checks
touch-down, two relative drags and cancel. Drive about 20 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=building_seam_runs,building_seam_refund,build_picker_buttons,build_wall_segment_tip_and_gap,build_wall_preview_matches_commit,build_wall_first_must_touch_structure,wall_touch_drag_moves_from_preview`.
- **Drive (live).** Run `bin/launch.sh drives/free_form_walls.gd --display`
  with `VERIFY_WINDOW_SIZE=1080x1920` and `VERIFY_WINDOW_SIZE=2400x1080`.
  The drive checks centering on entry, a remote touch-down that leaves the
  preview in place, and a relative drag with no charge before Place. It checks
  the starter charge, a relative two-cell run from the tip, centering on return
  to Position, a refused starter, absolute mouse aiming and cancel on exit.
  The drive checks screen-edge action bounds, including the disabled Place
  button for the refused starter.
- **Proof.** The drive captures `centered-starter`, `position-drag`,
  `place-ready`, `starter-confirmed`, `extend-drag`,
  `centered-follow-on-starter` and `return-to-position`.

## Gotchas

- Placement must go through `ConstructionPlacer`; do not paint palisade cells
  from the UI layer.
- Preview green cells and cost must match what `commit` places; a gap or
  diagonal off the tip spends nothing.
- The Wall icon stays visible in multiplayer. Peer sync is
  [Walls and cities sync](./walls-cities-sync.md).
- Tapping an owned wall still toggles its gate.
