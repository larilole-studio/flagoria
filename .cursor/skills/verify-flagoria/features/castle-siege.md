# Castle siege

Drive: drives/castle_siege.gd
Source: Scripts/mechanics/conquest/tower_capture.gd

Starting castle flags resist capture while the castle has any HP. A breach
shows the dropped flag at the gate and opens the normal five-second capture window. Taking the
flag restores full castle health and raises the new owner's colours.

A successful capture can also award [castle conquest points](./castle-conquest-points.md).

## Screens

- `castle-under-siege` — soldiers wear down the enemy castle.
- `castle-blue` and `castle-red` — the matching gatehouses with their flags and team colours.
- `castle-flag-dropped` — the empty HP bar and lowered flag remain on the map.
- `castle-captured` — the hero took the flag, the castle recovered its HP, and the score is 25 higher than in `castle-flag-dropped`.

## Proof

The fixture sets the opposing owner and deploys soldiers. The live host
simulates their hits and the drive uses movement input to capture the flag.
`test_start_castle_requires_breach` checks that an attacker can capture from two cells outside the gate after the 60 HP castle drops its flag, and that a defender at the gate pauses capture. The peer scenario `test_castle_siege_two_players` sends sword attacks from the
client. The host and client see 60 → 50 → 0 HP, then 60 HP when the red flag is
raised for the attacker. Only the defending host sees the building alert. The
capture transfers 15 land points and the next flags-held award pays the attacker
for both castles. A late joiner sees the restored castle, new owner, flag and
the same scoreboard rows, including the conquest award. The building health save proof checks saved zero HP.

## Client capture and scoreboard drive

Also driven by: drives/two_player/client_castle_capture.gd

Run Doctor, then launch both halves under xvfb with the same fresh, absolute
scratch directory in `FLAGORIA_CASTLE_DRIVE_SYNC`. Use
`FLAGORIA_CASTLE_DRIVE_ROLE=host` for the first launch and
`FLAGORIA_CASTLE_DRIVE_ROLE=client` for the second.

```sh
./.cursor/skills/verify-flagoria/bin/launch.sh drives/two_player/client_castle_capture.gd --display
```

The host raises sword damage in Tuning and moves beside the gate. The client
joins from the main menu, walks
to the gate, swings the sword until the flag drops, and stands by the flag
through the live capture interval. Expect `host-under-attack` to show the
owner's alert, `client-flag-dropped` to show the lowered flag, and
`host-captured` and `client-captured` to show the raised red flag. Both
players open Menu → Scores. The `host-scoreboard` and `client-scoreboard`
screens show the same totals, with `You` referring to the local player.
The owner's start and end notices appear in `host-under-attack` and
`host-captured`. The attacker's notices appear in `client-siege-started`
and `client-captured`.
Run `bin/cleanup.sh` after both halves finish.
