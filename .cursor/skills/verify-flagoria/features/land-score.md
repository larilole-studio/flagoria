# Land score

Drive: drives/land_score.gd
Source: Scripts/mechanics/conquest/land_score.gd

A player's conquest score is the number of interior city cells inside one of their flag towers' range (#279). `LandScore` (`Scripts/mechanics/conquest/land_score.gd`, the `World/LandScore` node) measures a Euclidean disk of `range_cells` (default 5) around each flag cell. A cell counts once when it is inside a city that player owns and inside that disk. Cells in the city but outside every such disk do not count. The host sets the count through `Points.set_land` (reason `land`), so the score HUD and the scoreboard show it with every other award. Losing the city, or handing the tower away, removes those points. While `LandScore.enabled` is true (the default) the flags-held timer does not pay; turn it off and `FlagsHeldPoints.tick` is the fallback. The host still asks `Cities.tick` every land-score tick, and `Cities` keeps its 15-frame geometry check. Land score recounts interior cells only when the city stamp, city count or `range_cells` changes, and reuses the cached totals on later frames.

The starting castle's gate is the centre of its flag disk. The default radius of 5 covers the enclosed plot. A wider city needs another tower. Tapping a flag cell selects that tower and draws the disk.

## Sub-features

- `land-score-range` one tower scores only the interior cells inside its disk; a second tower raises the total; opening the wall removes the city and the points. The scoreboard row matches `Points`.
- `land-score-ring` a tap on the castle flag selects that tower and draws a ring of radius `range_cells` tiles.
- `land-score-client` a client does not award. The host does, and both peers plus a late joiner share the totals. Neutralizing the host castle drops that total on all three.
- `land-score-cache` unchanged territory keeps the cached count across later physics frames. Wall, flag, capture and save/load each match the fixture totals.

## How to get to it (user POV)

1. Host. The starting castle plot scores at once. The top-left total and the scoreboard both include the plot count and earned awards.
2. Tap the castle flag. A ring marks the land that flag covers.
3. Wall in a larger city. Cells outside every flag's ring do not add to the score until another flag tower covers them. Open a gap, or lose the flag, and those points go away.

## Driving it with verify-flagoria helpers

Time cost: `test_land_score_range`, `test_land_score_client_skips`, `test_land_score_reuses_unchanged` and `test_land_score_tracks_territory` together about 2 s in `tools/verify.sh` (~0.5 s each). `test_land_score_two_players` about 6 s alone; the stress job runs it at the job's tier. The drive is about 15 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=land_score_range,land_score_client_skips,land_score_reuses_unchanged,land_score_tracks_territory,land_score_two_players`.
- **Client capture.** `test_castle_siege_two_players` checks that capturing
  the host castle shifts its 15 land points to the client and that the
  scoreboard totals agree on the two live peers and a late joiner.
- **Unit tests.** The 8x5 wall fixture scores 10 points with one tower, 18 with two, and 0 after the ring opens. A connecting client awards no land points for the same fixture. Unchanged frames do not raise `LandScore.recounts`. After a save reload, a second flag, a removed flag, a capture and an opened ring, the covered totals stay 10, 18, 10, 10 for the new owner, then 0.
- **Drive (live).** `bin/launch.sh drives/land_score.gd --display --seed 11` under xvfb. Start a world, wait until the castle scores, capture `castle`, tap the castle flag, then capture `ring`. The drive checks the ring radius, the covered cell count against the land contribution, and the HUD total against covered cells plus earned points.
- **Proof.** Headers `-- test_land_score_range`, `-- test_land_score_client_skips`, `-- test_land_score_reuses_unchanged`, `-- test_land_score_tracks_territory`, `-- test_land_score_two_players` with no `FAIL` after them. Drive snapshots `01-castle` and `02-ring` under `--display`.

## Gotchas

- Radius 5 is the balance default. The castle’s enclosed plot fits inside the disk from the gate. Set `LandScore.range_cells` to change the disk. The ring uses the same number.
- Flags-held is the fallback when `LandScore.enabled` is false. The live timer does not run while land score is on.
- A save stores earned points without the live land count. Loading applies the land again from the cities on the map.
- Only the host changes the total. A tap selects a tower on that screen alone.
