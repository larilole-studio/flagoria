# Player names

Drive: drives/saved_worlds.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/saves/world_save.gd

Enter a host name before clicking Host in Worlds. Saving that world keeps the name, and Load restores it. A joining player enters a username in Multiplayer. Scores shows each name and adds “(You)” to the local row.

- The saved-worlds drive checks that one world restores its name and the other retains its own default.
- The [two-peer Host/Join drive](./two-player-host-join.md) checks both views of Scores.
