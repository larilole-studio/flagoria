# Hero sprites

Drive: drives/hero_idle.gd
Source: Scripts/player/player.gd

Player sprite sheets come from a layered generator; the Flagbearer sheet is the player sprite.

## Sub-features

- `hero-generate` `python3 tools/hero/make_hero.py [hero ...]` builds sheets and previews from `art/hero/parts` and `art/hero/heroes/*.ini` (see `docs/hero-sprites.md`).
- `hero-in-game` `art/hero/sheets/flagbearer_sheet.png` (128x256) is used by `Scripts/player/character_body_2d.tscn`.

- `hero-idle` The hero holds column 0 of the last walking direction at or below 0.1 px/s. Sword swings finish before the current idle or walk pose resumes. Peers, including late joiners, see the owner’s pose.

## How to get to it (user POV)

- Host and look at your player.

## Driving it with verify-flagoria helpers

- **Proof.** The generator smoke step (see [Headless verify](./headless-verify.md)) prints `PASS hero sheet (128, 256) used by the player scene` and, when Python 3 with Pillow is present, `PASS hero sheet regenerates identically`. Time cost: a few seconds inside `tools/verify.sh`.

- **Drive (live).** `bin/launch.sh drives/hero_idle.gd --seed 49 --display` checks a one-second hold in each facing, attacks from rest and on release, and walk restart. Snapshots show `idle-right`, `idle-left`, `idle-down`, `idle-up` and `walking-again`. Time cost: about 20 seconds.
- **Drive (paired).** Set `FLAGORIA_IDLE_PORT` to an unused UDP port and `FLAGORIA_IDLE_SYNC_DIR` to a fresh shared directory. Launch the same drive, wait until the owner records `idle-right`, then start a second copy with `FLAGORIA_IDLE_OBSERVER=1`. The observer joins after the first stop and verifies each of the four held poses.

## Gotchas

- Without Pillow verify prints `Hero regeneration: skipped` and checks only the committed sheet; record that the regeneration was not checked.
