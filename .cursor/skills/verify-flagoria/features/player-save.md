# Player save

Drive: drives/player_save.gd
Source: Scripts/saves/player_save.gd
Source: Scripts/saves/world_persistence.gd
Source: Scripts/net/owned_state.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/world/world_chunks.gd

A world save keeps the local player’s progress in `player`: position, health, wood, score and charted ground. Loading that file in Singleplayer restores the local player. An older save with no player section, or `{}`, starts a default player at the spawn with full health, no wood, no score and nothing charted. Format: [World saves](../../../../docs/world-saves.md).

## Sub-features

- `player-round-trip` `PlayerSave` (`Scripts/saves/player_save.gd`) writes the section from the in-game menu's Save and applies it when the local player spawns. Health is half-hearts, wood is the inventory, score is the point total, charted ground is the explored-map bitset.
- `player-score-chunks` chunks that already paid discovery points are stored with the score, so a load does not pay them again.
- `player-legacy` a version 1, 2 or 3 file with an empty or missing `player` object loads as the default player. A bad value on one key uses that key's default.
- `player-join` the host stores joining peers' observed position, inventory, earned points, charted ground, and ownership in the world save under their usernames. A matching signed profile restores that progress. Older profile-keyed records move to the first available username used by that profile. See [Late-join world state](./late-join-state.md) for the multiplayer restart proof.
- `player-reload-view` loading paints the terrain in the camera's initial view, including cells beyond the configured draw window. The chart and paid discovery set still restore from the save.

Add new persistent map fields to `PlayerSave.capture_map` and to the field enumeration and round-trip assertions in `tests/saves/test_player_save.gd`.

## How to get to it (user POV)

- Start a world, walk, take a hit or chop a plant, then choose Menu → Save. Return to the main menu and choose Singleplayer → Load. The hero is back at that spot, with the same hearts, wood, score and chart.

## Driving it with verify-flagoria helpers

Time cost: the two tests add about 2 s to `tools/verify.sh`. The live drive is about 25 s with `--display`.

- **Run.** `godot --headless --path . --script res://tests/run_tests.gd -- --only=player_save_round_trip,player_save_legacy_defaults`.
- **Proof.** `-- test_player_save_round_trip` and `-- test_player_save_legacy_defaults` with no `FAIL` after them. The round trip covers health, inventory, earned score and exact sets for charted ground and paid discovery chunks. The legacy test is the default player for fixtures `world_save_v1.json`, `world_save_v2.json` and `world_save_v3.json`.
- **Drive (live).** `bin/launch.sh drives/player_save.gd --seed 49 --display`. Start a world, walk, chop the nearest plant, and save. Return to the main menu and load the save from Singleplayer. Shots `before_save` and `loaded` show the hero on the same ground with the same wood. The drive compares the exact chart and discovery sets, plus the western cells still in view beyond the regular draw window. `saved` shows the menu line `Saved:`.

## Gotchas

- Files live under `user://`. A verify run uses its own user dir.
- The drive does not wait for a mob hit. Health at a value other than full is `test_player_save_round_trip` (half-hearts set to 4, then loaded).
- Discovery can add a point about half a second after standing in a new chunk. The saved chunks are restored so that point is not awarded twice. Flag-tower points keep ticking every 5 s after the load; that is new play, not a second copy of the saved total.
- Held items are not in the section. There are none yet.

- `test_restart_owner_rebind` checks that the returning peer takes ownership of a restored castle and leaves another player’s tower unchanged.
