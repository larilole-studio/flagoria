# Audio

Drive: not player-facing

Music loops in the menu and in game, and combat and footstep sounds play on the SFX bus. Music and SFX volumes are set from the main menu and persist. The in-game menu also adjusts the same Music volume setting.

## Sub-features

- `audio-buses` Music and SFX buses under Master (`default_bus_layout.tres`), sliders persisted in `user://audio_settings.cfg`.
- `audio-music` looping Peaceful in the main menu and Dream after entering a world (`Scripts/audio/music_player.gd`).
- `audio-sfx` swing, hit, hurt and kill sounds (`Scripts/audio/combat_sfx.gd`).
- `audio-footsteps` per-terrain footsteps (`Scripts/audio/footsteps.gd`).
- `audio-ui` UI sounds (`Scripts/audio/ui_sfx.gd`): `click` on every button, `back` on Back, `menu_open` / `menu_close` when a menu shows or hides, `saved` on a map save; each press plays once and outlives its button, and every clip under `art/audio/sfx/ui/` is used.
- `audio-mobs` mob `notice`, `attack`, `hurt`, `death`, `idle` (`Scripts/audio/mob_sfx.gd`, see [Mobs](./mobs.md)).
- `audio-chop` tree and bush chop sounds (see [Chopping trees and bushes](./chop-trees-and-bushes.md)).
- `audio-tower-capture` one positional SFX cue on each peer when a flag tower changes owner, with silence during loading, join sync and incomplete captures. The [tower capture drive](./tower-capture.md) checks playback on both peers. The mixer check records one audible `tower_capture` event.
- `audio-check` in-game check that every wired sound is heard (`tools/audio_check.gd`, run by local verify and a separate CI step).

## How to get to it (user POV)

- Main Menu sliders **Music** and **Sound effects**; then start a Singleplayer world and move or attack.

## Driving it with verify-flagoria helpers

- **Proof.** Each header `-- test_combat_sfx`, `-- test_footsteps`, `-- test_audio_settings`, `-- test_music_player`, `-- test_ui_sfx_clips`, `-- test_ui_sfx_presses` appears in the log, no `FAIL` line follows it, and the run ends with `All tests passed.` and `Verification passed.`
- **Tower capture.** `-- test_tower_capture_two_players` checks silence during an abandoned attempt and join sync, then checks that the host and both connected peers play one cue each on capture.

## Gotchas

- `tools/verify_audio.sh` runs the mixer check with the Dummy driver and requires `AUDIO_CHECK_OK`. It saves the recording and trace under `artifacts/out/audio_check*` (see `docs/audio.md`).
- Bus mix and volumes are taste calls; do not retune them in a verification change.
