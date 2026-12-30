# Tower capture

Drive: drives/tower_capture.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/structures/structure_placer.gd

The map node delegates `predict_cell` to `Scripts/world/world_chunks.gd`.

Flag towers change hands (#274). Every placement with a `team` flag (the castle's gate or a defense tower's flag) is a tower. `TowerCapture` (`Scripts/mechanics/conquest/tower_capture.gd`, the `World/TowerCapture` node in `flagoria_main.tscn`) checks each tower every physics tick against a tower list refreshed on `ground_changed` and a player list gathered once per tick (#378). Living players count for their peer id. Mobs that are not dying count for the mobs (`StructurePlacer.OWNER_MOBS`, -1). Only those within `CAPTURE_RADIUS` (32 px, two cells) of the flag cell's centre take part. When progress reaches `CAPTURE_TIME` (5 s), `StructurePlacer.set_owner` hands the tower over: the placement's `owner` entry and its flag tile change, and the tower's banner takes the new color. The atlas keeps blue and red player IDs for prediction. The roof flag and the dropped flag at a breached starting gate show the owner's roster cloth and 7×7 emblem, including dormant owners. A roster update repaints them even without a transfer. Neutral and creature flags keep grey and purple atlas art. A bar above the flag shows progress in the capturing side's colour. In multiplayer only the host advances progress and sends owner and progress to every peer, including a late joiner ([Conquest sync](./conquest-sync.md), #497). A client does not advance a tower on its own.

## Sub-features

- `capture-completes` one other side alone inside the area takes the tower in exactly 5 s, not one tick sooner; the owner becomes that peer and the flag takes the new owner’s appearance. Standing just outside the circle starts nothing.
- `capture-defender-pauses` a living player of the owner's side inside pauses the progress, even with the attacker still in.
- `capture-drains` with the area empty, progress drains at the capture rate down to 0. A different lone side first drains the old side's progress, then builds its own.
- `capture-contested` two other sides inside (two peers, or a peer and a mob) freeze the progress.
- `capture-dead-players` a dead player counts for no side: it neither captures nor defends.
- `capture-mob` a mob standing in the area takes the tower for the mobs (purple flag); a dying mob does not count. Mobs count when they wander or chase in. With [raids](./mob-raid.md) enabled they can also target an owned tower.
- `capture-owner-and-flag-only` a capture changes the placement's owner and its flag cell only (every other footprint cell on every layer, the name and the anchor stay), `predict_cell` gives the new flag, and the new owner survives `structures_for_sync` → `replace_structures`, the copy a joining peer gets.
- `capture-off-in-multiplayer` a connecting client does not advance a tower; back offline it runs again. The host advances and syncs (`test_tower_capture_two_players`).

## How to get to it (user POV)

- Main menu → Singleplayer → New world. The starting castle needs a breach before another side can capture it. The gate is the centre of the capture radius. See [Castle siege](./castle-siege.md).

## Driving it with verify-flagoria helpers

Time cost: the eight tests in `tests/mechanics/conquest/test_tower_capture.gd` take about 1 s together in `tools/verify.sh` (about 0.12 s each; ~2.5 s alone with `--only=` for all eight, against ~1.5 s for runner start-up). They call `TowerCapture.tick` by hand with a 0.125 s step, so no test waits on real time.

- **Proof.** Headers `-- test_tower_capture_completes`, `-- test_tower_capture_defender_pauses`, `-- test_tower_capture_drains_when_empty`, `-- test_tower_capture_contested`, `-- test_tower_capture_dead_players`, `-- test_tower_capture_mob`, `-- test_tower_capture_changes_owner_and_flag_only`, `-- test_tower_capture_off_in_multiplayer` with no `FAIL` after them.
- **Drive.** [Castle siege](./castle-siege.md) shows a breach and capture from outside the gate.
- **Two-peer fixture drive.** Run `bin/launch.sh drives/tower_capture.gd --display` on seed 7, Medium. The probe builds and steps aside. The fixture breaches the starting gate, changes the roster and seeks day and night. Check the dropped gold cross in both `breached` shots. The host walks into range. Check teal cloth with a custom mark and a gold progress bar in `peer-before-capture`, then a gold cross on the roof in `host-captured` and `client-captured`. Both peers play the capture cue.
- **Recapture.** The host backs away and the client walks in. Check teal cloth and the same mark in `peer-recaptured-night` and `client-recaptured`. After disconnect, `dormant-day` keeps that flag. Fixture restore rows show grey and purple roof flags in `neutral` and `creatures`. The drive covers visual appearance. Capture timing stays in the unit tests above.

- **Client siege drive.** Follow [Client capture and scoreboard drive](./castle-siege.md#client-capture-and-scoreboard-drive) to take the host's starting flag from the client. Both peers show the captured red flag after the live capture interval.

## Gotchas

- Placed structures store their owner in world saves (`Scripts/mechanics/structures/structure_saves.gd`), so captured flags retain their owner on reload.
- A client does not run capture. The host does, and `receive_capture_state` updates every peer (#497).
- The cached tower list refreshes on `worldMap.ground_changed` (structure place and map clear). Owner reads use `StructurePlacer.owner_of`, so a capture does not need a ground signal to see the new owner (#378).
- A side is a player node's name as a peer id; player bodies whose name is not a number are ignored.
