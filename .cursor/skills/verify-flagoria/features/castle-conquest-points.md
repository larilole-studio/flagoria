# Castle conquest points

Drive: drives/castle_siege.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/conquest/points.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/saves/player_save.gd
Source: Scripts/net/player_sessions.gd

A player's first capture of a castle site adds 25 points at default tuning.
Enemy, neutral and mob-owned castles qualify. A site is keyed by its anchor
cell, so recapture and rebuilding at the same anchor keep the same reward
history. Ordinary defense towers and mob captures award no conquest points.
The host saves the credited sites with each player's earned score.

Follow [Castle siege](./castle-siege.md) to breach a starting castle and capture
its flag. Compare the top-left counter in the drive snapshots
`castle-flag-dropped` and `castle-captured`. The latter shows 25 more points.

## Proof

- `test_castle_conquest_host_alone` checks the first capture of a neutral castle
  and a retake after losing it.
- `test_tower_capture_completes` checks that an ordinary tower pays nothing on
  completion.
- `test_castle_siege_two_players` checks that the host, client and late joiner
  agree on the score after the client captures a castle.
- `test_player_save_round_trip` checks the saved score and that the restored
  site refuses a duplicate award.
